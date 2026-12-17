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
  })  : quickPicks = List.unmodifiable(quickPicks),
        quickPickPlaylist = List.unmodifiable(quickPickPlaylist ?? quickPicks),
        mix = List.unmodifiable(mix),
        discoveries = List.unmodifiable(discoveries),
        shelves = List.unmodifiable(shelves),
        artists = List.unmodifiable(artists),
        collections = List.unmodifiable(collections);

  final bool personalized;
  final List<Song> quickPicks, quickPickPlaylist, mix, discoveries;
  final List<HomeShelf> shelves;
  final List<CollectionPreview> artists, collections;
}

extension HomeFeedSession on MusicSession {
  HomeFeed get homeFeed {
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
    String artist(Song song) =>
        (song.artist.trim().isEmpty ? song.providerArtistId ?? '' : song.artist)
            .trim()
            .toLowerCase();
    bool hasEvidence(Song song) =>
        song.id == tasteSeed?.id ||
        (playCounts[song.id] ?? 0) > 0 ||
        recentlyPlayed.contains(song.id) ||
        likes.contains(song.id);
    final unique = <String, Song>{};
    for (final song in availableTracks) {
      if (startingSongOnly && !seedCandidates.contains(song.id)) continue;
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
    int familiarity(Song song) =>
        (song.id == tasteSeed?.id ? 24 : 0) +
        min(playCounts[song.id] ?? 0, 20) * 3 +
        (likes.contains(song.id) ? 8 : 0) +
        (recentRank.containsKey(song.id)
            ? max(0, 12 - recentRank[song.id]!) * 2
            : 0);
    List<Song> ranked(Iterable<Song> tracks, int Function(Song) score) {
      final list = tracks.toList();
      final order = {for (var i = 0; i < list.length; i++) list[i].id: i};
      return list
        ..sort((a, b) {
          final comparison = score(b).compareTo(score(a));
          return comparison != 0
              ? comparison
              : order[a.id]!.compareTo(order[b.id]!);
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
    final affinity = <String, int>{};
    for (final song in familiarTracks) {
      if (artist(song).isEmpty) continue;
      affinity.update(artist(song), (value) => value + familiarity(song),
          ifAbsent: () => familiarity(song));
    }
    final relatedScores = <String, int>{};
    final relatedArtists = <String>{};
    for (final seed in familiarTracks.take(5)) {
      final weight = 12 + (familiarity(seed) / 4).round();
      for (final song in _relatedTracksBySeed[seed.id] ?? const <Song>[]) {
        relatedScores.update(identity(song), (value) => value + weight,
            ifAbsent: () => weight);
        if (artist(song).isNotEmpty) relatedArtists.add(artist(song));
      }
    }
    int discoveryScore(Song song) =>
        (relatedScores[identity(song)] ?? 0) * 3 +
        (relatedArtists.contains(artist(song)) ? 12 : 0) +
        min(affinity[artist(song)] ?? 0, 40);
    final rankedDiscoveries =
        ranked(available.where((song) => !familiar(song)), discoveryScore);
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
          i < max(familiarTracks.length, recommended.length);
          i++) ...[
        if (i < familiarTracks.length) familiarTracks[i],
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
    int relevance(Song song) =>
        min(affinity[artist(song)] ?? 0, 40) * 2 +
        (relatedScores[identity(song)] ?? 0) +
        (relatedArtists.contains(artist(song)) ? 12 : 0);
    final playable = availableTracks.map(identity).toSet();
    List<Song> providerTracks(DiscoverySection section) => ranked(
        section.tracks.where((song) =>
            song.title.trim().isNotEmpty && playable.contains(identity(song))),
        relevance);
    bool isTrending(DiscoverySection section) =>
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
    shelf('More from your library',
        'Favorites and familiar tracks worth another listen.', familiarTracks);
    if (!offline) {
      final rest =
          provider.where((section) => !priority.contains(section)).toList();
      int sectionScore(DiscoverySection section) => providerTracks(section)
          .take(6)
          .fold<int>(0, (sum, song) => sum + relevance(song));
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
        collections: browse.$2);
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
      final items = [
        ...catalog.state.discoveryItems,
        ...homeSections.expand((section) => section.artists),
      ];
      for (final item in items) {
        if (validId(item.id) == null || item.title.trim().isEmpty) continue;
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
