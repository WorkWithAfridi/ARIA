part of '../../app/app.dart';

/// What Explore needs from the rest of the app. [MusicSession] implements it,
/// so the view model never reaches into other view models directly.
abstract interface class ExploreHost {
  ListeningProfile tasteProfile();
  Set<String> get hiddenTrackIds;
  Set<String> get hiddenArtistKeys;

  /// Songs already played or liked.
  Set<String> get knownTrackIds;
  List<SavedCollection> get followedArtists;

  /// Favourite songs with a 0..1 taste weight, strongest first.
  List<(Song, double)> tasteSeeds();
  bool get isOffline;
  Future<AudioSourceCandidate?> resolvePreview(Song song);

  /// Where the hook is: "Most replayed", then the lyrics' chorus.
  Future<Duration?> hookFor(Song song);
  void recordExploreListen(Song song, int listenedMs, ListeningOutcome outcome);
  void pauseMainPlayback();
  bool get mainPlaying;
}

class ExploreState {
  const ExploreState({
    this.cards = const [],
    this.index = 0,
    this.active = false,
    this.loading = false,
    this.exhausted = false,
    this.status = PreviewStatus.loading,
    this.mode = ExploreMode.forYou,
    this.loop = false,
    this.failed = const {},
  });
  final List<ExploreCard> cards;
  final int index;
  final bool active, loading, exhausted, loop;
  final PreviewStatus status;
  final ExploreMode mode;

  /// Cards whose audio could not be loaded.
  final Set<String> failed;

  ExploreCard? get current =>
      index >= 0 && index < cards.length ? cards[index] : null;
  bool get playing => status == PreviewStatus.playing;

  ExploreState copyWith({
    List<ExploreCard>? cards,
    int? index,
    bool? active,
    bool? loading,
    bool? exhausted,
    PreviewStatus? status,
    ExploreMode? mode,
    bool? loop,
    Set<String>? failed,
  }) =>
      ExploreState(
          cards: cards ?? this.cards,
          index: index ?? this.index,
          active: active ?? this.active,
          loading: loading ?? this.loading,
          exhausted: exhausted ?? this.exhausted,
          status: status ?? this.status,
          mode: mode ?? this.mode,
          loop: loop ?? this.loop,
          failed: failed ?? this.failed);
}

/// Reactions to one card, gathered while it is on screen.
class _CardReaction {
  int listenedMs = 0;
  int lastPositionMs = -1;
  bool liked = false,
      followed = false,
      saved = false,
      playedFull = false,
      replayed = false,
      rejected = false,
      finished = false;
}

/// The Explore feed: keeps a buffer of ranked cards topped up, plays the clip
/// on screen through a [PreviewEngine] (preparing its neighbours), and learns
/// from every swipe. Nothing happens until the tab is opened.
class ExploreViewModel extends Cubit<ExploreState> {
  ExploreViewModel(
      {required this.host,
      required this.sources,
      required PreviewEngine Function() engine,
      this.listener,
      this.learning,
      DateTime Function()? clock,
      Random? random})
      : _engineFactory = engine,
        _clock = clock ?? DateTime.now,
        _random = random ?? Random(),
        super(const ExploreState());

  final ExploreHost host;
  final ExploreSources sources;

  /// The listener as the shared ranker sees them, steered by the songs that
  /// landed in this Explore session.
  final ListenerView Function(List<Song> landed)? listener;

  /// Shared learning: reactions here also teach the queue and Home, quietly.
  final RecLearning? learning;
  final PreviewEngine Function() _engineFactory;
  final DateTime Function() _clock;
  final Random _random;
  PreviewEngine? _engine;
  StreamSubscription<PreviewEvent>? _events;

  static const bufferTarget = 8;
  static const refillBelow = 5;
  static const maxSeen = 2000;
  static const keepBehind = 30;
  static const clip = ExploreEngine.defaultClip;

