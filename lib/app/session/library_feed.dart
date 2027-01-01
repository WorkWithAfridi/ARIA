part of '../app.dart';

class LibraryFeed {
  LibraryFeed(
      {required Iterable<CollectionPreview> shortcuts,
      required Iterable<CollectionPreview> saved,
      required Iterable<CollectionPreview> collections,
      required Iterable<Song> liked,
      Iterable<CollectionPreview> smart = const []})
      : shortcuts = List.unmodifiable(shortcuts),
        smart = List.unmodifiable(smart),
        saved = List.unmodifiable(saved),
        collections = List.unmodifiable(collections),
        liked = List.unmodifiable(liked);
  final List<CollectionPreview> shortcuts, saved, collections;

  /// Read-only mixes computed from listening: recently added, on repeat,
  /// most played and forgotten favorites.
  final List<CollectionPreview> smart;
  final List<Song> liked;
}

extension LibraryFeedSession on MusicSession {
  static const smartMinimumSongs = 3;
  static const smartLimit = 30;

  /// Orders data for Library sorting: when each collection was added, plus
  /// play counts and recency from the listening log.
  LibrarySignals get librarySignals => LibrarySignals(
      playCounts: playCounts,
      recentlyPlayed: recentlyPlayed,
      addedAt: {
        for (final item in savedCollections)
          item.id: library.state.addedAt['saved:${item.id}'] ?? 0,
        for (final name in playlists)
          'local-playlist:${playlistIds[name] ?? name}':
              library.state.playlistMeta[playlistIds[name] ?? name]?.createdAt ??
                  0,
      });

