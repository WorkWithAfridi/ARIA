part of '../app.dart';

extension _HomeRefresh on MusicSession {
  Future<void> _warmRelatedTracks() async {
    if (_closed || offline) return;
    final profile = _listeningProfile(_clock());
    final hiddenArtists = library.state.hiddenArtists.keys.toSet();
    final hiddenTracks = library.state.hiddenTracks.keys.toSet();
    final representative = <String>[];
    for (final key in profile.rankedArtists().take(3)) {
      for (final id in profile.rankedTrackIds()) {
        final song = catalog.lookup(id);
        if (song != null && homeArtistKey(song) == key) {
          representative.add(id);
          break;
        }
      }
    }
    // One song from the most recently changed playlist, rotating daily, so
    // its vibe has related candidates before it is ever played.
    String? playlistSeed;
    final edited = [...playlists]..sort((a, b) =>
        library.metaFor(b).updatedAt.compareTo(library.metaFor(a).updatedAt));
    final vibeIds = edited.isEmpty
        ? const <String>[]
        : playlistTracks[edited.first] ?? const <String>[];
    if (vibeIds.length >= HomeFeedSession.minVibeSongs) {
      playlistSeed = vibeIds[stableHash(homeDayKey(_clock())) % vibeIds.length];
    }
    // Two songs of every taste, another pair each day, so Home and the mixes
    // are not built around the loudest taste alone.
    final day = stableHash(homeDayKey(_clock()));
    final byTaste = <String>[
      for (var turn = 0; turn < 2; turn++)
        for (final taste in tastes.take(4))
          if (!taste.muted && taste.songs.isNotEmpty)
            taste.songs[(day + turn) % min(taste.songs.length, 6)]
    ];
    final seedIds = <String>{
      if (tasteSeed != null) tasteSeed!.id,
      ..._extraSeeds.take(3).map((song) => song.id),
      if (playlistSeed != null) playlistSeed,
      ...recentlyPlayed.take(3),
      ...byTaste,
      ...profile.rankedTrackIds().take(3),
      ...representative.take(2),
      ...likes.take(2),
    }.where((id) {
      if (hiddenTracks.contains(id)) return false;
      final song = catalog.lookup(id);
      return song == null || !hiddenArtists.contains(homeArtistKey(song));
    });
    await Future.wait(seedIds.take(MusicSession.maxWarmedSeeds).map((id) async {
      final seed = catalog.lookup(id);
      if (seed != null && !_related.isFresh(id)) {
        await _related.learn(seed, register: false);
      }
    }));
    final warmedTracks =
        seedIds.expand((id) => _related.tracks[id] ?? const <Song>[]).toList();
    if (!_closed && warmedTracks.isNotEmpty) catalog.register(warmedTracks);
  }

  Future<void> _refreshHome() async {
    if (_closed || offline) return;
    await Future.wait([
      catalog
          .discover(
              query: homeDiscoveryQuery,
              personalized: hasListeningTaste,
              seeded: tasteSeed != null)
          .then((_) async {
        if (_closed || offline || !homeChips.supported) return;
        homeChips.setChips((repository as HomeChipsRepository).homeChips);
        // Pull to refresh also reloads the shelf the listener is looking at.
        if (homeChips.state.selected != null) await homeChips.reload();
      }),
      _warmRelatedTracks(),
      catalog.discoverItems(topTasteArtists.firstOrNull ??
          tasteSeed?.title ??
          (recent.isNotEmpty ? recent.first : 'new music')),
    ]);
  }
}
