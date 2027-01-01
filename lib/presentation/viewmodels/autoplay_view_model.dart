import 'dart:async';
import 'dart:math';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';

import '../../app/recommend/recommend.dart';
import '../../domain/domain.dart';
import 'playback_view_model.dart';

/// How much of autoplay should be music the listener already knows. Songs by
/// artists they play count as familiar.
enum QueueMix {
  familiar('Familiar', .85),
  balanced('Balanced', .6),
  discover('Discover', .2);

  const QueueMix(this.label, this.familiarShare);
  final String label;
  final double familiarShare;
}

@immutable
class AutoplayState {
  const AutoplayState(
      {this.loading = false,
      this.failed = false,
      this.seed,
      this.seeds = 0,
      this.mix = QueueMix.balanced});
  final bool loading, failed;

  /// The song that shapes the current run most.
  final Song? seed;

  /// How many songs the queue is blended from.
  final int seeds;
  final QueueMix mix;
}

/// What autoplay knows about the run so far, for building a [ListenerView].
class AutoplayContext {
  const AutoplayContext(
      {required this.listens, required this.rejects, required this.seeds});

  /// This run's listens, oldest first.
  final List<GradedListen> listens;

  /// Artist key → 0..1: how clearly the artist was turned down in this run.
  final Map<String, double> rejects;

  /// The songs being blended, with their weight.
  final Map<Song, double> seeds;
}

class _Radio {
  _Radio(this.seed, this.songs, this.token);
  final Song seed;
  List<Song> songs;
  String? token;
}

/// Keeps the queue going, and keeps it right (docs/RECOMMENDER.md §5.7).
///
/// Candidates come from the radios of up to [maxSeeds] songs: what the
/// listener started with and what they then let play. Blended, they say far
/// more than one song's radio. Every finish, skip or like re-ranks the songs
/// that have not been settled yet; the song playing, a loaded next song and
/// anything the listener queued or dragged stay where they are. Work happens
/// on those events and on explicit requests only, never on progress ticks.
class AutoplayViewModel extends Cubit<AutoplayState> {
  AutoplayViewModel({
    required this.repository,
    required this.playback,
    required this.canFetch,
    required this.excluded,
    required this.offlinePool,
    this.relatedFor,
    this.register,
    this.listener,
    this.seedDoubt,
    this.extraLists,
    this.fallbackSeeds,
    this.likes,
    this.lookup,
    this.cachedRadio,
    this.onPage,
    this.onPlan,
    DateTime Function()? clock,
  })  : _clock = clock ?? DateTime.now,
        super(const AutoplayState());

  final MusicRepository repository;
  final PlaybackViewModel playback;
  final DateTime Function() _clock;

  /// False while offline mode or the network forbids provider requests.
  final bool Function() canFetch;

  /// Song ids and artist keys that must never be added (hidden music).
  final ({Set<String> songs, Set<String> artists}) Function() excluded;

  /// Songs that can play offline, best first, used when [canFetch] is false.
  final List<Song> Function() offlinePool;

  /// Cached related songs for a seed (the session's related cache).
  final List<Song> Function(Song seed)? relatedFor;
  final void Function(Iterable<Song>)? register;

  /// How well songs fit this listener right now.
  final ListenerView Function(AutoplayContext context)? listener;

  /// 0..1 per song: how much it resembles what this run's listens turned
  /// down, so a seed the listener is moving away from loses its say.
  final double Function(Song) Function(List<GradedListen> listens)? seedDoubt;

  /// Candidates that need no request: known songs due for a replay, close
  /// songs the taste model knows.
  final List<CandidateList> Function(AutoplayContext context)? extraLists;

  /// Songs to try when everything so far was turned down.
  final List<Song> Function(AutoplayContext context)? fallbackSeeds;
  final Set<String> Function()? likes;
  final Song? Function(String id)? lookup;

  /// A radio fetched lately for this seed, to save a request.
  final List<Song>? Function(Song seed)? cachedRadio;

  /// Every radio page fetched for a seed, so the taste model can learn
  /// which songs go together.
  final void Function(Song seed, List<Song> page)? onPage;

  /// Songs placed in the queue with what the ranker saw, to learn from.
  final void Function(List<PlannedSong> planned)? onPlan;

  static const pageTimeout = Duration(seconds: 12);

  /// Songs blended at once. More than five adds little.
  static const maxSeeds = 5;

