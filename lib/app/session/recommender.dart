part of '../app.dart';

/// Everything about the listener that ranking needs, worked out once per
/// change in listening and shared by the queue, Home and Explore.
class _ListenerModel {
  _ListenerModel(
      {required this.profile,
      required this.memory,
      required this.taste,
      required this.artistVectors,
      required this.tastes,
      required this.versions,
      required this.likes});
  final ListeningProfile profile;
  final ListeningMemory memory;
  final TasteModel taste;
  final Map<String, TasteVector> artistVectors;
  final List<Taste> tastes;

  /// Kinds of version ("live", "slowed") the listener plays by choice.
  final Set<String> versions;
  final Set<String> likes;

  /// Closeness to [vector], 0..1. A song the model has not seen takes its
  /// artist's place, a little less surely.
  double fit(Song song, TasteVector? vector) {
    if (vector == null) return 0;
    if (taste.knows(song.id)) return max(0, taste.fit(song.id, vector));
    return max(
        0, .8 * TasteVector.cosine(artistVectors[homeArtistKey(song)], vector));
  }

  /// Closeness to the nearest taste the listener has not muted.
  double tasteFit(Song song) => tastes
      .where((taste) => !taste.muted)
      .fold(0.0, (best, taste) => max(best, fit(song, taste.vector)));

  bool knows(Song song) => memory.knows(song.id) || likes.contains(song.id);

  ListenerView view(RecRanker ranker,
          {TasteVector? session,
          Map<String, double> rejects = const {},
          double Function(Song)? soundsRejected,
          double Function(Song)? shown,
          SoundProfile? Function(Song)? sound}) =>
      ListenerView(
          ranker: ranker,
          sessionFit: (song) => fit(song, session),
          tasteFit: tasteFit,
          artistAffinity: (song) =>
              min(profile.artistAffinity(homeArtistKey(song)), 40) / 40,
          memory: (song) => memory.replay(song.id),
          sessionReject: (song) => rejects[homeArtistKey(song)] ?? 0,
          soundsRejected: soundsRejected ?? (_) => 0,
          skipPressure: (song) =>
              min(profile.skipPressure(homeArtistKey(song)), 3) / 3,
          daypart: (song) =>
              profile.daypartBoost(homeArtistKey(song)) /
              ListeningProfile.maxDaypartBoost,
          shown: shown ?? (_) => 0,
          knows: knows,
          playsVersion: versions.contains,
          sound: sound ?? (_) => null);
}

extension RecommenderSession on MusicSession {
  static const vibeSourceKind = MusicSession.vibeSourceKind;

