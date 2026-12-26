import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';

import '../../domain/domain.dart';

/// Where an imported playlist came from (docs/TASTE_ENGINE.md, section 5).
@immutable
class PlaylistSource {
  const PlaylistSource(
      {required this.kind,
      required this.id,
      required this.url,
      this.importedAt = 0,
      this.total = 0});

  /// A [PlaylistImportKind] name, such as `youtubePlaylist`.
  final String kind;
  final String id, url;
  final int importedAt;

  /// Songs the source listed when it was imported.
  final int total;

  Map<String, Object?> toJson() => {
        'kind': kind,
        'id': id,
        'url': url,
        'importedAt': importedAt,
        'total': total,
      };

  static PlaylistSource? tryParse(Object? value) {
    if (value is! Map) return null;
    final kind = value['kind']?.toString() ?? '';
    final id = value['id']?.toString() ?? '';
    if (kind.isEmpty || id.isEmpty) return null;
    return PlaylistSource(
        kind: kind,
        id: id,
        url: value['url']?.toString() ?? '',
        importedAt: (value['importedAt'] as num?)?.toInt() ?? 0,
        total: (value['total'] as num?)?.toInt() ?? 0);
  }
}

/// Optional details for a local playlist, keyed by its stable playlist id.
@immutable
class PlaylistMeta {
  const PlaylistMeta(
      {this.description = '',
      this.coverSongId,
      this.createdAt = 0,
      this.updatedAt = 0,
      this.source});
  final String description;

  /// Set when the playlist was imported from a link.
  final PlaylistSource? source;

  /// A song whose artwork is the playlist cover; null uses the track mosaic.
  final String? coverSongId;
  final int createdAt, updatedAt;
  PlaylistMeta copyWith(
          {String? description,
          String? coverSongId,
          bool clearCover = false,
          int? createdAt,
          int? updatedAt,
          PlaylistSource? source}) =>
      PlaylistMeta(
          description: description ?? this.description,
          coverSongId: clearCover ? null : coverSongId ?? this.coverSongId,
          createdAt: createdAt ?? this.createdAt,
          updatedAt: updatedAt ?? this.updatedAt,
          source: source ?? this.source);
  Map<String, Object?> toJson() => {
        'description': description,
        if (coverSongId != null) 'cover': coverSongId,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        if (source != null) 'source': source!.toJson(),
      };
  static PlaylistMeta? tryParse(Object? value) {
    if (value is! Map) return null;
    return PlaylistMeta(
        description: value['description']?.toString() ?? '',
        coverSongId: value['cover']?.toString(),
        createdAt: (value['createdAt'] as num?)?.toInt() ?? 0,
        updatedAt: (value['updatedAt'] as num?)?.toInt() ?? 0,
        source: PlaylistSource.tryParse(value['source']));
  }
}

@immutable
class LibraryState {
  final Set<String> likes;
  final List<String> playlists;
  final Map<String, List<String>> playlistTracks;
  final Map<String, String> playlistIds;
  final List<SavedCollection> savedCollections;

  /// Tracks and artists the listener asked Home to stop recommending, with a
  /// display label so Settings can list and restore them.
  final Map<String, String> hiddenTracks, hiddenArtists;

