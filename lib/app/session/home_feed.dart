part of '../app.dart';

/// A local projection of listening evidence, never a network request.
class HomeShelf {
  HomeShelf(this.title, this.hint, Iterable<Song> tracks)
      : tracks = List.unmodifiable(tracks);
  final String title, hint;
  final List<Song> tracks;
}

class HomeFeed {
  HomeFeed({
    required this.personalized,
    required Iterable<Song> quickPicks,
    Iterable<Song>? quickPickPlaylist,
    required Iterable<Song> mix,
    required Iterable<Song> discoveries,
    required Iterable<HomeShelf> shelves,
    Iterable<CollectionPreview> artists = const [],
    Iterable<CollectionPreview> collections = const [],
    Iterable<String> shown = const [],
  })  : quickPicks = List.unmodifiable(quickPicks),
        quickPickPlaylist = List.unmodifiable(quickPickPlaylist ?? quickPicks),
        mix = List.unmodifiable(mix),
        discoveries = List.unmodifiable(discoveries),
        shelves = List.unmodifiable(shelves),
        artists = List.unmodifiable(artists),
        collections = List.unmodifiable(collections),
        shown = List.unmodifiable(shown);

  final bool personalized;
  final List<Song> quickPicks, quickPickPlaylist, mix, discoveries;
  final List<HomeShelf> shelves;
  final List<CollectionPreview> artists, collections;

  /// Identities of the songs this feed puts on screen (Quick picks and the
  /// first of each shelf). Used to rotate tomorrow's feed away from repeats.
  final List<String> shown;
}

/// What Home shows while a provider chip (a mood or activity) is selected.
class HomeChipPage {
  HomeChipPage(
      {Iterable<HomeShelf> shelves = const [],
      Iterable<CollectionPreview> artists = const [],
      Iterable<CollectionPreview> collections = const []})
      : shelves = List.unmodifiable(shelves),
        artists = List.unmodifiable(artists),
        collections = List.unmodifiable(collections);
  final List<HomeShelf> shelves;
  final List<CollectionPreview> artists, collections;
  bool get isEmpty =>
      shelves.isEmpty && artists.isEmpty && collections.isEmpty;
}

extension HomeFeedSession on MusicSession {
  /// Orders a chip's songs by how well their artists fit this listener and
  /// drops hidden and disliked music. Sections keep the provider's order, and
  /// songs the listener has no signal on keep theirs.
  HomeChipPage _computeChipPage(List<DiscoverySection> sections, DateTime now) {
    final profile = _listeningProfile(now);
    final hiddenTrackIds = library.state.hiddenTracks.keys.toSet();
    final hiddenArtistKeys = library.state.hiddenArtists.keys.toSet();
    String identity(Song song) => song.videoId?.trim().isNotEmpty == true
        ? song.videoId!.trim()
        : song.id;
    bool blocked(Song song) =>
        hiddenTrackIds.contains(song.id) ||
        hiddenArtistKeys.contains(homeArtistKey(song)) ||
        profile.isDisliked(song.id);
    double fit(Song song) =>
        min(profile.artistAffinity(homeArtistKey(song)), 40) * 2 -
        min(40.0, 10 * max(0.0, profile.skipPressure(homeArtistKey(song)) - 1));
    final shelves = <HomeShelf>[];
    final artists = <String, CollectionPreview>{};
    final collections = <String, CollectionPreview>{};
    for (final section in sections) {
      final seen = <String>{};
      final tracks = section.tracks
          .where((song) =>
              song.id.trim().isNotEmpty &&
              song.title.trim().isNotEmpty &&
              !blocked(song) &&
              seen.add(identity(song)))
          .toList();
      final order = {for (var i = 0; i < tracks.length; i++) tracks[i].id: i};
      tracks.sort((a, b) {
        final comparison = fit(b).compareTo(fit(a));
        return comparison != 0
            ? comparison
            : order[a.id]!.compareTo(order[b.id]!);
      });
      if (tracks.isNotEmpty) {
        shelves.add(HomeShelf(section.title,
            'From YouTube Music, with your familiar artists first.',
            tracks.take(30)));
      }
      for (final hit in section.artists) {
        final key = hit.title.trim().toLowerCase();
        if (key.isEmpty || hiddenArtistKeys.contains(key)) continue;
        artists.putIfAbsent(
            key,
            () => CollectionPreview(
                id: 'artist:$key',
                kind: 'Artist',
                title: hit.title,
                hint: profile.artistAffinity(key) > 0
                    ? 'From your listening & likes'
                    : 'To explore',
                familiar: profile.artistAffinity(key) > 0,
                providerId: hit.id,
                artworkUrl: hit.artworkUrl));
      }
      for (final hit in section.collections) {
        final key = '${hit.kind}:${hit.id}';
        collections.putIfAbsent(
            key,
            () => CollectionPreview(
                id: key,
                kind: hit.kind == 'album' ? 'Album' : 'Playlist',
                title: hit.title,
                hint: 'To explore',
                familiar: false,
                providerId: hit.id,
                artworkUrl: hit.artworkUrl));
      }
    }
    return HomeChipPage(
        shelves: shelves,
        artists: artists.values.take(12),
        collections: collections.values.take(12));
  }