  /// What the listener started with never weighs less than this: it is why
  /// the queue exists.
  static const anchorFloor = .6;

  /// The most that songs autoplay picked may weigh against chosen ones.
  static const quietShare = .8;

  /// A leading radio with fewer unplayed songs than this is read further.
  static const thinRadio = 12;

  /// Radios fetched when a run starts; afterwards at most one per request.
  static const openingRadios = 3;

  /// Upcoming autoplay songs to show, how many more a scroll asks for, and
  /// the most there can be.
  static const openingSongs = 20, moreSongs = 15, maxUpcomingAutoplay = 120;

  /// A song heard or skipped this recently is not played again by autoplay.
  static const heardHours = 6, skippedHours = 48;

  int _generation = 0;
  int? _serial;
  int _startedAt = 0;
  int _target = openingSongs;
  int _failures = 0;
  final Map<String, _Radio> _radios = {};
  final Set<String> _failedSeeds = {};
  final List<Song> _rescue = [];
  final Set<String> _notNowSongs = {};
  final Map<String, double> _notNowArtists = {};
  final Map<String, double> _boosted = {};
  final Map<String, PlannedSong> _planned = {};
  final Map<String, ArmStats> _arms = {};
  int _rewardedAt = 0;
  List<ListeningEvent>? _seenEvents;
  QueueMix _mix = QueueMix.balanced;

  /// The song that vouched most for an autoplay song.
  Song? seedFor(String songId) => _planned[songId]?.seed;

  /// Why an autoplay song is in the queue; null for songs from an earlier
  /// run of the app.
  String? reasonFor(String songId) => _planned[songId]?.reason;
  String? sourceFor(String songId) => _planned[songId]?.source;

  AutoplayState _state({bool loading = false, bool failed = false}) {
    final weights = _seedWeights(playback.state);
    return AutoplayState(
        loading: loading,
        failed: failed,
        seed: weights.keys.firstOrNull,
        seeds: weights.keys.where((s) => _radios.containsKey(s.id)).length,
        mix: _mix);
  }

  /// Clears the current run, for example when a new context starts.
  void reset() {
    _generation++;
    _radios.clear();
    _failedSeeds.clear();
    _rescue.clear();
    _notNowSongs.clear();
    _notNowArtists.clear();
    _boosted.clear();
    _extraSeed = null;
    _target = openingSongs;
    _failures = 0;
    _startedAt = _clock().millisecondsSinceEpoch;
    if (!isClosed) emit(AutoplayState(mix: _mix));
  }

  /// Retry after a failure (the queue's "Retry" row).
  Future<void> retry() {
    _failures = 0;
    _failedSeeds.clear();
    return request(force: true);
  }

  /// Adds more songs even when the queue is long (infinite scroll).
  Future<void> loadMore() => request(force: true);

  /// Demo mode has no provider, so its queues end as they always did.
  bool get _active {
    final state = playback.state;
    return repository.isOnline &&
        state.autoplay &&
        state.repeatMode == QueueRepeat.off;
  }

  void _syncContext() {
    if (_serial == playback.contextSerial) return;
    final first = _serial == null;
    _serial = playback.contextSerial;
    // Songs restored from the last launch keep the session they belong to.
    if (!first || _startedAt == 0) reset();
    if (first && playback.contextSerial == 0) {
      _startedAt = _clock().subtract(Signals.sessionGap).millisecondsSinceEpoch;
    }
  }

  // ---------------------------------------------------------------- signals

  /// Called when listens, likes or hidden music changed: re-ranks what is
  /// not settled and, when a song landed, blends in its radio.
  void refresh() {
    final events = playback.state.events;
    final listened = !identical(events, _seenEvents);
    _seenEvents = events;
    if (listened) _rewardArms(events);
    if (isClosed || !_active || _radios.isEmpty || _refreshing) return;
    _refreshing = true;
    // After the change that caused this has settled (the current song moves
    // on in the same call that records the last listen).
    scheduleMicrotask(() {
      _refreshing = false;
      if (isClosed || !_active || _radios.isEmpty) return;
      _syncContext();
      if (_radios.isEmpty) return;
      _replan();
      if (_wanted().isNotEmpty || _thin() != null) {
        unawaited(request(grow: false, force: true));
      }
    });
  }

  bool _refreshing = false;