  /// Clip progress, 0..1. Kept out of [state] so ticks rebuild only the bar.
  final progress = ValueNotifier<double>(0);

  final _arms = <ExploreArm, ExploreArmStats>{};
  final _seen = <String, int>{};
  final _pool = <ExploreCandidate>[];

  /// What the ranker saw for the cards in the feed, by song id.
  final _features = <String, List<double>>{};
  final _reactions = <String, _CardReaction>{};
  final _sessionArtists = <String, double>{};
  final _sessionSeeds = <Song>[];
  final _sessionSkipped = <String>{};
  final _prepared = <String, Future<bool>>{};
  final _starts = <String, Duration>{};
  final _hooks = <String, Duration>{};
  Future<void>? _refill;
  int _dropped = 0;
  bool _closed = false;

  Map<ExploreArm, ExploreArmStats> get arms => Map.unmodifiable(_arms);

  /// Opens the feed: pauses the main player and plays the card on screen.
  /// With [autoplay] off (coming back from another screen while a song plays)
  /// the feed waits for a tap instead of cutting the song off.
  Future<void> activate({bool autoplay = true}) async {
    if (_closed || state.active) return;
    emit(state.copyWith(active: true));
    if (host.isOffline) return;
    _ensureEngine();
    final wait = !autoplay && host.mainPlaying;
    if (!wait) host.pauseMainPlayback();
    if (state.cards.isEmpty) await _topUp();
    if (_closed || !state.active) return;
    if (wait) {
      _needsPlay = true;
      emit(state.copyWith(status: PreviewStatus.paused));
      return;
    }
    await _playCurrent();
  }

  /// Set when the clip on screen was never started (or was stopped), so a
  /// tap must start it rather than resume it.
  bool _needsPlay = false;

  /// Leaves the feed (tab change, app in background). The feed is kept.
  Future<void> deactivate() async {
    if (!state.active) return;
    emit(state.copyWith(active: false, status: PreviewStatus.paused));
    final current = state.current;
    if (current != null) _finish(current);
    // The clip restarts from its hook next time; the listen was counted.
    _needsPlay = true;
    await _engine?.pause();
  }

  void _ensureEngine() {
    if (_engine != null) return;
    final engine = _engine = _engineFactory();
    _events = engine.events.listen(_onEvent);
  }

  void _onEvent(PreviewEvent event) {
    if (_closed) return;
    final current = state.current;
    if (current == null || event.id != current.song.id) return;
    final reaction = _reactions.putIfAbsent(event.id, _CardReaction.new);
    final start = _starts[event.id] ?? Duration.zero;
    final position = event.position.inMilliseconds;
    if (event.status == PreviewStatus.playing) {
      if (reaction.lastPositionMs >= 0) {
        final delta = position - reaction.lastPositionMs;
        // Count only real forward playback (ignore seeks and loops).
        if (delta > 0 && delta < 1500) reaction.listenedMs += delta;
      }
      reaction.lastPositionMs = position;
      progress.value = ((position - start.inMilliseconds) / clip.inMilliseconds)
          .clamp(0.0, 1.0);
    }
    switch (event.status) {
      case PreviewStatus.ended:
        reaction.finished = true;
        progress.value = 1;
        if (!state.loop && state.active) unawaited(show(state.index + 1));
      case PreviewStatus.error:
        emit(state.copyWith(failed: {...state.failed, event.id}));
        if (state.active) unawaited(show(state.index + 1));
      case PreviewStatus.playing:
      case PreviewStatus.paused:
        if (state.status != event.status && state.active) {
          emit(state.copyWith(status: event.status));
        }
      case PreviewStatus.ready:
      case PreviewStatus.loading:
        break;
    }
  }

  /// One card forward or back: the wheel, the arrow keys and the chevrons.
  Future<void> step(int delta) => show(state.index + delta);

