part of '../app.dart';

class LibraryImportResult {
  const LibraryImportResult(
      {this.likes = 0, this.playlists = 0, this.tracks = 0, this.saved = 0});
  final int likes, playlists, tracks, saved;
  bool get isEmpty => likes + playlists + tracks + saved == 0;
  String get summary => isEmpty
      ? 'Everything in this backup is already in your library.'
      : [
          if (likes > 0) '$likes liked',
          if (playlists > 0) '$playlists playlist${playlists == 1 ? '' : 's'}',
          if (tracks > 0) '$tracks playlist song${tracks == 1 ? '' : 's'}',
          if (saved > 0) '$saved saved',
        ].join(', ');
}

extension _LibraryBackup on MusicSession {
  Map<String, Object?> _libraryBackup() {
    final ids = <String>{
      ...likes,
      ...playlistTracks.values.expand((ids) => ids),
    };
    return {
      'likes': likes.toList(),
      'playlists': [
        for (final name in playlists)
          {
            'name': name,
            'id': playlistIds[name],
            'tracks': playlistTracks[name] ?? const <String>[],
            ...library.metaFor(name).toJson(),
          }
      ],
      'savedCollections':
          savedCollections.map((collection) => collection.toJson()).toList(),
      'hiddenTracks': library.state.hiddenTracks,
      'hiddenArtists': library.state.hiddenArtists,
      'songs': [
        for (final song in resolveIds(ids))
          if (song.isStream) song.toJson()
      ],
    };
  }

  /// Merges a backup into the library; nothing is removed or replaced.
  /// Returns a summary, or null when [text] is not a ARIA backup.
  LibraryImportResult? _mergeLibraryBackup(String text) {
    final decoded = LibraryBackupCodec.decode(text);
    if (decoded == null) return null;
    List<Object?> rows(String key) =>
        decoded[key] is List ? decoded[key] as List : const [];
    Iterable<MapEntry<Object?, Object?>> entries(String key) =>
        decoded[key] is Map ? (decoded[key] as Map).entries : const [];

    final songsJson = rows('songs')
        .whereType<Map>()
        .map((row) {
          try {
            return Song.fromJson(Map<String, dynamic>.from(row));
          } catch (_) {
            return null;
          }
        })
        .whereType<Song>()
        .toList();
    catalog.register(songsJson);
    var likesAdded = 0, playlistsAdded = 0, tracksAdded = 0, savedAdded = 0;
    for (final id in rows('likes').whereType<String>()) {
      final song = catalog.lookup(id);
      if (song != null && !likes.contains(id)) {
        library.like(song);
        likesAdded++;
      }
    }
    for (final row in rows('playlists').whereType<Map>()) {
      final name = row['name']?.toString().trim() ?? '';
      if (name.isEmpty) continue;
      final tracks = row['tracks'];
      final ids =
          tracks is List ? tracks.whereType<String>() : const <String>[];
      final existing =
          playlists.any((p) => p.toLowerCase() == name.toLowerCase());
      final target = existing
          ? playlists.firstWhere((p) => p.toLowerCase() == name.toLowerCase())
          : name;
      if (!existing) {
        library.createPlaylist(name);
        playlistsAdded++;
        final description = row['description']?.toString() ?? '';
        if (description.isNotEmpty)
          library.setPlaylistDescription(name, description);
        final cover = row['cover']?.toString();
        if (cover != null) library.setPlaylistCover(name, cover);
      }
      tracksAdded += library.addPlaylistTracks(
          target, ids.map(catalog.lookup).whereType<Song>());
    }
    for (final row in rows('savedCollections').whereType<Map>()) {
      final item = SavedCollection.fromJson(Map<String, dynamic>.from(row));
      if (item.providerId.isEmpty || item.title.isEmpty) continue;
      if (!library.hasSavedCollection(item.kind, item.providerId)) {
        library.saveCollection(item);
        savedAdded++;
      }
    }
    for (final entry in entries('hiddenTracks')) {
      if (!library.state.hiddenTracks.containsKey(entry.key.toString())) {
        library.restoreHiddenTrack(
            entry.key.toString(), entry.value.toString());
      }
    }
    for (final entry in entries('hiddenArtists')) {
      if (!library.state.hiddenArtists.containsKey(entry.key.toString())) {
        library.restoreHiddenArtist(
            entry.key.toString(), entry.value.toString());
      }
    }
    _relatedVersion++;
    return LibraryImportResult(
        likes: likesAdded,
        playlists: playlistsAdded,
        tracks: tracksAdded,
        saved: savedAdded);
  }
}