  void _rewardArms(List<ListeningEvent> events) {
    for (final event in events.reversed.take(20).toList().reversed) {
      if (event.startedAt <= _rewardedAt) continue;
      _rewardedAt = event.startedAt;
      final picker = event.picker;
      if (!event.autoplay || picker == null) continue;
      _arms
          .putIfAbsent(picker, ArmStats.new)
          .reward((Signals.value(event) + 1) / 2, event.startedAt);
    }
  }

  /// "More like this": [song] leads the blend from now on.
  Future<void> moreLike(Song song) async {
    if (!playback.state.autoplay) playback.setAutoplay(true);
    _syncContext();
    _boosted[song.id] = 1.6;
    _notNowSongs.remove(song.id);
    _notNowArtists.remove(homeArtistKey(song));
    _extraSeed = song;
    await request(force: true, grow: false);
  }

  Song? _extraSeed;

  /// "Not now": this song and its artist leave this run, nothing more. It is
  /// not held against them later.
  void notNow(Song song) {
    _notNowSongs.add(song.id);
    final artist = homeArtistKey(song);
    if (artist.isNotEmpty) _notNowArtists[artist] = 1;
    _boosted.remove(song.id);
    final next = _upcoming(playback.state).firstOrNull;
    playback.removeUpcomingWhere((x) =>
        x.id == song.id ||
        playback.state.autoplayIds.contains(x.id) &&
            artist.isNotEmpty &&
            homeArtistKey(x) == artist);
    if (_radios.isNotEmpty) _replan(replaceNext: next?.id == song.id);
  }

  bool isNotNow(Song song) => _notNowSongs.contains(song.id);

  void setMix(QueueMix mix) {
    if (mix == _mix) return;
    _mix = mix;
    emit(AutoplayState(
        loading: state.loading,
        failed: state.failed,
        seed: state.seed,
        seeds: state.seeds,
        mix: mix));
    if (_active && _radios.isNotEmpty) _replan(stable: false);
  }

  List<GradedListen> _listens(PlaybackState state) {
    final events = state.events;
    final recent =
        events.length > 80 ? events.sublist(events.length - 80) : events;
    return Signals.session(
        Signals.grade(recent), _clock().millisecondsSinceEpoch,
        since: _startedAt);
  }

  Map<String, double> _rejects(List<GradedListen> listens) {
    final out = <String, double>{};
    for (final listen in listens) {
      final artist = listen.event.artistKey;
      if (artist.isEmpty) continue;
      if (listen.value <= Signals.rejected) {
        out[artist] = min(1, (out[artist] ?? 0) - listen.value);
      } else if (listen.value >= Signals.accepted) {
        out[artist] = (out[artist] ?? 0) * .4;
      }
    }
    return out..addAll(_notNowArtists);
  }