  /// Moves to card [index] (a swipe, or the clip ending).
  Future<void> show(int index) async {
    if (_closed || index < 0) return;
    if (index >= state.cards.length) {
      await _topUp();
      if (index >= state.cards.length) return;
    }
    if (index == state.index &&
        (state.status == PreviewStatus.playing || !state.active)) {
      return;
    }
    final previous = state.current;
    if (previous != null && index != state.index) _finish(previous);
    final target = state.cards[index];
    final reaction = _reactions[target.song.id];
    if (reaction != null && index < state.index) reaction.replayed = true;
    if (reaction != null) {
      reaction.lastPositionMs = -1;
      reaction.finished = false;
    }
    emit(state.copyWith(index: index, status: PreviewStatus.loading));
    progress.value = 0;
    if (state.cards.length - index <= refillBelow) unawaited(_topUp());
    if (state.active) await _playCurrent();
  }

  Future<void> _playCurrent() async {
    final card = state.current;
    final engine = _engine;
    if (card == null || engine == null) return;
    _needsPlay = false;
    _markSeen(card);
    final index = state.index;
    // The card on screen first, then its neighbours in the background.
    final ok = await _prepare(card);
    if (_closed || !state.active || state.index != index) return;
    if (!ok) {
      emit(state.copyWith(failed: {...state.failed, card.song.id}));
      unawaited(show(index + 1));
      return;
    }
    final start = _starts[card.song.id] ?? Duration.zero;
    host.pauseMainPlayback();
    await engine.play(card.song.id, start: start, clip: clip, loop: state.loop);
    final keep = <String>{
      for (final i in [index - 1, index, index + 1, index + 2])
        if (i >= 0 && i < state.cards.length) state.cards[i].song.id
    };
    unawaited(engine.keepOnly(keep));
    _prepared.removeWhere((id, _) => !keep.contains(id));
    for (final i in [index + 1, index + 2, index - 1]) {
      if (i >= 0 && i < state.cards.length) unawaited(_prepare(state.cards[i]));
    }
  }

  /// Resolves the stream and the hook, then parks the clip in the engine.
  Future<bool> _prepare(ExploreCard card) =>
      _prepared[card.song.id] ??= () async {
        final engine = _engine;
        if (engine == null) return false;
        final song = card.song;
        final sourceFuture = host.resolvePreview(song);
        final hookFuture = _hookFor(song);
        AudioSourceCandidate? source;
        try {
          source = await sourceFuture.timeout(const Duration(seconds: 15));
        } catch (_) {
          source = null;
        }
        if (source == null) {
          _prepared.remove(song.id);
          return false;
        }
        final start = await hookFuture;
        _starts[song.id] = start;
        _replaceCard(card.withStart(start));
        try {
          await engine.load(song.id, source, start: start);
          return true;
        } catch (_) {
          _prepared.remove(song.id);
          return false;
        }
      }();

  Future<Duration> _hookFor(Song song) async {
    final known = _hooks[song.id];
    if (known != null) return known;
    Duration? hook;
    try {
      hook = await host.hookFor(song).timeout(const Duration(seconds: 4));
    } catch (_) {
      hook = null;
    }
    final start = ExploreEngine.clampStart(
        hook ?? ExploreEngine.fallbackStart(song.duration), song.duration,
        clip: clip);
    _hooks[song.id] = start;
    return start;
  }

  void _replaceCard(ExploreCard card) {
    final cards = [...state.cards];
    final i = cards.indexWhere((c) => c.song.id == card.song.id);
    if (i < 0) return;
    cards[i] = card;
    if (!_closed) emit(state.copyWith(cards: List.unmodifiable(cards)));
  }

  void _markSeen(ExploreCard card) {
    _seen[ExploreEngine.identity(card.song)] = _clock().millisecondsSinceEpoch;
    if (_seen.length > maxSeen) {
      final oldest = _seen.entries.toList()
        ..sort((a, b) => a.value.compareTo(b.value));
      for (final entry in oldest.take(_seen.length - maxSeen)) {
        _seen.remove(entry.key);
      }
    }
  }