  _ListenerModel get _listenerModel {
    final taste = tasteModel;
    final now = _clock();
    final key = <Object?>[
      taste,
      playback.state.events,
      playCounts,
      likes,
      savedCollections,
      tasteSeed,
      _tasteEdits,
      // Rest times and decay move slowly: a quarter of an hour is enough.
      now.millisecondsSinceEpoch ~/ (15 * Duration.millisecondsPerMinute),
    ];
    final cached = _listenerCache, previous = _listenerKey;
    if (cached != null && previous != null) {
      var same = true;
      for (var i = 0; i < key.length && same; i++) {
        same = identical(previous[i], key[i]) || previous[i] == key[i];
      }
      if (same) return cached;
    }
    final profile = _listeningProfile(now);
    final memory = ListeningMemory(
        listens: Signals.grade(playback.state.events),
        playCounts: playCounts,
        likes: likes,
        nowMs: now.millisecondsSinceEpoch);
    String? artistOf(String id) {
      final song = catalog.lookup(id);
      return song == null ? null : homeArtistKey(song);
    }

    final versions = <String, int>{};
    for (final id in memory.songs) {
      final song = catalog.lookup(id);
      if (song == null) continue;
      for (final version in songVersions(song)) {
        versions.update(version, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    // Groups are found again only when the evidence changed, so mixes do not
    // move while the listener looks at them.
    final names = <String, String>{};
    final weights = <String, double>{};
    for (final id in profile.rankedTrackIds().take(Tastes.maxSongs)) {
      final score = profile.trackScore(id);
      if (score <= 0 || library.state.hiddenTracks.containsKey(id)) continue;
      final song = catalog.lookup(id);
      if (song == null) continue;
      final artist = homeArtistKey(song);
      if (library.state.hiddenArtists.containsKey(artist)) continue;
      // Square root: one song on repeat is not a whole taste.
      weights[id] = sqrt(score);
      names.putIfAbsent(artist, () => song.artist);
    }
    final tastes = Tastes.group(
        weights: weights,
        model: taste,
        artistOf: artistOf,
        artistName: (key) => names[key] ?? key,
        previous: _tastes);
    _tastes = tastes.isEmpty ? _tastes : tastes;
    _listenerKey = key;
    return _listenerCache = _ListenerModel(
        profile: profile,
        memory: memory,
        taste: taste,
        artistVectors: taste.artistVectors(artistOf),
        tastes: tastes,
        versions: {
          for (final entry in versions.entries)
            if (entry.value >= 2) entry.key
        },
        likes: likes);
  }

  /// The listener's tastes, strongest first (Settings → Your taste).
  List<Taste> get tastes => _listenerModel.tastes;

  void _editTaste(String id, Taste Function(Taste) change) {
    _tastes = [
      for (final taste in _listenerModel.tastes)
        taste.id == id ? change(taste) : taste
    ];
    _tasteEdits++;
    catalog.refreshProjections();
    autoplay.refresh();
    if (persist) unawaited(save());
  }

  void renameTaste(String id, String name) => _editTaste(
      id,
      (taste) => name.trim().isEmpty
          ? taste.copyWith(renamed: false)
          : taste.copyWith(name: name.trim(), renamed: true));

  void muteTaste(String id, bool muted) =>
      _editTaste(id, (taste) => taste.copyWith(muted: muted));

  /// Forgets what ranking learned: weights, sources, tastes and radios.
  /// Listening history, likes and playlists stay.
  void resetTaste() {
    _learning
      ..reset()
      ..learnedUpTo = _clock().millisecondsSinceEpoch;
    _tastes = const [];
    _tasteEdits++;
    _radioLists.clear();
    _radioVersion++;
    _sounds.clear();
    autoplay.forget();
    catalog.refreshProjections();
    if (persist) unawaited(save());
  }

  /// "Not now" for the song playing also moves on from it.
  void notNow(Song song) {
    final playing = current.id == song.id;
    autoplay.notNow(song);
    if (playing) next();
  }

  /// Whether this device's engine can measure what it plays (Android).
  bool get canMeasureSound =>
      _engine is SpectrumAudioEngine &&
      Features.current.has(Feature.audioAnalyzer);

  void setSoundOrder(bool value) {
    soundOrder.value = value;
    if (value) {
      _watchSound(playback.state);
    } else {
      _soundTimer?.cancel();
    }
    if (persist) unawaited(save());
  }

  /// Takes three short spectrum readings of each song, half a minute apart.
  /// Runs on a change of song or play state, not on progress ticks.
  void _watchSound(PlaybackState state) {
    if (!soundOrder.value || !canMeasureSound) return;
    final key = state.playing && !state.busy ? state.current.id : null;
    if (key == _soundKey) return;
    _soundKey = key;
    _soundTimer?.cancel();
    if (key == null) return;
    final engine = _engine as SpectrumAudioEngine;
    var readings = 0;
    _soundTimer = Timer.periodic(const Duration(seconds: 30), (timer) async {
      if (++readings >= 3) timer.cancel();
      // The first call only switches the tap on.
      await engine.spectrum();
      await Future<void>.delayed(const Duration(milliseconds: 400));
      final spectrum = await engine.spectrum();
      await engine.stopSpectrum();
      if (_closed || _soundKey != key || spectrum == null) return;
      final sample = SoundProfile.fromSpectrum(spectrum);
      if (sample != null) _sounds.add(key, sample);
    });
  }

  /// Quality figures kept on this device (docs/RECOMMENDER.md §6).
  RecommendationReport get recommendationReport =>
      RecommendationReport.of(Signals.grade(playback.state.events), likes,
          reactions: _learning.ranker.updates);

  ListenerView _queueListener(AutoplayContext context) =>
      _listenerModel.view(_learning.ranker,
          session: _queueDirection(context),
          rejects: context.rejects,
          soundsRejected: _resemblesSkips(context.listens),
          sound: soundOrder.value ? (song) => _sounds.of(song.id) : null);

  /// How much a song sounds like what was skipped rather than what was let
  /// play, 0..1. Two skips of a kind count in full, one counts half.
  double Function(Song) _resemblesSkips(List<GradedListen> listens) {
    final model = _listenerModel;
    final no = <String, double>{}, yes = <String, double>{};
    for (final listen in listens) {
      final id = listen.event.songId;
      if (listen.value <= Signals.rejected) {
        no[id] = (no[id] ?? 0) - listen.value;
      } else if (listen.value >= Signals.accepted) {
        yes[id] = (yes[id] ?? 0) + listen.value;
      }
    }
    final away = model.taste.centroid(no), toward = model.taste.centroid(yes);
    if (away == null) return (_) => 0;
    final sure = min(1.0, no.length / 2);
    return (song) => max(
        0,
        sure *
            (model.fit(song, away) -
                (toward == null ? .3 : model.fit(song, toward))));
  }

  /// Where this queue is heading: the songs it is blended from, held to the
  /// playlist's vibe when one is playing.
  TasteVector? _queueDirection(AutoplayContext context) {
    final session = tasteModel.centroid(
        {for (final entry in context.seeds.entries) entry.key.id: entry.value});
    final vibe = _vibe, source = playback.state.source;
    final follows = vibe != null &&
        source != null &&
        source.kind == vibeSourceKind &&
        source.title == vibe.source;
    if (!follows) {
      _vibe = null;
      return session;
    }
    // From its songs, not a stored vector: every training lays out the space
    // afresh.
    return TasteVector.blend(
        tasteModel.centroid({for (final id in vibe.songs) id: 1}), session, .6);
  }

  /// Queue candidates that need no request.
  List<CandidateList> _localCandidates(AutoplayContext context) {
    final model = _listenerModel;
    final direction = _queueDirection(context);
    if (direction == null) return const [];
    final artists = {
      for (final song in context.seeds.keys) homeArtistKey(song)
    };
    List<Song> best(Iterable<Song> songs, double Function(Song) score) {
      final scores = {for (final song in songs) song: score(song)}
        ..removeWhere((_, value) => value <= 0);
      return (scores.keys.toList()
            ..sort((a, b) {
              final order = scores[b]!.compareTo(scores[a]!);
              return order != 0 ? order : a.id.compareTo(b.id);
            }))
          .take(30)
          .toList();
    }

    final known = best(
        resolveIds(model.memory.songs).where(
            (song) => song.isStream && !model.profile.isDisliked(song.id)),
        (song) {
      final fit = model.fit(song, direction);
      final near = artists.contains(homeArtistKey(song));
      return fit < .3 && !near
          ? 0
          : model.memory.replay(song.id) * max(fit, near ? .5 : 0);
    });
    final close = best(
        knownTracks.where((song) =>
            song.isStream && !model.knows(song) && model.taste.knows(song.id)),
        (song) {
      final fit = model.fit(song, direction);
      return fit < .5 ? 0 : fit;
    });
    return [
      if (known.isNotEmpty)
        CandidateList('library', known,
            source: CandidateSource.library, weight: .5),
      if (close.isNotEmpty)
        CandidateList('taste', close,
            source: CandidateSource.taste, weight: .3),
    ];
  }

  /// Where to look when the listener turned down everything so far: strong
  /// songs of their other tastes.
  List<Song> _fallbackSeeds(AutoplayContext context) {
    final model = _listenerModel;
    final direction = _queueDirection(context);
    final ordered = [...model.tastes.where((taste) => !taste.muted)]..sort(
        (a, b) => TasteVector.cosine(b.vector, direction)
            .compareTo(TasteVector.cosine(a.vector, direction)));
    return [
      for (final taste in ordered)
        ...resolveIds(taste.songs.take(3)).where((song) =>
            song.isStream && !context.rejects.containsKey(homeArtistKey(song)))
    ];
  }

  static const _radioFresh = Duration(days: 7);

  void _rememberRadioPage(Song seed, List<Song> page) {
    final ids = {
      for (final song in page)
        if (song.id.isNotEmpty && song.id != seed.id) song.id
    }.take(MusicSession.maxRadioSongs).toList();
    if (ids.isEmpty) return;
    _radioLists.remove(seed.id);
    _radioLists[seed.id] = (at: _clock().millisecondsSinceEpoch, ids: ids);
    while (_radioLists.length > MusicSession.maxRadioSeeds) {
      _radioLists.remove(_radioLists.keys.first);
    }
    _radioVersion++;
  }

  /// A radio from the last few days, when most of its songs are still known.
  List<Song>? _cachedRadio(Song seed) {
    final saved = _radioLists[seed.id];
    if (saved == null ||
        _clock().millisecondsSinceEpoch - saved.at >
            _radioFresh.inMilliseconds) {
      return null;
    }
    final songs = resolveIds(saved.ids);
    return songs.length < 20 || songs.length < saved.ids.length * .7
        ? null
        : songs;
  }

  void _onPlanned(List<PlannedSong> planned) => _learning.plan(
      {for (final song in planned) song.song.id: song.features},
      _clock().millisecondsSinceEpoch);

  /// Teaches the ranker from new listening events; runs when the event log
  /// changes (a listen ended), never on progress ticks.
  void _learnFromEvents(PlaybackState state) {
    if (identical(state.events, _learnedEvents) || _restoring) return;
    _learnedEvents = state.events;
    _learning.learn(
        state.events, _clock().millisecondsSinceEpoch, Signals.value);
    autoplay.refresh();
  }

  /// One mix per taste: songs to hear again and songs to find, blended from
  /// that taste's own radios. Changes once a day.
  List<CollectionPreview> _tasteMixes(DateTime now, {required bool offline}) {
    if (offline || !repository.isOnline) return const [];
    final model = _listenerModel;
    final day = homeDayKey(now);
    final hidden = library.state;
    final out = <CollectionPreview>[];
    final used = <String>{};
    for (final taste in model.tastes) {
      if (taste.muted) continue;
      final own = resolveIds(taste.songs).where(isPlayable).toList();
      final lists = <CandidateList>[
        for (final song in own)
          if (_radioLists[song.id] case final radio?)
            CandidateList(song.id, resolveIds(radio.ids), seed: song)
          else if (_related.tracks[song.id] case final related?)
            CandidateList(song.id, related, seed: song, weight: .8)
      ];
      if (lists.isEmpty) continue;
      // Another part of the taste leads each day.
      final turn = stableHash('$day|${taste.id}') % lists.length;
      final today = [...lists.skip(turn), ...lists.take(turn)].take(8);
      final replays = [...own]..sort((a, b) =>
          model.memory.replay(b.id).compareTo(model.memory.replay(a.id)));
      final planned = QueuePlanner.plan(QueueRequest(
          lists: [
            ...today,
            CandidateList('library', replays,
                source: CandidateSource.library, weight: 1.2)
          ],
          listener: model.view(_learning.ranker, session: taste.vector),
          count: 40,
          familiarShare: .5,
          exclude: used,
          hiddenSongs: hidden.hiddenTracks.keys.toSet(),
          hiddenArtists: hidden.hiddenArtists.keys.toSet(),
          playable: isPlayable));
      if (planned.length < 12) continue;
      used.addAll([for (final p in planned) songIdentity(p.song)]);
      out.add(CollectionPreview(
          id: 'mix:${taste.id}',
          kind: 'Mix',
          title: taste.renamed ? taste.name : '${taste.name} mix',
          hint: 'Made for you today',
          familiar: true,
          tracks: [for (final p in planned) p.song]));
    }
    return out;
  }

  Map<String, Object> get _learningSnapshot => {
        'v': 1,
        'learning': _learning.toJson(),
        'radios': {
          for (final entry in _radioLists.entries)
            entry.key: {'t': entry.value.at, 's': entry.value.ids}
        },
        'tastes': [for (final taste in _tastes) taste.toJson()],
        'queue': autoplay.toJson(),
        'soundOrder': soundOrder.value,
        'sounds': _sounds.toJson(),
      };

  /// Restores learning data. [legacy] is the main snapshot, where older
  /// versions kept the radios.
  void _restoreLearning(
      Map<String, dynamic>? data, Map<String, dynamic> legacy) {
    _learning.restore(data?['learning']);
    if (data == null) {
      // Older listens were never matched with what this ranker sees.
      _learning.learnedUpTo = playback.state.events.lastOrNull?.startedAt ?? 0;
    }
    final radios = data?['radios'] ?? legacy['radioLists'];
    if (radios is Map) {
      for (final entry in radios.entries.take(MusicSession.maxRadioSeeds)) {
        final value = entry.value;
        final ids = value is Map ? value['s'] : value;
        final at = value is Map ? value['t'] : 0;
        if (ids is! List) continue;
        _radioLists[entry.key.toString()] = (
          at: at is num ? at.toInt() : 0,
          ids: ids.whereType<String>().take(MusicSession.maxRadioSongs).toList()
        );
      }
      _radioVersion++;
    }
    final tastes = data?['tastes'];
    if (tastes is List) {
      _tastes = tastes.map(Taste.tryParse).whereType<Taste>().toList();
      _tasteEdits++;
    }
    _sounds.restore(data?['sounds']);
    soundOrder.value = data?['soundOrder'] == true;
    autoplay.restore(data?['queue']);
  }
}

/// How well recommendations land, from this device's own listening log.
class RecommendationReport {
  const RecommendationReport(
      {required this.played,
      required this.skipRate,
      required this.earlySkipRate,
      required this.newSongs,
      required this.newLiked,
      required this.reactions});

  factory RecommendationReport.of(List<GradedListen> listens, Set<String> likes,
      {required int reactions}) {
    final auto = [
      for (final listen in listens)
        if (listen.event.autoplay && !listen.event.explore) listen.event
    ];
    final skipped = auto.where((e) => e.outcome == ListeningOutcome.skipped);
    final heard = <String>{};
    final found = <String>{};
    for (final listen in listens) {
      final event = listen.event;
      if (heard.add(event.songId) && event.autoplay) found.add(event.songId);
    }
    double share(int n) => auto.isEmpty ? 0 : n / auto.length;
    return RecommendationReport(
        played: auto.length,
        skipRate: share(skipped.length),
        earlySkipRate: share(
            skipped.where((e) => e.listenedMs < Signals.quickSkipMs).length),
        newSongs: found.length,
        newLiked: found.where(likes.contains).length,
        reactions: reactions);
  }

  /// Autoplay songs in the log, and the share skipped.
  final int played;
  final double skipRate, earlySkipRate;

  /// Songs first heard through autoplay, and how many were liked.
  final int newSongs, newLiked;

  /// Reactions the ranker has learned from.
  final int reactions;
}