  /// The songs to blend, strongest first: what the listener started with,
  /// fading as the run goes on, and what they let play since.
  Map<Song, double> _seedWeights(PlaybackState state,
      [List<GradedListen>? graded]) {
    final listens = graded ?? _listens(state);
    final byId = {for (final song in state.queue) song.id: song};
    Song? find(String id) => byId[id] ?? lookup?.call(id);
    final liked = likes?.call() ?? const <String>{};
    final weights = <String, double>{};

    /// Let play by autoplay, and nothing more.
    final quiet = <String>{};
    void add(Song? song, double weight) {
      if (song == null || _failedSeeds.contains(song.id)) return;
      if (_notNowSongs.contains(song.id)) return;
      if (repository.isOnline && !song.isStream && canFetch()) return;
      final value = weight *
          (liked.contains(song.id) ? 1.3 : 1) *
          (_boosted[song.id] ?? 1);
      byId.putIfAbsent(song.id, () => song);
      weights.update(song.id, (w) => max(w, value), ifAbsent: () => value);
    }

    final accepted = [
      for (final listen in listens.reversed)
        if (listen.value >= Signals.accepted) listen
    ];
    final rejected = {
      for (final listen in listens)
        if (listen.value <= Signals.rejected) listen.event.songId
    };
    final chosen = [
      for (final song in state.queue)
        if (!state.autoplayIds.contains(song.id)) song
    ];
    final start = max(anchorFloor, pow(.95, accepted.length).toDouble());
    if (chosen.isNotEmpty) {
      add(chosen.last, start);
      if (chosen.any((song) => song.id == state.current.id)) {
        add(state.current, start * .99);
      }
      for (final at in [.5, .25, .75, 0]) {
        add(chosen[(at * (chosen.length - 1)).round()], start * .8);
      }
    } else {
      add(state.current, start);
    }
    for (var i = 0; i < accepted.length; i++) {
      final event = accepted[i].event;
      // A try-out the listener let play says least.
      final say = _planned[event.songId]?.explored == true ? .5 : 1;
      if (event.autoplay &&
          !liked.contains(event.songId) &&
          !_boosted.containsKey(event.songId)) quiet.add(event.songId);
      add(find(event.songId), accepted[i].value * say * pow(.88, i));
    }
    if (liked.contains(state.current.id)) add(state.current, .9);
    add(_extraSeed, .9);
    for (final song in _rescue) {
      add(song, .6);
    }
    weights.removeWhere(
        (id, _) => rejected.contains(id) && !_boosted.containsKey(id));
    if (rejected.isNotEmpty) {
      final doubt = seedDoubt?.call(listens);
      if (doubt != null) {
        weights.updateAll((id, weight) => _boosted.containsKey(id)
            ? weight
            : weight * (1 - .85 * doubt(byId[id]!).clamp(0.0, 1.0)));
      }
    }
    final order = weights.keys.toList();
    final place = {for (var i = 0; i < order.length; i++) order[i]: i};
    order.sort((a, b) {
      final byWeight = weights[b]!.compareTo(weights[a]!);
      return byWeight != 0 ? byWeight : place[a]!.compareTo(place[b]!);
    });
    final top = order.take(maxSeeds).toList();
    // Letting autoplay run is a quiet yes. Together such songs refine the
    // direction but never outweigh what the listener chose or liked;
    // otherwise every odd song that is not skipped pulls the queue a little
    // further from where it started.
    double total(bool Function(String) test) =>
        top.where(test).fold(0.0, (sum, id) => sum + weights[id]!);
    final chosenTotal = total((id) => !quiet.contains(id));
    final quietTotal = total(quiet.contains);
    final scale = chosenTotal <= 0 || quietTotal <= quietShare * chosenTotal
        ? 1.0
        : quietShare * chosenTotal / quietTotal;
    return {
      for (final id in top)
        byId[id]!: weights[id]! * (quiet.contains(id) ? scale : 1)
    };
  }

  /// How far each radio can be trusted after what it offered: the share of
  /// its songs that landed, where skips in a row count for more.
  Map<String, double> _trust(List<GradedListen> listens) {
    final keys = {
      for (final radio in _radios.values)
        radio.seed.id: {for (final song in radio.songs) songIdentity(song)}
    };
    final good = {for (final id in keys.keys) id: 2.0};
    final bad = {for (final id in keys.keys) id: 0.0};
    var run = 0;
    for (final listen in listens) {
      if (!listen.event.autoplay) continue;
      final rejected = listen.value <= Signals.rejected;
      run = rejected ? run + 1 : 0;
      final song = _planned[listen.event.songId]?.song ??
          lookup?.call(listen.event.songId);
      if (song == null) continue;
      final key = songIdentity(song);
      if (!rejected && listen.value < Signals.accepted) continue;
      keys.forEach((id, songs) {
        if (!songs.contains(key)) return;
        if (rejected) {
          bad[id] = bad[id]! + (run > 1 ? 4 : 2);
        } else {
          good[id] = good[id]! + 1;
        }
      });
    }
    return {for (final id in keys.keys) id: good[id]! / (good[id]! + bad[id]!)};
  }

  static int _skipsInARow(List<GradedListen> listens) {
    var run = 0;
    for (final listen in listens.reversed) {
      if (listen.value > Signals.rejected) break;
      run++;
    }
    return run;
  }

  // --------------------------------------------------------------- planning

  List<Song> _upcoming(PlaybackState state) {
    final index = state.queue.indexWhere((x) => x.id == state.current.id);
    return index < 0 ? state.queue : state.queue.sublist(index + 1);
  }

  int _upcomingAutoplay() {
    final state = playback.state;
    return _upcoming(state)
        .where((song) => state.autoplayIds.contains(song.id))
        .length;
  }

