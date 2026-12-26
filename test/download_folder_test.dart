import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aria/main.dart';

/// Records what the view model sends; answers like the desktop host.
class _Gateway implements DownloadsGateway {
  String? picked = '/Volumes/Music/ARIA';
  final folders = <String?>[];

  @override
  Stream<TrackDownloadProgress> get progress => const Stream.empty();

  @override
  Future<String?> download(Song song, AudioSourceCandidate source,
      {required bool wifiOnly,
      required DownloadFormat format,
      required String mp3Bitrate,
      String? folder}) async {
    folders.add(folder);
    return 'file:///saved/${song.id}.m4a';
  }

  @override
  Future<String?> defaultFolder() async => '/Users/me/Music/ARIA';

  @override
  Future<String?> chooseFolder() async => picked;

  @override
  Future<void> cancel(String id) async {}
  @override
  Future<bool> exists(String uri) async => true;
  @override
  Future<String?> locate(String uri) async => uri;
  @override
  Future<Map<String, String>> recovered() async => const {};
  @override
  Future<bool> delete(String uri) async => true;
  @override
  Future<int?> size(String uri) async => null;
  @override
  Future<void> share(String uri) async {}
}

class _Resolver implements PlaybackResolver {
  @override
  Future<List<AudioSourceCandidate>> resolve(Song song) async => [
        AudioSourceCandidate(
            uri: Uri.parse('https://example.com/${song.id}'),
            container: 'mp4',
            codec: 'mp4a',
            bitrate: 128000)
      ];
}

void main() {
  const song = Song('a', 'A', 'B', 'C', 200);

  tearDown(() => Features.debugUse(null));

  test('a chosen folder is used for new downloads and kept across restarts',
      () async {
    Features.debugUse(Features.resolve(TargetPlatform.macOS, preview: true));
    final gateway = _Gateway();
    final vm = DownloadsViewModel(gateway);
    addTearDown(vm.close);
    await pumpEventQueue();
    expect(vm.state.folder, isNull);
    expect(vm.state.saveFolder, '/Users/me/Music/ARIA');

    gateway.picked = null; // Cancelled: nothing changes.
    await vm.chooseFolder();
    expect(vm.state.folder, isNull);

    gateway.picked = '/Volumes/Music/ARIA';
    await vm.chooseFolder();
    expect(vm.state.saveFolder, '/Volumes/Music/ARIA');
    await vm.toggle(song, _Resolver());
    expect(gateway.folders, ['/Volumes/Music/ARIA']);
    expect(vm.persisted['downloadFolder'], '/Volumes/Music/ARIA');

    final next = DownloadsViewModel(gateway);
    addTearDown(next.close);
    await next.restore(vm.persisted);
    expect(next.state.folder, '/Volumes/Music/ARIA');

    next.resetFolder();
    expect(next.state.saveFolder, '/Users/me/Music/ARIA');
    expect(next.persisted.containsKey('downloadFolder'), isFalse);
  });

  test('platforms without the setting keep their own folder', () async {
    Features.debugUse(Features.resolve(TargetPlatform.android, preview: true));
    final gateway = _Gateway();
    final vm = DownloadsViewModel(gateway);
    addTearDown(vm.close);
    await vm.restore({'downloadFolder': '/somewhere'});
    await vm.chooseFolder();
    await vm.toggle(song, _Resolver());
    expect(gateway.folders, [null]);
  });
}
