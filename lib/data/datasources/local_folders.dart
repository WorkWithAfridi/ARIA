part of '../../app/app.dart';

/// A local library made of folders the listener chose (desktop,
/// docs/AUDIO_HIFI.md H4b). The folder list and what each file's tags said
/// live in `aria.library.json` in the app data folder, so a rescan reads
/// only new and changed files. Covers are saved once per album next to it.
abstract interface class FolderLibrarySource implements LocalLibrarySource {
  List<String> get folders;

  /// Asks for a folder and adds it. False when cancelled.
  Future<bool> addFolder();
  Future<void> removeFolder(String path);
}

class FolderLocalLibrary implements FolderLibrarySource {
  FolderLocalLibrary({String? directory, Future<String?> Function()? pick})
      : _directory = directory ?? DesktopPaths.appData(),
        _pick = pick ?? _pickWithHost;
  final String _directory;
  final Future<String?> Function() _pick;
  Map<String, Object?>? _index;

  static const _desktop = MethodChannel('aria/desktop');
  static Future<String?> _pickWithHost() =>
      _desktop.invokeMethod<String>('pickFile', {'folder': true});

  String get _indexPath =>
      '$_directory${io.Platform.pathSeparator}aria.library.json';

  Future<Map<String, Object?>> _load() async {
    final cached = _index;
    if (cached != null) return cached;
    try {
      final decoded = jsonDecode(await io.File(_indexPath).readAsString());
      if (decoded is Map<String, Object?> && decoded['version'] == 1) {
        return _index = decoded;
      }
    } catch (_) {
      // Missing or unreadable: start over.
    }
    return _index = {'version': 1, 'folders': <String>[], 'files': {}};
  }

  Future<void> _save(Map<String, Object?> index) async {
    _index = index;
    final file = io.File(_indexPath);
    await file.parent.create(recursive: true);
    final temp = io.File('${file.path}.part');
    await temp.writeAsString(jsonEncode(index), flush: true);
    await temp.rename(file.path);
  }

  List<String> _folders = const [];

  @override
  List<String> get folders => _folders;

  @override
  Future<bool> hasAccess() async {
    final index = await _load();
    _folders = List.unmodifiable(
        (index['folders'] as List? ?? const []).whereType<String>());
    return _folders.isNotEmpty;
  }

  @override
  Future<bool> requestAccess() => addFolder();

  @override
  Future<bool> addFolder() async {
    final path = await _pick();
    if (path == null || path.trim().isEmpty) return _folders.isNotEmpty;
    final index = await _load();
    final folders = [
      ...(index['folders'] as List? ?? const []).whereType<String>()
    ];
    if (!folders.contains(path)) folders.add(path);
    _folders = List.unmodifiable(folders);
    await _save({...index, 'folders': folders});
    return true;
  }

  @override
  Future<void> removeFolder(String path) async {
    final index = await _load();
    final folders = [
      ...(index['folders'] as List? ?? const []).whereType<String>()
    ]..remove(path);
    _folders = List.unmodifiable(folders);
    await _save({...index, 'folders': folders});
  }

  @override
  Future<List<Song>> scan() async {
    final index = await _load();
    final result = await compute(_scanFolders, {
      'folders':
          (index['folders'] as List? ?? const []).whereType<String>().toList(),
      'files': index['files'] is Map ? index['files'] : const {},
      'art': '$_directory${io.Platform.pathSeparator}local_art',
    });
    await _save({...index, 'files': result});
    // Newest files first, like MediaStore's DATE_ADDED order.
    final entries = [
      for (final entry in result.values)
        if (entry is Map && entry['song'] is Map) entry
    ]..sort((a, b) => ((b['m'] as num?) ?? 0).compareTo((a['m'] as num?) ?? 0));
    return [
      for (final entry in entries)
        Song.fromJson(Map<String, dynamic>.from(entry['song'] as Map)),
    ];
  }

  @override
  Future<Map<String, String>> artwork(Map<String, String> albums) async =>
      const {};

  @override
  Future<AudioTags?> tags(Song song) async {
    final uri = song.localUri;
    if (uri == null || !uri.startsWith('file:')) return null;
    return AudioTags.readFile(Uri.parse(uri).toFilePath());
  }
}

/// The local library on iOS: the app's Documents folder, which the Files
/// app shows as On My iPhone ▸ ARIA (docs/AUDIO_HIFI.md H4c). The listener
/// copies music there; the same Dart scanner as desktop folders reads it.
/// No picker: the folder is fixed, and it moves when iOS gives the app a
/// new container, so its path is set again on every check.
class FilesAppLocalLibrary implements LocalLibrarySource {
  FilesAppLocalLibrary({String? home}) : this._(home ?? DesktopPaths.home());