  /// Ranks everything known for this run and puts the best into the
  /// changeable part of the queue. Pure work on data already here.
  bool _replan({bool? replaceNext, bool stable = true}) {
    final state = playback.state;
    final listens = _listens(state);
    final skips = _skipsInARow(listens);
    final swapNext = replaceNext ?? skips > 1;
    final settled = playback.settledQueue(replaceNext: swapNext);
    final at = settled.indexWhere((x) => x.id == state.current.id);
    final settledAutoplay = [
      for (final song in settled.skip(at + 1))
        if (state.autoplayIds.contains(song.id)) song
    ].length;
    final seeds = _seedWeights(state, listens);
    final trust = _trust(listens);
    final context = AutoplayContext(
        listens: listens, rejects: _rejects(listens), seeds: seeds);
    final view = listener?.call(context) ?? ListenerView(ranker: _plainRanker);
    final lists = <CandidateList>[];
    final online = canFetch() && repository.isOnline;
    if (!online) {
      lists.add(CandidateList('offline', offlinePool(),
          source: CandidateSource.offline));
    } else {
      for (final radio in _radios.values) {
        // A seed that faded out of the top still votes, quietly.
        final weight = seeds[radio.seed] ?? .15;
        lists.add(CandidateList(radio.seed.id, radio.songs,
            seed: radio.seed, weight: weight * (trust[radio.seed.id] ?? 1)));
      }
      for (final seed in seeds.keys.take(3)) {
        final related = relatedFor?.call(seed) ?? const <Song>[];
        if (related.isEmpty) continue;
        lists.add(CandidateList('related:${seed.id}', related,
            source: CandidateSource.related,
            seed: seed,
            weight: .4 * seeds[seed]! * (trust[seed.id] ?? 1)));
      }
      lists.addAll(extraLists?.call(context) ?? const []);
    }
    final hidden = excluded();
    final upcoming = _upcoming(state);
    final tail =
        settled.length > 9 ? settled.sublist(settled.length - 9) : settled;
    final played = listens.where((l) => l.event.autoplay).length;
    final now = _clock().millisecondsSinceEpoch;
    final planned = QueuePlanner.plan(QueueRequest(
        lists: lists,
        listener: view,
        count: _target - settledAutoplay,
        exclude: _excludedIdentities(settled, now),
        hiddenSongs: {...hidden.songs, ..._notNowSongs, ...playback.dismissed},
        hiddenArtists: hidden.artists,
        recentArtists: [for (final song in tail) homeArtistKey(song)],
        recentFamiliar: [for (final song in tail) view.familiar(song)],
        familiarShare: _familiarShare(view),
        firstSlot: played + settledAutoplay,
        afterSkip: skips > 0 && settledAutoplay == 0,
        incumbents: stable
            ? {for (var i = 0; i < upcoming.length; i++) upcoming[i].id: i}
            : const {},
        previousSound: settled.isEmpty ? null : view.sound(settled.last),
        playable:
            online ? (song) => song.isStream && song.videoId != null : null,
        explore: (sources, slot) => ArmStats.pick(
            _arms,
            sources.toList()..sort(),
            Random(_startedAt % 0x7fffffff + slot * 7919))));
    if (planned.isEmpty) return false;
    final keep = {for (final song in state.queue) song.id};
    _planned
      ..removeWhere((id, _) => !keep.contains(id))
      ..addEntries([for (final p in planned) MapEntry(p.song.id, p)]);
    register?.call([for (final p in planned) p.song]);
    onPlan?.call(planned);
    playback.setAutoplayTail([for (final p in planned) p.song],
        replaceNext: swapNext);
    return true;
  }

  static final _plainRanker = RecRanker();

  double _familiarShare(ListenerView view) {
    final events = playback.state.events;
    return Signals.familiarShare(
        Signals.grade(
            events.length > 200 ? events.sublist(events.length - 200) : events),
        (event) {
      final song = lookup?.call(event.songId);
      return song != null && view.familiar(song);
    }, base: _mix.familiarShare);
  }

  Set<String> _excludedIdentities(List<Song> settled, int now) {
    final state = playback.state;
    final out = {for (final song in settled) songIdentity(song)};
    void add(String id) {
      final song = lookup?.call(id);
      if (song != null) out.add(songIdentity(song));
    }

    state.history.forEach(add);
    for (final event in state.events.reversed) {
      final hours = (now - event.startedAt) / Duration.millisecondsPerHour;
      if (hours > skippedHours) break;
      if (event.explore) continue;
      if (hours < heardHours || event.outcome == ListeningOutcome.skipped) {
        add(event.songId);
      }
    }
    playback.dismissed.forEach(add);
    return out;
  }

  // --------------------------------------------------------------- fetching