  /// Epoch milliseconds when a like (`like:<songId>`) or a saved collection
  /// (`saved:<kind>:<providerId>`) was added. Older data simply has no entry.
  final Map<String, int> addedAt;
  final Map<String, PlaylistMeta> playlistMeta;
  LibraryState(
      {Set<String>? likes,
      List<String>? playlists,
      Map<String, List<String>>? playlistTracks,
      Map<String, String>? playlistIds,
      List<SavedCollection>? savedCollections,
      Map<String, String>? hiddenTracks,
      Map<String, String>? hiddenArtists,
      Map<String, int>? addedAt,
      Map<String, PlaylistMeta>? playlistMeta})
      : likes = Set.unmodifiable(likes ??
            const {
              'glass',
              'after',
              'lunar',
              'soft',
              'high',
              'paper',
              'blue',
              'ember',
              'quiet',
              'salt'
            }),
        playlists = List.unmodifiable(playlists ??
            const ['Evening rotation', 'Focus session', 'On the move']),
        playlistTracks = Map.unmodifiable((playlistTracks ??
                const {
                  'Evening rotation': ['glass', 'after', 'lunar', 'soft'],
                  'Focus session': ['high'],
                  'On the move': ['paper']
                })
            .map((k, v) => MapEntry(k, List<String>.unmodifiable(v)))),
        playlistIds = Map.unmodifiable(playlistIds ??
            const {
              'Evening rotation': 'evening',
              'Focus session': 'focus',
              'On the move': 'move'
            }),
        savedCollections = List.unmodifiable(savedCollections ?? const []),
        hiddenTracks = Map.unmodifiable(hiddenTracks ?? const {}),
        hiddenArtists = Map.unmodifiable(hiddenArtists ?? const {}),
        addedAt = Map.unmodifiable(addedAt ?? const {}),
        playlistMeta = Map.unmodifiable(playlistMeta ?? const {});
  LibraryState copyWith(
          {Set<String>? likes,
          List<String>? playlists,
          Map<String, List<String>>? playlistTracks,
          Map<String, String>? playlistIds,
          List<SavedCollection>? savedCollections,
          Map<String, String>? hiddenTracks,
          Map<String, String>? hiddenArtists,
          Map<String, int>? addedAt,
          Map<String, PlaylistMeta>? playlistMeta}) =>
      LibraryState(
          likes: likes ?? this.likes,
          playlists: playlists ?? this.playlists,
          playlistTracks: playlistTracks ?? this.playlistTracks,
          playlistIds: playlistIds ?? this.playlistIds,
          savedCollections: savedCollections ?? this.savedCollections,
          hiddenTracks: hiddenTracks ?? this.hiddenTracks,
          hiddenArtists: hiddenArtists ?? this.hiddenArtists,
          addedAt: addedAt ?? this.addedAt,
          playlistMeta: playlistMeta ?? this.playlistMeta);
}

