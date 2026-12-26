import 'dart:convert';
import 'dart:io' as io;

import 'package:flutter_test/flutter_test.dart';
import 'package:aria/main.dart';

import 'audio_tags_test.dart' show flac, mp3;

/// Desktop local library from chosen folders (docs/AUDIO_HIFI.md H4b).
void main() {
  late io.Directory temp, music, data;
  setUp(() async {
    temp = await io.Directory.systemTemp.createTemp('aria_folders');
    music =
        await io.Directory('${temp.path}/Music/Album').create(recursive: true);
    data = await io.Directory('${temp.path}/data').create();
    await io.File('${music.path}/01 song.flac').writeAsBytes(flac());
    await io.File('${music.path}/02 song.mp3').writeAsBytes(mp3());
    await io.File('${music.path}/cover.jpg').writeAsBytes([1, 2, 3]);
    await io.File('${music.path}/broken.ogg').writeAsString('not audio');
  });
  tearDown(() => temp.delete(recursive: true));

  test('adds a folder, reads its files and keeps an index', () async {
    final root = '${temp.path}${io.Platform.pathSeparator}Music';
    final library =
        FolderLocalLibrary(directory: data.path, pick: () async => root);
    expect(await library.hasAccess(), isFalse);
    expect(await library.addFolder(), isTrue);
    expect(library.folders, [root]);
    final songs = await library.scan();
    expect(songs.map((song) => song.title).toSet(),
        {'Lossless Song', 'Caf\u00e9', 'broken'});
    final hiRes = songs.firstWhere((song) => song.title == 'Lossless Song');
    expect(hiRes.isLocal, isTrue);
    expect(hiRes.localUri, startsWith('file:'));
    expect(hiRes.format!.quality, AudioQuality.hiRes);
    expect(hiRes.trackNumber, 2003);
    expect(hiRes.duration, 200);
    expect(hiRes.localAlbumId, isNotNull);
    final art = io.File(Uri.parse(hiRes.artworkUrl!).toFilePath());
    expect(await art.readAsBytes(), [1, 2, 3]);
    // An unreadable file still lists by name, its codec from the extension.
    final broken = songs.firstWhere((song) => song.title == 'broken');
    expect(broken.format!.codec, 'Vorbis');

    final index = jsonDecode(
            await io.File('${data.path}/aria.library.json').readAsString())
        as Map<String, Object?>;
    expect(index['folders'], [root]);
    expect((index['files'] as Map).length, 3);

    // A fresh instance reads the index: same songs, folders remembered.
    final again =
        FolderLocalLibrary(directory: data.path, pick: () async => null);
    expect(await again.hasAccess(), isTrue);
    final rescanned = await again.scan();
    expect(rescanned.map((song) => song.id).toSet(),
        songs.map((song) => song.id).toSet());

    final tags = await again.tags(hiRes);
    expect(tags!.loudnessDb, closeTo(2.5, 1e-9));

    await again.removeFolder(root);
    expect(await again.hasAccess(), isFalse);
    expect(await again.scan(), isEmpty);
  });

  test('the view model adds and removes folders', () async {
    final root = '${temp.path}${io.Platform.pathSeparator}Music';
    final vm = LocalLibraryViewModel(
        source:
            FolderLocalLibrary(directory: data.path, pick: () async => root));
    expect(vm.usesFolders, isTrue);
    await vm.refresh();
    expect(vm.state.access, LocalLibraryAccess.denied);
    await vm.addFolder();
    expect(vm.state.access, LocalLibraryAccess.granted);
    expect(vm.state.folders, [root]);
    expect(vm.state.tracks, hasLength(3));
    expect(vm.state.losslessCount, 1);
    await vm.removeFolder(root);
    expect(vm.state.access, LocalLibraryAccess.denied);
    expect(vm.state.tracks, isEmpty);
    await vm.close();
  });

  test('iOS reads the Files app Documents folder, after a container move',
      () async {
    final sep = io.Platform.pathSeparator;
    // An index left by an earlier container still names its old folder.
    final old = FilesAppLocalLibrary(home: '${temp.path}${sep}old');
    expect(await old.hasAccess(), isTrue);
    // iOS moves the whole container to a new path.
    final home = '${temp.path}${sep}new';
    await io.Directory('${temp.path}${sep}old').rename(home);
    await io.File('$home${sep}Documents${sep}song.flac').writeAsBytes(flac());

    final library = FilesAppLocalLibrary(home: home);
    expect(await library.hasAccess(), isTrue);
    expect(await library.requestAccess(), isTrue);
    final songs = await library.scan();
    expect(songs.map((song) => song.title), ['Lossless Song']);
    expect(Uri.parse(songs.single.localUri!).toFilePath(),
        '$home${sep}Documents${sep}song.flac');
    final index = jsonDecode(
        await io.File('$home${sep}Library${sep}Application Support${sep}ARIA'
                '${sep}aria.library.json')
            .readAsString()) as Map<String, Object?>;
    expect(index['folders'], ['$home${sep}Documents']);
  });
}
