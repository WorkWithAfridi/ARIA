part of '../app.dart';

/// Explore's view of the session: taste, hidden lists, playback hooks.
class _SessionExploreHost implements ExploreHost {
  _SessionExploreHost(this.s);
  final MusicSession s;

  @override
  ListeningProfile tasteProfile() => s._listeningProfile(s._clock());

  @override
  Set<String> get hiddenTrackIds => s.library.state.hiddenTracks.keys.toSet();

  @override
  Set<String> get hiddenArtistKeys =>
      s.library.state.hiddenArtists.keys.toSet();

  @override
  Set<String> get knownTrackIds =>
      {...s.playCounts.keys, ...s.likes, ...s.recentlyPlayed};

  @override
  List<SavedCollection> get followedArtists => [
        for (final item in s.savedCollections)
          if (item.kind == 'Artist' && item.providerId.isNotEmpty) item
      ];

  @override
  List<(Song, double)> tasteSeeds() {
    final profile = tasteProfile();
    final ids = <String>[
      ...profile.rankedTrackIds().take(20),
      ...s.likes.take(20),
      for (final seed in s.tasteSeeds) seed.id,
    ];
    final seen = <String>{};
    final seeds = <(Song, double)>[];
    var top = 0.0;
    for (final id in ids) {
      if (!seen.add(id)) continue;
      final song = s.catalog.lookup(id);
      if (song == null || (s.repository.isOnline && !song.isStream)) continue;
      final score = max(profile.trackScore(id), 0.0);
      top = max(top, score);
      seeds.add((song, score));
    }
    return [
      for (final (song, score) in seeds)
        (song, top <= 0 ? .5 : (score / top).clamp(.1, 1.0))
    ];
  }

  @override
  bool get isOffline => s.offline;

  @override
  Future<AudioSourceCandidate?> resolvePreview(Song song) async {
    final repository = s.repository;
    if (!repository.isOnline) {
      return AudioSourceCandidate(
          uri: Uri.parse('demo://${song.id}'),
          container: 'demo',
          codec: 'demo',
          bitrate: 0);
    }
    if (repository is! PlaybackResolver) return null;
    final sources = await (repository as PlaybackResolver).resolve(song);
    return sources.isEmpty ? null : sources.first;
  }

  @override
  Future<Duration?> hookFor(Song song) async {
    final videoId = song.videoId;
    if (videoId != null) {
      try {
        final hook = await CatalogPlatform.hook(videoId);
        if (hook != null) return hook;
      } catch (_) {}
    }
    if (!s.repository.isOnline) return null;
    final lyrics = await s._exploreLyrics.forSong(song);
    if (lyrics == null || !lyrics.synced) return null;
    return ExploreEngine.chorusStart(
        [for (final line in lyrics.lines) (at: line.at, text: line.text)],
        durationSeconds: song.duration);
  }

  @override
  void recordExploreListen(
          Song song, int listenedMs, ListeningOutcome outcome) =>
      s.playback.recordListening(ListeningEvent(
          songId: song.id,
          artistKey: homeArtistKey(song),
          startedAt: s._clock().millisecondsSinceEpoch - listenedMs,
          listenedMs: listenedMs,
          durationMs: song.duration * 1000,
          outcome: outcome,
          explore: true));

  @override
  bool get mainPlaying => s.playing;

  @override
  void pauseMainPlayback() {
    if (s.playing) s.toggle();
  }
}