  /// Seeds whose radio is not here yet, strongest first.
  List<Song> _wanted() {
    if (!canFetch()) return const [];
    return [
      for (final seed in _seedWeights(playback.state).keys)
        if (!_radios.containsKey(seed.id)) seed
    ];
  }

  /// Fills the queue when it is running low. [force] also runs with a long
  /// queue, and [grow] then asks for more songs than before.
  Future<void> request({bool force = false, bool grow = true}) async {
    if (isClosed || !_active || state.loading) return;
    if (_upcomingAutoplay() >= maxUpcomingAutoplay) return;
    if (!force &&
        playback.upcomingCount >= PlaybackViewModel.lowQueueThreshold) {
      return;
    }
    if (!force && _failures >= 2) return;
    _syncContext();
    final generation = _generation;
    final before = _upcomingAutoplay();
    _target = force && grow && _radios.isNotEmpty
        ? min(maxUpcomingAutoplay, max(_target, before) + moreSongs)
        : max(_target, openingSongs);
    if (!canFetch()) {
      final added = _replan();
      _failures = added ? 0 : _failures + 1;
      emit(_state(failed: !added));
      return;
    }
    emit(_state(loading: true));
    var failed = false;
    try {
      await _fetchRadios(generation);
      if (isClosed || generation != _generation) return;
      if (_radios.isNotEmpty) _replan();
      // Still short: read on in the radios, then look further afield.
      for (var attempt = 0;
          attempt < 3 && _upcomingAutoplay() < min(_target, before + 5);
          attempt++) {
        if (!await _deeper(generation)) break;
        if (isClosed || generation != _generation) return;
        _replan();
      }
      failed = _upcomingAutoplay() == 0;
    } catch (_) {
      failed = _upcomingAutoplay() == 0;
    }
    if (isClosed || generation != _generation) return;
    _failures = failed ? _failures + 1 : 0;
    emit(_state(failed: failed));
  }

  Future<void> _fetchRadios(int generation) async {
    final opening = _radios.isEmpty;
    final thin = opening ? null : _thin();
    if (thin != null) await _readOn(thin, generation);
    if (isClosed || generation != _generation) return;
    final wanted = _wanted().take(opening ? openingRadios : 1).toList();
    if (wanted.isEmpty) return;
    // The first list starts the queue at once; the others refine it.
    Future<void> load(Song seed) async {
      final radio = await _load(seed);
      if (isClosed || generation != _generation) return;
      if (radio == null) {
        _failedSeeds.add(seed.id);
        return;
      }
      _radios[seed.id] = radio;
      _replan();
    }

    await Future.wait(wanted.take(2).map(load));
    for (final seed in wanted.skip(2)) {
      if (isClosed || generation != _generation) return;
      await load(seed);
    }
    _trimRadios();
    // Every opening seed failed: take the next ones, if any.
    if (opening && _radios.isEmpty && _wanted().isNotEmpty) {
      await load(_wanted().first);
    }
  }

  /// The strongest radio when it is nearly used up and has more pages.
  /// Without this the song that started the queue falls silent after one
  /// page, and the queue follows whatever came last.
  _Radio? _thin() {
    if (!canFetch()) return null;
    final state = playback.state;
    final lead = _seedWeights(state).keys.firstOrNull;
    final radio = lead == null ? null : _radios[lead.id];
    if (radio == null || radio.token == null) return null;
    final used =
        _excludedIdentities([state.current], _clock().millisecondsSinceEpoch);
    final left = {for (final song in radio.songs) songIdentity(song)}
        .where((key) => !used.contains(key))
        .length;
    return left < thinRadio ? radio : null;
  }

  /// Reads the next page of [radio]; false when there was nothing more.
  Future<bool> _readOn(_Radio radio, int generation) async {
    final repo = repository;
    if (radio.token == null || repo is! PaginatedRecommendationsRepository) {
      return false;
    }
    try {
      final page = await (repo as PaginatedRecommendationsRepository)
          .recommendations(radio.seed, pageToken: radio.token)
          .timeout(pageTimeout);
      if (isClosed || generation != _generation) return false;
      radio.token = page.nextPageToken;
      if (page.tracks.isEmpty) return false;
      radio.songs = [...radio.songs, ...page.tracks];
      register?.call(page.tracks);
      return true;
    } catch (_) {
      // An expired continuation.
      radio.token = null;
      return false;
    }
  }