  List<CollectionPreview> _smartCollections(bool Function(Song) playable) {
    final out = <CollectionPreview>[];
    void add(String id, String title, String hint, List<Song> tracks,
        {int minimum = smartMinimumSongs}) {
      if (tracks.length < minimum) return;
      out.add(CollectionPreview(
          id: 'smart:$id',
          kind: 'Mix',
          title: title,
          hint: hint,
          familiar: true,
          tracks: tracks.take(smartLimit)));
    }

    final hidden = library.state.hiddenTracks.keys.toSet();
    bool ok(Song song) => playable(song) && !hidden.contains(song.id);
    final newestLikes =
        resolveIds(likes.toList().reversed).where(ok).take(smartLimit).toList();
    add('recently-added', 'Recently added', 'Your newest likes', newestLikes,
        minimum: 1);

    final now = _clock().millisecondsSinceEpoch;
    final cutoff = now - 30 * Duration.millisecondsPerDay;
    final recentPlays = <String, int>{};
    for (final event in playback.state.events) {
      if (event.qualified && event.startedAt >= cutoff) {
        recentPlays.update(event.songId, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    List<Song> byCount(Map<String, int> counts, int minPlays) {
      final ids = counts.entries.where((e) => e.value >= minPlays).toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      return resolveIds(ids.map((e) => e.key)).where(ok).toList();
    }

    add('on-repeat', 'On repeat', 'What you played most this month',
        byCount(recentPlays, 2));
    add('most-played', 'Most played', 'Your all-time favorites',
        byCount(playCounts, 2));
    if (hasListeningTaste) {
      final profile = _listeningProfile(_clock());
      final candidates = {
        ...likes,
        ...playCounts.entries.where((e) => e.value >= 2).map((e) => e.key)
      };
      final forgotten = resolveIds(candidates)
          .where((song) =>
              ok(song) &&
              song.id != tasteSeed?.id &&
              (profile.lastPlayedAgeDays(song.id) ?? double.infinity) >= 30)
          .toList()
        ..sort((a, b) =>
            profile.lifetimeScore(b.id).compareTo(profile.lifetimeScore(a.id)));
      add('forgotten', 'Forgotten favorites', 'Loved a while ago', forgotten);
    }
    return out;
  }

  /// Every album and artist in the tags of the files on this device
  /// (docs/AUDIO_HIFI.md H4b), after the ones listening already added.
  void _addLocalCollections(List<CollectionPreview> collections,
      Set<String> albumIds, Set<String> artistNames, bool Function(Song) playable) {
    final files = localLibrary.state.tracks.where(playable);
    final albums = <String, List<Song>>{}, artists = <String, List<Song>>{};
    for (final song in files) {
      if (song.album.trim().isNotEmpty) {
        (albums[song.albumId] ??= []).add(song);
      }
      final name = song.artist.trim().toLowerCase();
      if (name.isNotEmpty && !isPlaceholderArtist(name)) {
        (artists[name] ??= []).add(song);
      }
    }
    int byTrack(Song a, Song b) {
      final byNumber =
          (a.trackNumber ?? 1 << 30).compareTo(b.trackNumber ?? 1 << 30);
      return byNumber != 0 ? byNumber : a.title.compareTo(b.title);
    }

    for (final MapEntry(key: id, value: tracks) in albums.entries) {
      if (!albumIds.add(id)) continue;
      tracks.sort(byTrack);
      final names = tracks.map((song) => song.artist).toSet();
      collections.add(CollectionPreview(
          id: 'album:$id',
          kind: 'Album',
          title: tracks.first.album,
          hint: names.length == 1 ? names.first : 'Various artists',
          familiar: true,
          tracks: tracks,
          artworkUrl:
              tracks.map((song) => song.artworkUrl).nonNulls.firstOrNull));
    }
    for (final MapEntry(key: name, value: tracks) in artists.entries) {
      if (!artistNames.add(name)) continue;
      collections.add(CollectionPreview(
          id: 'artist:$name',
          kind: 'Artist',
          title: tracks.first.artist,
          hint: '${tracks.length} tracks in your music',
          familiar: true,
          tracks: tracks));
    }
  }

  LibraryFeed get libraryFeed {
    bool playable(Song song) => isPlayable(song);
    String artist(Song song) => song.artist.trim().toLowerCase();
    String? valid(String? value) =>
        value?.trim().isNotEmpty == true ? value : null;
    final available = knownTracks.where(playable).toList();
    final frequent = playCounts.entries
        .where((entry) => entry.value > 0)
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final ids = <String>{
      ...recentlyPlayed,
      ...frequent.map((entry) => entry.key),
      ...likes,
      if (tasteSeed != null) tasteSeed!.id,
      ...playlistTracks.values.expand((ids) => ids),
      ...downloaded,
    };
    final evidence = resolveIds(ids).where(playable).toList();
    final favorites = favoriteTracks.where(playable).toList();
    final recent = recentTracks.where(playable).toList();
    final collections = <CollectionPreview>[];
    for (final title in playlists) {
      final tracks = tracksForPlaylist(title).where(playable).toList();
      if (offline && tracks.isEmpty) continue;
      final coverId = library.metaFor(title).coverSongId;
      collections.add(CollectionPreview(
          id: 'local-playlist:${playlistIds[title] ?? title}',
          kind: 'Playlist',
          title: title,
          hint: '${tracks.length} tracks',
          familiar: true,
          coverTrack:
              coverId == null ? null : tracks.where((t) => t.id == coverId).firstOrNull,
          tracks: tracks));
    }
    final albumIds = <String>{},
        artistNames = <String>{},
        providerPlaylists = <String>{};
    final metadata = catalog.state.discoveryItems;
    for (final song in evidence) {
      if (song.album.trim().isNotEmpty &&
          (!song.isStream || valid(song.providerAlbumId) != null) &&
          albumIds.add(song.albumId)) {
        final tracks =
            available.where((track) => track.albumId == song.albumId).toList();
        final artwork = metadata
            .where((item) =>
                item.kind == 'album' && item.id == song.providerAlbumId)
            .firstOrNull
            ?.artworkUrl;
        collections.add(CollectionPreview(
            id: 'album:${song.albumId}',
            kind: 'Album',
            title: song.album,
            hint: song.artist,
            familiar: true,
            tracks: tracks,
            providerId: offline ? null : valid(song.providerAlbumId),
            artworkUrl: artwork ?? song.artworkUrl));
      }
      final name = artist(song);
      final artistKey = valid(song.providerArtistId) ?? name;
      if (name.isNotEmpty &&
          !isPlaceholderArtist(name) &&
          artistNames.add(artistKey)) {
        final tracks = available
            .where((track) => valid(song.providerArtistId) != null
                ? track.providerArtistId == song.providerArtistId ||
                    track.providerArtistId == null && artist(track) == name
                : artist(track) == name)
            .toList();
        final profile = metadata
            .where((item) =>
                item.kind == 'artist' &&
                (item.id == song.providerArtistId ||
                    item.title.trim().toLowerCase() == name))
            .firstOrNull;
        collections.add(CollectionPreview(
            id: 'artist:$artistKey',
            kind: 'Artist',
            title: profile?.title ?? song.artist,
            hint: '${tracks.length} tracks in your music',
            familiar: true,
            tracks: tracks,
            artworkUrl: profile?.artworkUrl,
            providerId: offline
                ? null
                : valid(song.providerArtistId) ?? valid(profile?.id)));
      }
      final playlistId = valid(song.providerPlaylistId);
      if (playlistId != null &&
          valid(song.providerPlaylistName) != null &&
          providerPlaylists.add(playlistId)) {
        final tracks = available
            .where((track) => track.providerPlaylistId == playlistId)
            .toList();
        final artwork = metadata
            .where((item) => item.kind == 'playlist' && item.id == playlistId)
            .firstOrNull
            ?.artworkUrl;
        collections.add(CollectionPreview(
            id: 'playlist:$playlistId',
            kind: 'Playlist',
            title: song.providerPlaylistName!,
            hint: '${tracks.length} tracks in your music',
            familiar: true,
            tracks: tracks,
            providerId: offline ? null : playlistId,
            artworkUrl: artwork));
      }
    }
    _addLocalCollections(collections, albumIds, artistNames, playable);
    final smart = _smartCollections(playable);
    return LibraryFeed(smart: smart, shortcuts: [
      CollectionPreview(
          id: 'liked',
          kind: 'Favorites',
          title: 'Liked Songs',
          hint: '${favorites.length} favorites',
          familiar: true,
          tracks: favorites),
      CollectionPreview(
          id: 'recent',
          kind: 'Recently played',
          title: 'Recently played',
          hint: '${recent.length} recent tracks',
          familiar: true,
          tracks: recent),
      if (Features.current.showsDownloads)
        CollectionPreview(
          id: 'downloads',
          kind: 'Downloads',
          title: 'Downloads',
          hint: '${downloaded.length} files on device',
          familiar: true),
    ], saved: [
      for (final collection in savedCollections)
        CollectionPreview(
            id: collection.id,
            kind: collection.kind,
            title: collection.title,
            hint: collection.subtitle,
            familiar: true,
            providerId: collection.providerId,
            artworkUrl: collection.artworkUrl)
    ], collections: collections, liked: favorites);
  }
}
