part of '../app.dart';

class LibraryFeed {
  LibraryFeed(
      {required Iterable<CollectionPreview> shortcuts,
      required Iterable<CollectionPreview> saved,
      required Iterable<CollectionPreview> collections,
      required Iterable<Song> liked})
      : shortcuts = List.unmodifiable(shortcuts),
        saved = List.unmodifiable(saved),
        collections = List.unmodifiable(collections),
        liked = List.unmodifiable(liked);
  final List<CollectionPreview> shortcuts, saved, collections;
  final List<Song> liked;
}

extension LibraryFeedSession on MusicSession {
  LibraryFeed get libraryFeed {
    bool playable(Song song) =>
        (!repository.isOnline || song.isStream) &&
        (!offline || downloaded.contains(song.id));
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
      collections.add(CollectionPreview(
          id: 'local-playlist:${playlistIds[title] ?? title}',
          kind: 'Playlist',
          title: title,
          hint: '${tracks.length} tracks',
          familiar: true,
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
          name != 'youtube music' &&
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
    return LibraryFeed(shortcuts: [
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