  /// Pure projection of listening evidence at [now]; see [MusicSession.homeFeed]
  /// for the memoised accessor.
  HomeFeed _computeHomeFeed(DateTime now) {
    final startingSongOnly = tasteSeed != null &&
        playCounts.isEmpty &&
        recentlyPlayed.isEmpty &&
        likes.isEmpty;
    final seedCandidates = <String>{
      if (tasteSeed != null) tasteSeed!.id,
      ...homeSections
          .where((section) => section.id == 'taste-seed')
          .expand((section) => section.tracks)
          .map((song) => song.id),
      ...(_relatedTracksBySeed[tasteSeed?.id] ?? const <Song>[])
          .map((song) => song.id),
    };
    String identity(Song song) => song.videoId?.trim().isNotEmpty == true
        ? song.videoId!.trim()
        : song.id;
    String artist(Song song) => homeArtistKey(song);
    final profile = _listeningProfile(now);
    final hiddenTrackIds = library.state.hiddenTracks.keys.toSet();
    final hiddenArtistKeys = library.state.hiddenArtists.keys.toSet();
    final today = homeDayKey(now);
    final shownBefore = _recentShownCounts(now);
    int shownPenalty(Song song) => shownBefore[identity(song)] ?? 0;
    int dailyHash(Song song) => stableHash('$today|${identity(song)}');
    // Home draws candidates only from real evidence and typed sources, never
    // from the whole catalog: old search results must not become "discoveries".
    final poolIds = <String>{
      ...playCounts.keys,
      ...recentlyPlayed,
      ...likes,
      ...downloaded,
      ...playlistTracks.values.expand((ids) => ids),
      ...queue.map((song) => song.id),
      if (tasteSeed != null) tasteSeed!.id,
      // The repository's own starting catalog (the demo library, for example).
      ...repository.tracks.map((song) => song.id),
      ...homeSections.expand((section) => section.tracks).map((s) => s.id),
      ..._relatedTracksBySeed.values
          .expand((tracks) => tracks)
          .map((s) => s.id),
    };
    bool hasEvidence(Song song) =>
        song.id == tasteSeed?.id ||
        (playCounts[song.id] ?? 0) > 0 ||
        recentlyPlayed.contains(song.id) ||
        likes.contains(song.id);
    bool blocked(Song song) =>
        hiddenTrackIds.contains(song.id) ||
        hiddenArtistKeys.contains(artist(song)) ||
        profile.isDisliked(song.id);
    final unique = <String, Song>{};
    for (final song in availableTracks) {
      if (!poolIds.contains(song.id)) continue;
      if (startingSongOnly && !seedCandidates.contains(song.id)) continue;
      if (blocked(song)) continue;
      if (song.id.trim().isEmpty ||
          song.title.trim().isEmpty ||
          offline && song.isStream) continue;
      final previous = unique[identity(song)];
      if (previous == null || !hasEvidence(previous) && hasEvidence(song)) {
        unique[identity(song)] = song;
      }
    }
    final available = unique.values.toList();
    final recentRank = {
      for (var i = 0; i < recentlyPlayed.length; i++) recentlyPlayed[i]: i
    };
    bool familiar(Song song) =>
        song.id == tasteSeed?.id ||
        (playCounts[song.id] ?? 0) > 0 ||
        recentRank.containsKey(song.id) ||
        likes.contains(song.id);
    // Decayed taste, nudged toward what the listener plays at this time of day.
    double familiarity(Song song) =>
        profile.trackScore(song.id) * (1 + profile.daypartBoost(artist(song)));
    // Ties fall back to source order, or to a stable per-day shuffle when
    // [rotate] is set so near-equal songs change from one day to the next.
    List<Song> ranked(Iterable<Song> tracks, num Function(Song) score,
        {bool rotate = false}) {
      final list = tracks.toList();
      final order = {for (var i = 0; i < list.length; i++) list[i].id: i};
      final scores = {for (final song in list) song.id: score(song)};
      return list
        ..sort((a, b) {
          if (rotate) {
            final band = (scores[b.id]! * 2)
                .round()
                .compareTo((scores[a.id]! * 2).round());
            if (band != 0) return band;
            final hash = dailyHash(a).compareTo(dailyHash(b));
            if (hash != 0) return hash;
          } else {
            final comparison = scores[b.id]!.compareTo(scores[a.id]!);
            if (comparison != 0) return comparison;
          }
          return order[a.id]!.compareTo(order[b.id]!);
        });
    }

    List<Song> diverse(Iterable<Song> tracks, int limit) {
      final counts = <String, int>{};
      final ids = <String>{};
      final result = <Song>[];
      for (final song in tracks) {
        final key = artist(song);
        if (key.isNotEmpty && (counts[key] ?? 0) >= 2) continue;
        if (!ids.add(identity(song))) continue;
        result.add(song);
        if (key.isNotEmpty) counts[key] = (counts[key] ?? 0) + 1;
        if (result.length == limit) break;
      }
      return result;
    }

    final familiarTracks = ranked(available.where(familiar), familiarity);
    // Quick picks lean on the last week, then fall back to long-term taste.
    final quickFamiliar = ranked(
        familiarTracks,
        (song) =>
            familiarity(song) +
            1.5 * profile.weekScore(song.id) -
            3 * shownPenalty(song),
        rotate: true);
    final affinity = <String, double>{};
    for (final song in familiarTracks) {
      final key = artist(song);
      if (key.isEmpty || affinity.containsKey(key)) continue;
      affinity[key] = profile.artistAffinity(key);
    }
    final relatedScores = <String, int>{};
    final relatedArtists = <String>{};
    for (final seed in familiarTracks.take(5)) {
      final weight = 12 + max(0, familiarity(seed) / 4).round();
      for (final song in _relatedTracksBySeed[seed.id] ?? const <Song>[]) {
        relatedScores.update(identity(song), (value) => value + weight,
            ifAbsent: () => weight);
        if (artist(song).isNotEmpty) relatedArtists.add(artist(song));
      }
    }
    // Artists the provider names as similar to what the listener plays.
    final similarArtists = <String>{
      for (final seed in familiarTracks.take(5))
        for (final hit in _relatedArtistsBySeed[seed.id] ?? const <SearchHit>[])
          hit.title.trim().toLowerCase()
    }..removeWhere((key) => key.isEmpty || hiddenArtistKeys.contains(key));
    num relatedArtistBoost(Song song) => similarArtists.contains(artist(song))
        ? 16
        : relatedArtists.contains(artist(song))
            ? 12
            : 0;
    // Repeatedly skipped artists fade out of discovery for a while.
    double skipPenalty(Song song) =>
        min(40.0, 10 * max(0.0, profile.skipPressure(artist(song)) - 1));
    double discoveryScore(Song song) =>
        (relatedScores[identity(song)] ?? 0) * 3 +
        relatedArtistBoost(song) +
        min(affinity[artist(song)] ?? 0, 40) -
        4 * shownPenalty(song) -
        skipPenalty(song);
    final rankedDiscoveries = ranked(
        available.where((song) => !familiar(song)), discoveryScore,
        rotate: true);
    final discoveries = [...diverse(rankedDiscoveries, 30)];
    final discoveryIds = discoveries.map(identity).toSet();
    discoveries.addAll(
        rankedDiscoveries.where((song) => discoveryIds.add(identity(song))));
    final targetedIds = homeSections
        .where((section) => section.id == 'taste-seed')
        .expand((section) => section.tracks)
        .map((song) => song.id)
        .toSet();
    final recommended = familiarTracks.isEmpty
        ? rankedDiscoveries
        : rankedDiscoveries
            .where((song) =>
                discoveryScore(song) > 0 || targetedIds.contains(song.id))
            .toList();
    // Give new songs space immediately, even when a listener has lots of history.
    final candidates = [
      for (var i = 0;
          i < max(quickFamiliar.length, recommended.length);
          i++) ...[
        if (i < quickFamiliar.length) quickFamiliar[i],
        if (i < recommended.length) recommended[i],
      ]
    ];
    final picks = diverse(candidates, 6);
    final pickIds = picks.map(identity).toSet();
    // Prefer artist variety, but do not discard useful songs just to enforce a
    // hard quota when the listener's taste or provider results are narrow.
    for (final song in candidates) {
      if (picks.length >= 6) break;
      if (pickIds.add(identity(song))) picks.add(song);
    }
    final used = picks.map(identity).toSet();
    final shelves = <HomeShelf>[];
    void shelf(String title, String hint, Iterable<Song> candidates,
        {int limit = 30, bool keepSource = false}) {
      final list = candidates.toList();
      // Source/explanation shelves keep their relevant songs: stripping tracks
      // shown in Quick picks would leave only generic entries in Trending.
      final tracks = diverse(
          keepSource
              ? list
              : list.where((song) => !used.contains(identity(song))),
          limit);
      final ids = tracks.map(identity).toSet();
      for (final song in list) {
        if (tracks.length >= 30) break;
        if (ids.add(identity(song))) tracks.add(song);
      }
      if (tracks.isEmpty) return;
      used.addAll(tracks.map(identity));
      shelves.add(HomeShelf(title, hint, tracks));
    }

    shelf('Jump back in', 'Your recent listening, ready when you are.',
        recentTracks.where((song) => available.contains(song)),
        limit: 30);
    double relevance(Song song) =>
        min(affinity[artist(song)] ?? 0, 40) * 2 +
        (relatedScores[identity(song)] ?? 0) +
        relatedArtistBoost(song) -
        2 * shownPenalty(song) -
        skipPenalty(song);
    final playable =
        availableTracks.where((song) => !blocked(song)).map(identity).toSet();
    List<Song> providerTracks(DiscoverySection section) => ranked(
        section.tracks.where((song) =>
            song.title.trim().isNotEmpty && playable.contains(identity(song))),
        relevance);
    bool isTrending(DiscoverySection section) =>
        section.id.startsWith('charts-') ||
        RegExp(r'trend|chart', caseSensitive: false).hasMatch(section.title);
    bool isNewMusic(DiscoverySection section) =>
        RegExp(r'new music|new release|fresh|new album', caseSensitive: false)
            .hasMatch(section.title);
    final provider = offline
        ? <DiscoverySection>[]
        : homeSections
            .where((section) =>
                section.id != 'taste-seed' &&
                section.tracks.isNotEmpty &&
                !section.title.toLowerCase().contains('quick pick'))
            .toList();
    final priority = provider
        .where((section) => isTrending(section) || isNewMusic(section))
        .take(3)
        .toList();
    for (final section in priority) {
      shelf(
          section.title,
          familiarTracks.isEmpty
              ? 'More music to explore.'
              : isTrending(section)
                  ? 'Trending picks, with familiar and related artists first.'
                  : 'New music, with familiar and related artists first.',
          providerTracks(section),
          limit: 30,
          keepSource: true);
    }
    final seedArtists = <String>{};
    if (!offline) {
      for (final seed in familiarTracks) {
        if (seedArtists.length >= 2) break;
        final relatedIds = (_relatedTracksBySeed[seed.id] ?? const <Song>[])
            .map(identity)
            .toSet();
        if (relatedIds.isEmpty ||
            artist(seed).isEmpty ||
            !seedArtists.add(artist(seed))) continue;
        shelf(
            'More like ${seed.title}',
            seed.id == tasteSeed?.id
                ? 'Inspired by the song you chose · ${seed.artist}'
                : likes.contains(seed.id)
                    ? 'Inspired by a track you liked · ${seed.artist}'
                    : 'From your listening · ${seed.artist}',
            discoveries.where((song) => relatedIds.contains(identity(song))),
            keepSource: true);
      }
    }
    if (!offline && familiarTracks.isNotEmpty) {
      shelf(
          'From artists you return to',
          'More music from artists in your listening and favorites.',
          ranked(
              available.where((song) =>
                  !familiar(song) && (affinity[artist(song)] ?? 0) > 0),
              relevance));
    }
    shelf(
        offline
            ? 'Saved for you'
            : familiarTracks.isEmpty
                ? 'Start exploring'
                : 'Discover something new',
        offline
            ? 'Music available on this device.'
            : familiarTracks.isEmpty
                ? 'Find a favorite. Your home will grow with your listening.'
                : 'Unplayed tracks, ranked by your artists and related music.',
        discoveries);
    // Loved songs that have been quiet for a month or more.
    final forgotten = familiarTracks.where((song) =>
        song.id != tasteSeed?.id &&
        !recentRank.containsKey(song.id) &&
        (likes.contains(song.id) || (playCounts[song.id] ?? 0) >= 2) &&
        (profile.lastPlayedAgeDays(song.id) ?? double.infinity) >= 30);
    shelf(
        'Forgotten favorites',
        'Songs you loved a while ago.',
        ranked(forgotten,
            (song) => profile.lifetimeScore(song.id) - 2 * shownPenalty(song),
            rotate: true));
    shelf('More from your library',
        'Favorites and familiar tracks worth another listen.', familiarTracks);
    if (!offline) {
      final rest =
          provider.where((section) => !priority.contains(section)).toList();
      double sectionScore(DiscoverySection section) => providerTracks(section)
          .take(6)
          .fold<double>(0, (sum, song) => sum + relevance(song));
      final sourceOrder = {for (var i = 0; i < rest.length; i++) rest[i].id: i};
      final sectionScores = {
        for (final section in rest) section.id: sectionScore(section)
      };
      rest.sort((a, b) {
        final score = sectionScores[b.id]!.compareTo(sectionScores[a.id]!);
        return score != 0
            ? score
            : sourceOrder[a.id]!.compareTo(sourceOrder[b.id]!);
      });
      for (final section in rest.take(5 - priority.length)) {
        shelf(
            section.title,
            familiarTracks.isEmpty
                ? 'More music to explore.'
                : 'More to explore, inspired by your listening.',
            providerTracks(section),
            keepSource: true);
      }
    }
    final mix = <Song>[];
    final mixIds = <String>{};
    for (var i = 0; i < max(picks.length, discoveries.length); i++) {
      for (final song in [
        if (i < picks.length) picks[i],
        if (i < discoveries.length) discoveries[i],
      ]) {
        if (mix.length < 30 && mixIds.add(identity(song))) mix.add(song);
      }
    }
    final browse = _homeBrowseItems(available, familiarTracks, discoveries);
    return HomeFeed(
        personalized: familiarTracks.isNotEmpty,
        quickPicks: picks,
        quickPickPlaylist: candidates.take(60),
        mix: mix,
        discoveries: discoveries,
        shelves: shelves,
        artists: browse.$1,
        collections: browse.$2,
        shown: {
          ...picks.map(identity),
          for (final shelf in shelves) ...shelf.tracks.take(8).map(identity),
        });
  }

