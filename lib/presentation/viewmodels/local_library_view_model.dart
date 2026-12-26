import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';

import '../../core/platform/features.dart';
import '../../domain/domain.dart';

enum LocalLibraryAccess { unknown, granted, denied }

@immutable
class LocalLibraryState {
  LocalLibraryState(
      {this.access = LocalLibraryAccess.unknown,
      this.scanning = false,
      Iterable<Song> tracks = const [],
      Iterable<String> folders = const [],
      this.error = ''})
      : tracks = List.unmodifiable(tracks),
        folders = List.unmodifiable(folders);
  final LocalLibraryAccess access;
  final bool scanning;
  final List<Song> tracks;

  /// The chosen music folders (desktop); empty on Android.
  final List<String> folders;
  final String error;

  int get losslessCount =>
      tracks.where((song) => song.format?.lossless == true).length;

  LocalLibraryState copyWith(
          {LocalLibraryAccess? access,
          bool? scanning,
          Iterable<Song>? tracks,
          Iterable<String>? folders,
          String? error}) =>
      LocalLibraryState(
          access: access ?? this.access,
          scanning: scanning ?? this.scanning,
          tracks: tracks ?? this.tracks,
          folders: folders ?? this.folders,
          error: error ?? this.error);
}

/// Library ▸ On this device: the files MediaStore lists (docs/AUDIO_HIFI.md
/// H4a). Asks for access only through [requestAccess], which the page calls
/// on a tap; [refresh] never prompts.
class LocalLibraryViewModel extends Cubit<LocalLibraryState> {
  LocalLibraryViewModel(
      {required LocalLibrarySource source,
      void Function(List<Song>)? onTracks})
      : _source = source,
        _onTracks = onTracks,
        super(LocalLibraryState());
  final LocalLibrarySource _source;
  final void Function(List<Song>)? _onTracks;
  Future<void>? _running;

  static bool get available => Features.current.has(Feature.localLibrary);

  /// Checks access and, when given, rescans. Concurrent calls share a scan.
  Future<void> refresh() {
    if (!available || isClosed) return Future.value();
    return _running ??= _refresh().whenComplete(() => _running = null);
  }

  Future<void> _refresh() async {
    bool granted;
    try {
      granted = await _source.hasAccess();
    } catch (_) {
      granted = false;
    }
    if (isClosed) return;
    final source = _source;
    final folders = source is FolderLibrarySource ? source.folders : null;
    if (!granted) {
      emit(state.copyWith(
          access: LocalLibraryAccess.denied,
          scanning: false,
          tracks: folders == null ? null : const [],
          folders: folders));
      return;
    }
    emit(state.copyWith(
        access: LocalLibraryAccess.granted,
        scanning: true,
        folders: folders,
        error: ''));
    try {
      final tracks = await _source.scan();
      if (isClosed) return;
      _onTracks?.call(tracks);
      emit(state.copyWith(tracks: tracks, scanning: false));
    } catch (error) {
      if (isClosed) return;
      emit(state.copyWith(
          scanning: false, error: 'Could not read the music on this device.'));
      return;
    }
    await _loadArtwork();
  }

  /// Covers arrive after the list: one per album, cached by the platform.
  Future<void> _loadArtwork() async {
    final albums = <String, String>{
      for (final song in state.tracks.reversed)
        if (song.localAlbumId != null && song.artworkUrl == null)
          song.localAlbumId!: song.localUri!,
    };
    if (albums.isEmpty) return;
    Map<String, String> covers;
    try {
      covers = await _source.artwork(albums);
    } catch (_) {
      return;
    }
    if (isClosed || covers.isEmpty) return;
    final tracks = [
      for (final song in state.tracks)
        switch (covers[song.localAlbumId]) {
          final String url when song.artworkUrl == null =>
            song.withArtwork(url),
          _ => song,
        }
    ];
    _onTracks?.call(tracks);
    emit(state.copyWith(tracks: tracks));
  }

  final _tags = <String, AudioTags?>{};

  /// [song]'s tags, read once and remembered for the session. Null when the
  /// file cannot be read in time.
  Future<AudioTags?> tagsFor(Song song) async {
    if (!song.isLocal) return null;
    if (_tags.containsKey(song.id)) return _tags[song.id];
    AudioTags? tags;
    try {
      tags = await _source
          .tags(song)
          .timeout(const Duration(milliseconds: 1500));
    } catch (_) {
      tags = null;
    }
    if (_tags.length > 300) _tags.remove(_tags.keys.first);
    return _tags[song.id] = tags;
  }

  /// True when the library comes from chosen folders (desktop).
  bool get usesFolders => _source is FolderLibrarySource;

  /// Asks for another music folder, then rescans.
  Future<void> addFolder() async {
    final source = _source;
    if (source is! FolderLibrarySource || isClosed) return;
    try {
      if (!await source.addFolder()) return;
    } catch (_) {
      return;
    }
    await refresh();
  }

  /// Forgets a music folder and its songs, then rescans.
  Future<void> removeFolder(String path) async {
    final source = _source;
    if (source is! FolderLibrarySource || isClosed) return;
    try {
      await source.removeFolder(path);
    } catch (_) {
      return;
    }
    await refresh();
  }

  /// Shows the system prompt, then scans when access was given.
  Future<void> requestAccess() async {
    if (!available || isClosed) return;
    bool granted;
    try {
      granted = await _source.requestAccess();
    } catch (_) {
      granted = false;
    }
    if (isClosed) return;
    if (!granted) {
      emit(state.copyWith(access: LocalLibraryAccess.denied));
      return;
    }
    await refresh();
  }
}