  void _trimRadios() {
    if (_radios.length <= maxSeeds + 3) return;
    final keep = {for (final s in _seedWeights(playback.state).keys) s.id};
    for (final id in _radios.keys.toList()) {
      if (_radios.length <= maxSeeds + 3) break;
      if (!keep.contains(id)) _radios.remove(id);
    }
  }

  /// More candidates: the next page of the strongest radio that has one,
  /// else the radio of another song.
  Future<bool> _deeper(int generation) async {
    final trust = _trust(_listens(playback.state));
    final open = [
      for (final radio in _radios.values)
        if (radio.token != null && (trust[radio.seed.id] ?? 1) > .2) radio
    ]..sort((a, b) => (trust[b.seed.id] ?? 1).compareTo(trust[a.seed.id] ?? 1));
    if (open.isNotEmpty && repository is PaginatedRecommendationsRepository) {
      if (await _readOn(open.first, generation)) return true;
      if (isClosed || generation != _generation) return false;
      if (open.length > 1) return true;
    }
    return _another(generation);
  }

  Future<bool> _another(int generation) async {
    final state = playback.state;
    final listens = _listens(state);
    final context = AutoplayContext(
        listens: listens,
        rejects: _rejects(listens),
        seeds: _seedWeights(state, listens));
    final skipped = {
      for (final listen in listens)
        if (listen.value <= Signals.rejected) listen.event.songId
    };
    final next = [
      ..._wanted(),
      ...?fallbackSeeds?.call(context),
      for (final song in state.queue.reversed)
        if (state.autoplayIds.contains(song.id)) song,
    ]
        .where((song) =>
            !_radios.containsKey(song.id) &&
            !_failedSeeds.contains(song.id) &&
            !_notNowSongs.contains(song.id) &&
            !skipped.contains(song.id))
        .firstOrNull;
    if (next == null) return false;
    final radio = await _load(next);
    if (isClosed || generation != _generation) return false;
    if (radio == null) {
      _failedSeeds.add(next.id);
      return true;
    }
    _radios[next.id] = radio;
    if (_rescue.length > 2) _rescue.removeAt(0);
    _rescue.add(next);
    return true;
  }

  Future<_Radio?> _load(Song seed) async {
    final cached = cachedRadio?.call(seed);
    if (cached != null && cached.isNotEmpty) return _Radio(seed, cached, null);
    final repo = repository;
    _Radio keep(List<Song> songs, String? token) {
      register?.call(songs);
      onPage?.call(seed, songs);
      return _Radio(seed, songs, token);
    }

    if (repo is PaginatedRecommendationsRepository && seed.videoId != null) {
      try {
        final page = await (repo as PaginatedRecommendationsRepository)
            .recommendations(seed)
            .timeout(pageTimeout);
        if (page.tracks.isNotEmpty)
          return keep(page.tracks, page.nextPageToken);
      } catch (_) {
        // Fall back below.
      }
    }
    final related = relatedFor?.call(seed) ?? const <Song>[];
    if (related.isNotEmpty) return _Radio(seed, related, null);
    try {
      if (repo is RelatedTracksRepository) {
        final tracks = await (repo as RelatedTracksRepository)
            .relatedTracks(seed)
            .timeout(pageTimeout);
        if (tracks.isNotEmpty) return keep(tracks, null);
      }
      final context = [
        if (seed.artist.trim().isNotEmpty && !isPlaceholderArtist(seed.artist))
          seed.artist,
        seed.title,
      ].join(' ');
      final found = await repository
          .search('$context similar songs')
          .timeout(pageTimeout);
      return found.isEmpty ? null : _Radio(seed, found, null);
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------ persistence

  Map<String, Object?> toJson() => {
        'mix': _mix.name,
        'arms': {for (final e in _arms.entries) e.key: e.value.toJson()},
      };

  void restore(Object? raw) {
    if (raw is! Map) return;
    _mix = QueueMix.values.where((m) => m.name == raw['mix']).firstOrNull ??
        QueueMix.balanced;
    final arms = raw['arms'];
    if (arms is Map) {
      arms.forEach((name, value) {
        final stats = ArmStats.tryParse(value);
        if (name is String && stats != null) _arms[name] = stats;
      });
    }
    _rewardedAt = playback.state.events.lastOrNull?.startedAt ?? 0;
    _seenEvents = playback.state.events;
    emit(AutoplayState(mix: _mix));
  }

  /// Forgets what was learned about sources; the mix setting stays.
  void forget() {
    _arms.clear();
    _planned.clear();
  }
}