  (List<CollectionPreview>, List<CollectionPreview>) _homeBrowseItems(
      List<Song> available, List<Song> familiar, List<Song> discoveries) {
    String name(String value) => value.trim().toLowerCase();
    String? validId(String? id) => id?.trim().isNotEmpty == true ? id : null;
    final familiarIds = familiar.map((song) => song.id).toSet();
    final startingSongOnly = tasteSeed != null &&
        playCounts.isEmpty &&
        recentlyPlayed.isEmpty &&
        likes.isEmpty;
    final familiarArtists = familiar.map((song) => name(song.artist)).toSet();
    final artistGroups = <String, List<Song>>{};
    final albumGroups = <String, List<Song>>{};
    final playlistGroups = <String, List<Song>>{};
    // Listening order leads the candidates, followed by ranked discoveries.
    final ordered = <String, Song>{
      for (final song in [...familiar, ...discoveries, ...available])
        song.id: song
    }.values;
    for (final song in ordered) {
      if (song.artist.trim().isNotEmpty && song.artist != 'YouTube Music') {
        artistGroups.putIfAbsent(name(song.artist), () => []).add(song);
      }
      // A remote track's title is often an album fallback, not a real release.
      if (song.album.trim().isNotEmpty &&
          (!song.isStream || validId(song.providerAlbumId) != null)) {
        final key = song.isStream ? song.providerAlbumId! : song.albumId;
        albumGroups.putIfAbsent(key, () => []).add(song);
      }
      if (validId(song.providerPlaylistId) != null &&
          song.providerPlaylistName?.trim().isNotEmpty == true) {
        playlistGroups
            .putIfAbsent(song.providerPlaylistId!, () => [])
            .add(song);
      }
    }
    final artists = <String, CollectionPreview>{};
    final collections = <String, CollectionPreview>{};
    for (final entry in artistGroups.entries) {
      final track = entry.value.first;
      final known = familiarArtists.contains(entry.key);
      artists[entry.key] = CollectionPreview(
          id: 'artist:${entry.key}',
          kind: 'Artist',
          title: track.artist,
          hint: known
              ? startingSongOnly
                  ? 'From your starting song'
                  : 'From your listening & likes'
              : 'To explore',
          familiar: known,
          providerId: offline
              ? null
              : entry.value
                  .map((song) => validId(song.providerArtistId))
                  .whereType<String>()
                  .firstOrNull,
          tracks: entry.value);
    }
    for (final entry in albumGroups.entries) {
      final track = entry.value.first;
      final known = entry.value.any((song) => familiarIds.contains(song.id));
      collections['album:${entry.key}'] = CollectionPreview(
          id: 'album:${entry.key}',
          kind: 'Album',
          title: track.album,
          hint: known
              ? startingSongOnly
                  ? 'From your starting song'
                  : 'In your listening & likes'
              : 'To explore',
          familiar: known,
          tracks: entry.value,
          artworkUrl: track.artworkUrl,
          providerId: offline ? null : validId(track.providerAlbumId));
    }
    for (final entry in playlistGroups.entries) {
      final track = entry.value.first;
      final known = entry.value.any((song) => familiarIds.contains(song.id));
      collections['playlist:${entry.key}'] = CollectionPreview(
          id: 'playlist:${entry.key}',
          kind: 'Playlist',
          title: track.providerPlaylistName!,
          familiar: known,
          hint: known
              ? startingSongOnly
                  ? 'From your starting song'
                  : 'In your listening & likes'
              : 'To explore',
          providerId: offline ? null : entry.key,
          tracks: entry.value);
    }
    for (final title in playlists) {
      final tracks = tracksForPlaylist(title)
          .where((song) => available.contains(song))
          .toList();
      if (offline && tracks.isEmpty) continue;
      final key = 'local-playlist:${playlistIds[title] ?? title}';
      collections[key] = CollectionPreview(
          id: key,
          kind: 'Playlist',
          title: title,
          hint: 'Your library',
          familiar: true,
          tracks: tracks);
    }
    if (!offline) {
      // Typed search results first, then the provider's own recommendations:
      // Home shelf artists and playlists, and each familiar song's Related
      // page (similar artists, albums and playlists).
      final hiddenArtistKeys = library.state.hiddenArtists.keys.toSet();
      final items = [
        ...catalog.state.discoveryItems,
        ...homeSections.expand((section) => section.artists),
        ...homeSections.expand((section) => section.collections),
        for (final seed in familiar.take(5)) ...[
          ...?_relatedArtistsBySeed[seed.id],
          ...?_relatedCollectionsBySeed[seed.id],
        ],
      ];
      for (final item in items) {
        if (validId(item.id) == null || item.title.trim().isEmpty) continue;
        if (item.kind == 'artist' && hiddenArtistKeys.contains(name(item.title))) {
          continue;
        }
        if (item.kind == 'artist') {
          final key = name(item.title);
          final previous = artists[key];
          final known = familiarArtists.contains(key);
          artists[key] = CollectionPreview(
              id: 'artist:$key',
              kind: 'Artist',
              title: item.title,
              hint: known
                  ? startingSongOnly
                      ? 'From your starting song'
                      : 'From your listening & likes'
                  : 'To explore',
              familiar: known,
              providerId: item.id,
              artworkUrl: item.artworkUrl ?? previous?.artworkUrl,
              tracks: previous?.tracks ?? const []);
        } else if (item.kind == 'album' || item.kind == 'playlist') {
          final key = '${item.kind}:${item.id}';
          final previous = collections[key];
          collections[key] = CollectionPreview(
              id: key,
              kind: item.kind == 'album' ? 'Album' : 'Playlist',
              title: item.title,
              hint: previous?.hint ?? 'To explore',
              familiar: previous?.familiar ?? false,
              providerId: item.id,
              artworkUrl: item.artworkUrl ?? previous?.artworkUrl,
              tracks: previous?.tracks ?? const []);
        }
      }
    }
    List<CollectionPreview> alternate(
        Iterable<CollectionPreview> first, Iterable<CollectionPreview> second) {
      final a = first.toList(), b = second.toList();
      return [
        for (var i = 0; i < max(a.length, b.length); i++) ...[
          if (i < a.length) a[i],
          if (i < b.length) b[i],
        ]
      ];
    }

    List<CollectionPreview> balanced(Iterable<CollectionPreview> items) =>
        alternate(items.where((item) => item.kind == 'Album'),
            items.where((item) => item.kind == 'Playlist'));
    return (
      alternate(artists.values.where((item) => item.familiar),
          artists.values.where((item) => !item.familiar)).take(8).toList(),
      alternate(balanced(collections.values.where((item) => item.familiar)),
              balanced(collections.values.where((item) => !item.familiar)))
          .take(8)
          .toList(),
    );
  }
}