  FilesAppLocalLibrary._(String home)
      : _documents = '$home${io.Platform.pathSeparator}Documents',
        _folders = FolderLocalLibrary(
            directory: [home, 'Library', 'Application Support', 'ARIA']
                .join(io.Platform.pathSeparator),
            pick: () async => '$home${io.Platform.pathSeparator}Documents');

  final String _documents;
  final FolderLocalLibrary _folders;

  /// Where the listener puts music, as the Files app names it.
  static const filesAppLocation = 'Files ▸ On My iPhone ▸ ARIA';

  @override
  Future<bool> hasAccess() async {
    await io.Directory(_documents).create(recursive: true);
    await _folders.hasAccess();
    for (final stale in [..._folders.folders]) {
      if (stale != _documents) await _folders.removeFolder(stale);
    }
    if (_folders.folders.isEmpty) await _folders.addFolder();
    return true;
  }

  @override
  Future<bool> requestAccess() => hasAccess();

  @override
  Future<List<Song>> scan() => _folders.scan();

  @override
  Future<Map<String, String>> artwork(Map<String, String> albums) =>
      _folders.artwork(albums);

  @override
  Future<AudioTags?> tags(Song song) => _folders.tags(song);
}

const _audioExtensions = {
  'flac', 'mp3', 'm4a', 'aac', 'wav', 'aif', 'aiff', 'ogg', 'oga', 'opus', //
};

String _shortHash(String text) =>
    crypto.md5.convert(utf8.encode(text)).toString().substring(0, 16);

/// Walks the folders in a background isolate. Files whose size and time
/// match the index keep their entry; the rest are read again. Returns the
/// new `files` map: path → {m, s, song}.
Future<Map<String, Object?>> _scanFolders(Map<String, Object?> input) async {
  final folders = (input['folders'] as List).cast<String>();
  final previous = Map<String, Object?>.from(input['files'] as Map);
  final artDir = io.Directory(input['art'] as String);
  final out = <String, Object?>{};
  for (final folder in folders) {
    final root = io.Directory(folder);
    if (!await root.exists()) continue;
    final entities = root
        .list(recursive: true, followLinks: false)
        .handleError((Object _) {}, test: (e) => e is io.FileSystemException);
    await for (final entity in entities) {
      if (entity is! io.File) continue;
      final path = entity.path;
      final dot = path.lastIndexOf('.');
      if (dot < 0 ||
          !_audioExtensions.contains(path.substring(dot + 1).toLowerCase())) {
        continue;
      }
      if (out.containsKey(path)) continue;
      io.FileStat stat;
      try {
        stat = await entity.stat();
      } on io.FileSystemException {
        continue;
      }
      final modified = stat.modified.millisecondsSinceEpoch;
      final old = previous[path];
      if (old is Map && old['m'] == modified && old['s'] == stat.size) {
        out[path] = old;
        continue;
      }
      final song = await _readLocalFile(entity, artDir);
      if (song != null) {
        out[path] = {'m': modified, 's': stat.size, 'song': song.toJson()};
      }
    }
  }
  return out;
}

Future<Song?> _readLocalFile(io.File file, io.Directory artDir) async {
  final path = file.path;
  final name = path.split(RegExp(r'[\\/]')).last;
  final tags = await AudioTags.readFile(path, picture: true);
  final title = tags?.title.isNotEmpty == true
      ? tags!.title
      : name.contains('.')
          ? name.substring(0, name.lastIndexOf('.'))
          : name;
  if (title.trim().isEmpty) return null;
  final artist = tags?.artist ?? '';
  final album = tags?.album ?? '';
  final albumOwner =
      tags?.albumArtist.isNotEmpty == true ? tags!.albumArtist : artist;
  // An album is its title and album artist, so two "Greatest Hits" differ.
  final albumId = album.isEmpty
      ? null
      : _shortHash('${albumOwner.toLowerCase()}|${album.toLowerCase()}');
  String? artworkUrl;
  final picture = tags?.picture;
  if (picture != null && picture.isNotEmpty) {
    final art = io.File(
        '${artDir.path}${io.Platform.pathSeparator}${albumId ?? _shortHash(path)}.img');
    try {
      if (!await art.exists()) {
        await artDir.create(recursive: true);
        await art.writeAsBytes(picture, flush: true);
      }
      artworkUrl = art.uri.toString();
    } on io.FileSystemException {
      artworkUrl = null;
    }
  }
  final format = tags?.format ??
      AudioFormatInfo(codec: AudioFormatInfo.codecFor('', name));
  return Song(
    'local:${_shortHash(path)}',
    title,
    artist.isEmpty ? 'Unknown artist' : artist,
    album.isEmpty ? title : album,
    const Color(0xFF24373B),
    Icons.music_note,
    ((tags?.durationMs ?? 0) / 1000).round(),
    localUri: file.uri.toString(),
    localAlbumId: albumId,
    trackNumber: tags?.order,
    artworkUrl: artworkUrl,
    format: format,
  );
}
