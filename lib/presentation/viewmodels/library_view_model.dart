part of '../../app/app.dart';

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
  LibraryState(
      {Set<String>? likes,
      List<String>? playlists,
      Map<String, List<String>>? playlistTracks,
      Map<String, String>? playlistIds,
      List<SavedCollection>? savedCollections,
      Map<String, String>? hiddenTracks,
      Map<String, String>? hiddenArtists})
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
        hiddenArtists = Map.unmodifiable(hiddenArtists ?? const {});
  LibraryState copyWith(
          {Set<String>? likes,
          List<String>? playlists,
          Map<String, List<String>>? playlistTracks,
          Map<String, String>? playlistIds,
          List<SavedCollection>? savedCollections,
          Map<String, String>? hiddenTracks,
          Map<String, String>? hiddenArtists}) =>
      LibraryState(
          likes: likes ?? this.likes,
          playlists: playlists ?? this.playlists,
          playlistTracks: playlistTracks ?? this.playlistTracks,
          playlistIds: playlistIds ?? this.playlistIds,
          savedCollections: savedCollections ?? this.savedCollections,
          hiddenTracks: hiddenTracks ?? this.hiddenTracks,
          hiddenArtists: hiddenArtists ?? this.hiddenArtists);
}

class LibraryViewModel extends Cubit<LibraryState> {
  LibraryViewModel({bool seed = true})
      : super(seed
            ? LibraryState()
            : LibraryState(
                likes: {}, playlists: [], playlistTracks: {}, playlistIds: {}));
  void like(Song song) {
    final likes = {...state.likes};
    likes.contains(song.id) ? likes.remove(song.id) : likes.add(song.id);
    emit(state.copyWith(likes: likes));
  }

  void hideTrack(Song song) => emit(state.copyWith(hiddenTracks: {
        ...state.hiddenTracks,
        song.id: '${song.title} · ${song.artist}'
      }));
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
    emit(state.copyWith(playlists: [
      ...state.playlists,
      name
    ], playlistTracks: {
      ...state.playlistTracks,
      name: []
    }, playlistIds: {
      ...state.playlistIds,
      name: 'playlist-${DateTime.now().microsecondsSinceEpoch}'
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
        playlistIds: ids));
  }

  void addPlaylistTrack(String name, Song song) {
    if (!state.playlists.contains(name)) return;
    final ids = state.playlistTracks[name] ?? [];
    if (ids.contains(song.id)) return;
    emit(state.copyWith(playlistTracks: {
      ...state.playlistTracks,
      name: [...ids, song.id]
    }));
  }

  void removePlaylistTrack(String name, Song song) =>
      emit(state.copyWith(playlistTracks: {
        ...state.playlistTracks,
        name: (state.playlistTracks[name] ?? [])
            .where((id) => id != song.id)
            .toList()
      }));

  bool hasSavedCollection(String kind, String providerId) =>
      state.savedCollections
          .any((item) => item.kind == kind && item.providerId == providerId);

  void saveCollection(SavedCollection collection) {
    if (collection.providerId.isEmpty ||
        hasSavedCollection(collection.kind, collection.providerId)) return;
    emit(state.copyWith(savedCollections: [
      ...state.savedCollections,
      collection,
    ]));
  }

  void removeSavedCollection(String kind, String providerId) => emit(
      state.copyWith(
          savedCollections: state.savedCollections
              .where(
                  (item) => item.kind != kind || item.providerId != providerId)
              .toList()));

  List<Song> tracksForPlaylist(String name) =>
      (state.playlistTracks[name] ?? [])
          .where((id) => songs.any((s) => s.id == id))
          .map((id) => songs.firstWhere((s) => s.id == id))
          .toList();
  static Map<String, String> _labels(Object? value) => value is Map
      ? {for (final e in value.entries) e.key.toString(): e.value.toString()}
      : const {};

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
        hiddenArtists: _labels(data['hiddenArtists'])));
  }
}

typedef LibraryCubit = LibraryViewModel;
