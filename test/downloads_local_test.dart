import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/app/app.dart';

class Remote implements PlaybackResolver {
  int calls = 0;
  @override
  Future<List<AudioSourceCandidate>> resolve(Song song) async {
    calls++;
    return [
      AudioSourceCandidate(
          uri: Uri.parse('https://example.com/audio'),
          container: 'mp4',
          codec: 'aac',
          bitrate: 128000)
    ];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('aria/downloads');
  const song = Song('test', 'Title', 'Artist', 'Album', 100, videoId: 'test');
  var exists = true;
  setUp(() {
    exists = true;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'exists') return exists;
      if (call.method == 'download')
        return 'content://media/external/audio/media/42';
      if (call.method == 'delete') return true;
      return null;
    });
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });
  test(
      'successful download persists a local URI and playback avoids the network',
      () async {
    final downloads = DownloadsViewModel(
        ChannelDownloadsGateway(const MethodChannelDownloads()));
    final remote = Remote();
    await downloads.toggle(song, remote);
    expect(downloads.state.completed, contains(song.id));
    final playback = LocalPlaybackResolver(remote, downloads, () => true);
    final sources = await playback.resolve(song);
    expect(sources.single.uri.scheme, 'content');
    expect(remote.calls, 1);
    await downloads.close();
  });
  test('missing local files are discarded on restore', () async {
    exists = false;
    final downloads = DownloadsViewModel(
        ChannelDownloadsGateway(const MethodChannelDownloads()));
    await downloads.restore({
      'downloadFiles': {'test': 'content://missing'}
    });
    expect(downloads.state.completed, isEmpty);
    await downloads.close();
  });
  test(
      'externally deleted file cannot trigger network playback in offline mode',
      () async {
    final downloads = DownloadsViewModel(
        ChannelDownloadsGateway(const MethodChannelDownloads()));
    await downloads.restore({
      'downloadFiles': {'test': 'content://media/42'}
    });
    exists = false;
    final remote = Remote();
    await expectLater(
        LocalPlaybackResolver(remote, downloads, () => true).resolve(song),
        throwsStateError);
    expect(remote.calls, 0);
    expect(downloads.state.completed, isEmpty);
    await downloads.close();
  });
  test('failed transfer never becomes an offline download', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'download')
        throw PlatformException(
            code: 'download_failed', message: 'Connection interrupted');
      return null;
    });
    final downloads = DownloadsViewModel(
        ChannelDownloadsGateway(const MethodChannelDownloads()));
    await downloads.toggle(song, Remote());
    expect(downloads.state.completed, isEmpty);
    expect(downloads.state.progress, isEmpty);
    expect(downloads.state.errors[song.id], 'Connection interrupted');
    await downloads.close();
  });

  test('removing download deletes the public file and clears offline state',
      () async {
    final downloads = DownloadsViewModel(
        ChannelDownloadsGateway(const MethodChannelDownloads()));
    await downloads.restore({
      'downloadFiles': {'test': 'content://media/42'}
    });
    await downloads.toggle(song, Remote());
    expect(downloads.state.completed, isEmpty);
    expect(downloads.state.files, isEmpty);
    await downloads.close();
  });
}