  /// Turns what happened on [card] into learning: the arm's estimate, this
  /// session's seeds and the listening history.
  void _finish(ExploreCard card) {
    final reaction = _reactions[card.song.id];
    if (reaction == null) return;
    final listened = Duration(milliseconds: reaction.listenedMs);
    final value = ExploreEngine.reward(
        listened: listened,
        clip: clip,
        liked: reaction.liked,
        followed: reaction.followed,
        saved: reaction.saved,
        playedFull: reaction.playedFull,
        replayed: reaction.replayed,
        rejected: reaction.rejected);
    final now = _clock().millisecondsSinceEpoch;
    _arms.putIfAbsent(card.arm, ExploreArmStats.new).reward(value, now);
    final features = _features[card.song.id];
    if (features != null &&
        (reaction.listenedMs >= 500 || value == 1 || reaction.rejected)) {
      // A 20-second clip says less than a song in the queue.
      learning?.ranker.learn(features, 2 * value - 1, RecSurface.explore,
          weight: .3);
      _features.remove(card.song.id);
    }
    final artist = homeArtistKey(card.song);
    if (artist.isNotEmpty) {
      if (value >= .75) {
        _sessionArtists[artist] =
            min(1, (_sessionArtists[artist] ?? 0) + value);
        _sessionSkipped.remove(artist);
      } else if (value == 0) {
        _sessionSkipped.add(artist);
      }
    }
    if (value >= .75 && !_sessionSeeds.any((s) => s.id == card.song.id)) {
      _sessionSeeds.add(card.song);
      if (_sessionSeeds.length > 20) _sessionSeeds.removeAt(0);
    }
    if (reaction.listenedMs >= 500 && !reaction.playedFull) {
      host.recordExploreListen(
          card.song,
          reaction.listenedMs,
          reaction.listenedMs < 3000 || reaction.rejected
              ? ListeningOutcome.skipped
              : ListeningOutcome.partial);
    }
    // A later visit starts counting afresh.
    _reactions.remove(card.song.id);
    emit(state.copyWith());
  }

  Future<void> _topUp() =>
      _refill ??= _doTopUp().whenComplete(() => _refill = null);

  Future<void> _doTopUp() async {
    if (_closed || host.isOffline) return;
    emit(state.copyWith(loading: true));
    try {
      for (var attempt = 0; attempt < 3; attempt++) {
        final ahead = state.cards.length - state.index;
        if (ahead >= bufferTarget) break;
        final profile = host.tasteProfile();
        final longTerm = host.tasteSeeds();
        final seeds = ExploreSeeds(
            longTerm: longTerm,
            session: List.unmodifiable(_sessionSeeds),
            following: host.followedArtists,
            daypart: _daypartSeeds(longTerm, profile),
            isKnownArtist: (artist) => profile.artistAffinity(artist) > 0);
        final available = sources.available(seeds).toList();
        if (state.mode == ExploreMode.mood) {
          available.retainWhere((a) => a == ExploreArm.mood);
        } else if (state.mode == ExploreMode.following) {
          available.retainWhere((a) => a == ExploreArm.following);
        }
        if (available.isEmpty) break;
        // Two arms per refill, chosen by Thompson sampling.
        final picked = <ExploreArm>{};
        for (var i = 0; i < min(2, available.length); i++) {
          final rest = available.where((a) => !picked.contains(a));
          picked.add(ExploreEngine.pickArm(_arms, rest, _random));
        }
        final fetched = await Future.wait(
            picked.map((arm) => sources.fetch(arm, seeds, _random)));
        if (_closed) return;
        _pool.addAll(fetched.expand((x) => x));
        final cards = _rankPool(bufferTarget - ahead + 2);
        if (cards.isEmpty) continue;
        emit(state.copyWith(
            cards: List.unmodifiable([...state.cards, ...cards]),
            exhausted: false));
        _trimBehind();
      }
      if (!_closed && state.cards.length - state.index <= 1) {
        emit(state.copyWith(exhausted: true));
      }
    } finally {
      if (!_closed) emit(state.copyWith(loading: false));
    }
  }