class LibraryViewModel extends Cubit<LibraryState> {
  LibraryViewModel({bool seed = true, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now,
        super(seed
            ? LibraryState()
            : LibraryState(
                likes: {}, playlists: [], playlistTracks: {}, playlistIds: {}));
  final DateTime Function() _clock;
  int get _now => _clock().millisecondsSinceEpoch;

  void like(Song song) {
    final likes = {...state.likes};
    final added = {...state.addedAt};
    if (likes.remove(song.id)) {
      added.remove('like:${song.id}');
    } else {
      likes.add(song.id);
      added['like:${song.id}'] = _now;
    }
    emit(state.copyWith(likes: likes, addedAt: added));
  }

  /// Removes several songs from Liked Songs at once.
  void unlikeMany(Iterable<String> ids) {
    final remove = ids.toSet();
    emit(state.copyWith(
        likes: state.likes.where((id) => !remove.contains(id)).toSet(),
        addedAt: {...state.addedAt}
          ..removeWhere((key, _) =>
              key.startsWith('like:') && remove.contains(key.substring(5)))));
  }

  String _playlistKey(String name) => state.playlistIds[name] ?? name;
  PlaylistMeta metaFor(String name) =>
      state.playlistMeta[_playlistKey(name)] ?? const PlaylistMeta();

  void _touch(String name, {PlaylistMeta Function(PlaylistMeta)? edit}) {
    final key = _playlistKey(name);
    final current = state.playlistMeta[key] ?? const PlaylistMeta();
    final next = (edit?.call(current) ?? current).copyWith(
        createdAt: current.createdAt == 0 ? _now : current.createdAt,
        updatedAt: _now);
    emit(state.copyWith(playlistMeta: {...state.playlistMeta, key: next}));
  }

  void hideTrack(Song song) => emit(state.copyWith(hiddenTracks: {
        ...state.hiddenTracks,
        song.id: '${song.title} · ${song.artist}'
      }));
  void restoreHiddenTrack(String id, String label) => emit(
      state.copyWith(hiddenTracks: {...state.hiddenTracks, id: label}));
  void restoreHiddenArtist(String key, String label) => emit(
      state.copyWith(hiddenArtists: {...state.hiddenArtists, key: label}));
  void unhideTrack(String id) =>
      emit(state.copyWith(hiddenTracks: {...state.hiddenTracks}..remove(id)));

  /// Returns false when the song has no artist identity to hide.
  bool hideArtist(Song song) {
    final key = homeArtistKey(song);
    if (key.isEmpty) return false;
    emit(state.copyWith(hiddenArtists: {
      ...state.hiddenArtists,
      key: song.artist.trim().isEmpty ? key : song.artist.trim()
    }));
    return true;
  }

  void unhideArtist(String key) => emit(
      state.copyWith(hiddenArtists: {...state.hiddenArtists}..remove(key)));

  String? _validate(String name, {String? current}) {
    if (name.isEmpty) return 'Enter a playlist name';
    if (name != current &&
        state.playlists.any((p) => p.toLowerCase() == name.toLowerCase()))
      return 'A playlist with this name already exists';
    return null;
  }

  String? createPlaylist(String input) {
    final name = input.trim();
    final error = _validate(name);
    if (error != null) return error;
    final id = 'playlist-${_clock().microsecondsSinceEpoch}';
    emit(state.copyWith(playlists: [
      ...state.playlists,
      name
    ], playlistTracks: {
      ...state.playlistTracks,
      name: []
    }, playlistIds: {
      ...state.playlistIds,
      name: id
    }, playlistMeta: {
      ...state.playlistMeta,
      id: PlaylistMeta(createdAt: _now, updatedAt: _now)
    }));
    return null;
  }

  String? renamePlaylist(String old, String input) {
    final name = input.trim(), error = _validate(name, current: old);
    if (error != null) return error;
    if (!state.playlists.contains(old)) return 'Playlist no longer exists';
    if (name == old) return null;
    final tracks = {...state.playlistTracks};
    final ids = {...state.playlistIds};
    tracks[name] = tracks.remove(old) ?? [];
    ids[name] = ids.remove(old) ?? old;
    emit(state.copyWith(
        playlists: state.playlists.map((p) => p == old ? name : p).toList(),
        playlistTracks: tracks,
        playlistIds: ids));
    return null;
  }

  void deletePlaylist(String name) {
    final tracks = {...state.playlistTracks}..remove(name);
    final ids = {...state.playlistIds}..remove(name);
    emit(state.copyWith(
        playlists: state.playlists.where((p) => p != name).toList(),
        playlistTracks: tracks,
        playlistIds: ids,
        playlistMeta: {...state.playlistMeta}
          ..remove(state.playlistIds[name])));
  }

  void addPlaylistTrack(String name, Song song) {
    if (!state.playlists.contains(name)) return;
    final ids = state.playlistTracks[name] ?? [];
    if (ids.contains(song.id)) return;
    emit(state.copyWith(playlistTracks: {
      ...state.playlistTracks,
      name: [...ids, song.id]
    }));
    _touch(name);
  }

  /// Adds several songs in order, skipping ones already in the playlist.
  /// Returns how many were added.
  int addPlaylistTracks(String name, Iterable<Song> songs) {
    if (!state.playlists.contains(name)) return 0;
    final ids = [...(state.playlistTracks[name] ?? const <String>[])];
    var added = 0;
    for (final song in songs) {
      if (!ids.contains(song.id)) {
        ids.add(song.id);
        added++;
      }
    }
    if (added == 0) return 0;
    emit(state.copyWith(playlistTracks: {...state.playlistTracks, name: ids}));
    _touch(name);
    return added;
  }

  void removePlaylistTrack(String name, Song song) {
    emit(state.copyWith(playlistTracks: {
      ...state.playlistTracks,
      name: (state.playlistTracks[name] ?? [])
          .where((id) => id != song.id)
          .toList()
    }));
    _touch(name);
  }

  void removePlaylistTracks(String name, Iterable<String> songIds) {
    final remove = songIds.toSet();
    emit(state.copyWith(playlistTracks: {
      ...state.playlistTracks,
      name: (state.playlistTracks[name] ?? [])
          .where((id) => !remove.contains(id))
          .toList()
    }));
    _touch(name);
  }

  /// Puts [song] back at [index] (clamped); used to undo a removal.
  void insertPlaylistTrack(String name, Song song, int index) {
    if (!state.playlists.contains(name)) return;
    final ids = [...(state.playlistTracks[name] ?? const <String>[])];
    if (ids.contains(song.id)) return;
    ids.insert(index.clamp(0, ids.length), song.id);
    emit(state.copyWith(playlistTracks: {...state.playlistTracks, name: ids}));
    _touch(name);
  }

  /// Moves a playlist entry; indexes follow `ReorderableListView` (the
  /// destination is counted before the item is removed).
  void reorderPlaylistTrack(String name, int from, int to) {
    final ids = [...(state.playlistTracks[name] ?? const <String>[])];
    if (from < 0 || from >= ids.length) return;
    var target = to > from ? to - 1 : to;
    target = target.clamp(0, ids.length - 1);
    if (target == from) return;
    ids.insert(target, ids.removeAt(from));
    emit(state.copyWith(playlistTracks: {...state.playlistTracks, name: ids}));
    _touch(name);
  }

  /// Records where an imported playlist came from.
  void setPlaylistSource(String name, PlaylistSource source) {
    if (!state.playlists.contains(name)) return;
    _touch(name, edit: (meta) => meta.copyWith(source: source));
  }

  /// A free playlist name based on [base]: "Mix", then "Mix (2)" and so on.
  String availablePlaylistName(String base) {
    var name = base.trim().isEmpty ? 'Imported playlist' : base.trim();
    if (name.length > 60) name = name.substring(0, 60).trim();
    bool taken(String value) =>
        state.playlists.any((p) => p.toLowerCase() == value.toLowerCase());
    if (!taken(name)) return name;
    for (var i = 2;; i++) {
      final suffix = ' ($i)';
      final stem = name.length + suffix.length > 60
          ? name.substring(0, 60 - suffix.length).trim()
          : name;
      if (!taken('$stem$suffix')) return '$stem$suffix';
    }
  }

  void setPlaylistDescription(String name, String text) {
    if (!state.playlists.contains(name)) return;
    _touch(name,
        edit: (meta) => meta.copyWith(description: text.trim()));
  }

  /// A null [songId] returns to the track mosaic.
  void setPlaylistCover(String name, String? songId) {
    if (!state.playlists.contains(name)) return;
    _touch(name,
        edit: (meta) => songId == null
            ? meta.copyWith(clearCover: true)
            : meta.copyWith(coverSongId: songId));
  }

  bool hasSavedCollection(String kind, String providerId) =>
      state.savedCollections
          .any((item) => item.kind == kind && item.providerId == providerId);

  void saveCollection(SavedCollection collection) {
    if (collection.providerId.isEmpty ||
        hasSavedCollection(collection.kind, collection.providerId)) return;
    emit(state.copyWith(savedCollections: [
      ...state.savedCollections,
      collection,
    ], addedAt: {
      ...state.addedAt,
      'saved:${collection.kind}:${collection.providerId}': _now
    }));
  }

  void removeSavedCollection(String kind, String providerId) => emit(
      state.copyWith(
          savedCollections: state.savedCollections
              .where(
                  (item) => item.kind != kind || item.providerId != providerId)
              .toList(),
          addedAt: {...state.addedAt}..remove('saved:$kind:$providerId')));

  List<Song> tracksForPlaylist(String name) =>
      (state.playlistTracks[name] ?? [])
          .where((id) => songs.any((s) => s.id == id))
          .map((id) => songs.firstWhere((s) => s.id == id))
          .toList();
  static Map<String, String> _labels(Object? value) => value is Map
      ? {for (final e in value.entries) e.key.toString(): e.value.toString()}
      : const {};

  static Map<String, int> _times(Object? value) => value is Map
      ? {
          for (final e in value.entries)
            if (e.value is num) e.key.toString(): (e.value as num).toInt()
        }
      : const {};
  static Map<String, PlaylistMeta> _metas(Object? value) => value is Map
      ? {
          for (final e in value.entries)
            if (PlaylistMeta.tryParse(e.value) case final meta?)
              e.key.toString(): meta
        }
      : const {};

  Map<String, Object> get persistedExtras => {
        'libraryAddedAt': state.addedAt,
        'playlistMeta': {
          for (final e in state.playlistMeta.entries) e.key: e.value.toJson()
        },
      };

  void restore(Map<String, dynamic> data) {
    final names = data['playlists'] == null
        ? state.playlists
        : List<String>.from(data['playlists']);
    final storedIds = Map<String, String>.from(data['playlistIds'] ?? {});
    emit(state.copyWith(
        likes: data['likes'] == null ? null : Set<String>.from(data['likes']),
        playlists: names,
        playlistTracks: data['tracks'] == null
            ? null
            : (data['tracks'] as Map)
                .map((k, v) => MapEntry(k.toString(), List<String>.from(v))),
        playlistIds: {
          for (final name in names)
            name: storedIds[name] ?? state.playlistIds[name] ?? 'legacy-$name'
        },
        savedCollections: (data['savedCollections'] as List? ?? const [])
            .whereType<Map>()
            .map((item) =>
                SavedCollection.fromJson(Map<String, dynamic>.from(item)))
            .where(
                (item) => item.providerId.isNotEmpty && item.title.isNotEmpty)
            .toList(),
        hiddenTracks: _labels(data['hiddenTracks']),
        hiddenArtists: _labels(data['hiddenArtists']),
        addedAt: _times(data['libraryAddedAt']),
        playlistMeta: _metas(data['playlistMeta'])));
  }
}

typedef LibraryCubit = LibraryViewModel;