  /// Favourites by how much their artist is played at this hour.
  static List<(Song, double)> _daypartSeeds(
      List<(Song, double)> seeds, ListeningProfile profile) {
    final scored = [
      for (final (song, weight) in seeds)
        if (profile.daypartBoost(homeArtistKey(song)) > 0)
          (
            song,
            weight *
                profile.daypartBoost(homeArtistKey(song)) /
                ListeningProfile.maxDaypartBoost
          )
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return scored;
  }

  List<ExploreCard> _rankPool(int take) {
    final now = _clock().millisecondsSinceEpoch;
    final followed = {
      for (final a in host.followedArtists) a.title.trim().toLowerCase()
    };
    final view = listener?.call(List.unmodifiable(_sessionSeeds));
    final ranker = learning?.ranker;
    List<double> features(ExploreCandidate candidate) =>
        view!.features(candidate.song,
            blend: candidate.strength,
            lists: 1,
            provider: candidate.arm == ExploreArm.fresh ||
                candidate.arm == ExploreArm.mood,
            similarArtist: candidate.arm == ExploreArm.related ? 1 : 0);
    final strength = {for (final c in _pool) c.song.id: c};
    final context = ExploreContext(
        profile: host.tasteProfile(),
        nowMs: now,
        mode: state.mode,
        hiddenTracks: host.hiddenTrackIds,
        hiddenArtists: host.hiddenArtistKeys,
        seen: _seen,
        known: host.knownTrackIds,
        followedArtists: followed,
        recent: state.cards,
        sessionArtists: _sessionArtists,
        sessionSeeds: {for (final s in _sessionSeeds) s.id},
        sessionSkippedArtists: _sessionSkipped,
        armBonus: {
          for (final arm in ExploreArm.values)
            arm: (_arms[arm] ?? ExploreArmStats()).sample(_random)
        },
        fit: view == null
            ? null
            : (song) => max(view.sessionFit(song), view.tasteFit(song)),
        learned: view == null || ranker == null || ranker.updates == 0
            ? null
            : (candidate) =>
                ranker.learned(features(candidate), RecSurface.explore));
    final cards = ExploreEngine.rank(_pool, context, take: take);
    if (view != null) {
      for (final card in cards) {
        final candidate = strength[card.song.id];
        if (candidate != null) _features[card.song.id] = features(candidate);
      }
      while (_features.length > 60) {
        _features.remove(_features.keys.first);
      }
    }
    final used = {for (final c in cards) c.song.id};
    _pool.removeWhere((c) => used.contains(c.song.id));
    // Keep the leftovers for the next refill, but not forever.
    if (_pool.length > 200) _pool.removeRange(0, _pool.length - 200);
    return cards;
  }

  /// Drops cards far behind the listener to bound memory.
  void _trimBehind() {
    final extra = state.index - keepBehind;
    if (extra <= 0) return;
    _dropped += extra;
    emit(state.copyWith(
        cards: List.unmodifiable(state.cards.sublist(extra)),
        index: state.index - extra));
  }

  /// Cards dropped from the front so far (the UI keeps page numbers stable).
  int get dropped => _dropped;

  Future<void> togglePlay() async {
    final engine = _engine;
    if (engine == null || state.current == null) return;
    if (state.playing) {
      await engine.pause();
    } else {
      host.pauseMainPlayback();
      final reaction = _reactions[state.current!.song.id];
      if (_needsPlay || reaction?.finished == true) {
        await _playCurrent();
      } else {
        await engine.resume();
      }
    }
  }

  void _react(ExploreCard card, void Function(_CardReaction r) change) {
    change(_reactions.putIfAbsent(card.song.id, _CardReaction.new));
    final artist = homeArtistKey(card.song);
    // An explicit "yes" steers the very next refill.
    if (artist.isNotEmpty) {
      _sessionArtists[artist] = min(1, (_sessionArtists[artist] ?? 0) + .5);
    }
    if (!_sessionSeeds.any((s) => s.id == card.song.id)) {
      _sessionSeeds.add(card.song);
    }
    _pool.clear();
    emit(state.copyWith());
  }

  void markLiked(ExploreCard card, bool liked) {
    if (liked) {
      _react(card, (r) => r.liked = true);
    } else {
      _reactions[card.song.id]?.liked = false;
    }
  }

  void markFollowed(ExploreCard card) => _react(card, (r) => r.followed = true);
  void markSaved(ExploreCard card) => _react(card, (r) => r.saved = true);

  /// "Play full song": the strongest yes; the main player takes over.
  Future<void> markPlayedFull(ExploreCard card) async {
    _react(card, (r) => r.playedFull = true);
    await deactivate();
  }

  /// Not interested: never shown again, and the feed moves on.
  Future<void> reject(ExploreCard card) async {
    final reaction = _reactions.putIfAbsent(card.song.id, _CardReaction.new);
    reaction.rejected = true;
    _sessionSkipped.add(homeArtistKey(card.song));
    final remaining = [
      for (final c in state.cards)
        if (c == card || !_hiddenNow(c)) c
    ];
    emit(state.copyWith(cards: List.unmodifiable(remaining)));
    await show(state.index + 1);
  }

  bool _hiddenNow(ExploreCard card) =>
      host.hiddenTrackIds.contains(card.song.id) ||
      host.hiddenArtistKeys.contains(homeArtistKey(card.song));

  /// Switches the feed's slice. Cards after the current one are re-picked.
  Future<void> setMode(ExploreMode mode) async {
    if (mode == state.mode) return;
    final keep = state.cards.take(state.index + 1).toList();
    _pool.clear();
    emit(state.copyWith(
        mode: mode, cards: List.unmodifiable(keep), exhausted: false));
    await _topUp();
    if (state.active && state.cards.length > state.index + 1) {
      await show(state.index + 1);
    }
  }

  void setLoop(bool value) => emit(state.copyWith(loop: value));

  /// Pull to refresh at the end of the feed.
  Future<void> retry() async {
    emit(state.copyWith(exhausted: false));
    await _topUp();
    if (state.active) await _playCurrent();
  }

  Map<String, Object> get persisted => {
        'exploreSeen': Map<String, int>.from(_seen),
        'exploreArms': {
          for (final entry in _arms.entries)
            entry.key.name: entry.value.toJson()
        },
        'exploreMode': state.mode.name,
        'exploreLoop': state.loop,
      };

  void restore(Map<String, dynamic> data) {
    final seen = data['exploreSeen'];
    if (seen is Map) {
      for (final entry in seen.entries) {
        if (entry.value is num) {
          _seen[entry.key.toString()] = (entry.value as num).toInt();
        }
      }
    }
    final arms = data['exploreArms'];
    if (arms is Map) {
      for (final arm in ExploreArm.values) {
        final stats = ExploreArmStats.tryParse(arms[arm.name]);
        if (stats != null) _arms[arm] = stats;
      }
    }
    final mode = ExploreMode.values
        .where((m) => m.name == data['exploreMode'])
        .firstOrNull;
    emit(state.copyWith(
        mode: mode ?? ExploreMode.forYou, loop: data['exploreLoop'] == true));
  }

  /// Frees the preview players now (the app is quitting); the next clip
  /// would create a fresh engine.
  Future<void> releasePreview() async {
    final engine = _engine;
    _engine = null;
    await _events?.cancel();
    _events = null;
    await engine?.dispose();
  }

  @override
  Future<void> close() async {
    _closed = true;
    progress.dispose();
    await _events?.cancel();
    await _engine?.dispose();
    return super.close();
  }
}
