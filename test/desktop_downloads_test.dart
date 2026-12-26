import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aria/main.dart';

void main() {
  late HttpServer server;
  late Directory music;
  final audio =
      Uint8List.fromList(List.generate(9 * 1024 * 1024 + 123, (i) => i % 251));
  var behaviour = 'ok';

  setUp(() async {
    behaviour = 'ok';
    music = Directory.systemTemp.createTempSync('sw-music-');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      switch (behaviour) {
        case 'json':
          request.response
            ..headers.contentType = ContentType.json
            ..write('{}');
        case 'error':
          request.response.statusCode = 403;
        case 'slow':
          request.response
            ..headers.contentType = ContentType('audio', 'mp4')
            ..contentLength = audio.length
            ..add(audio.sublist(0, 1000));
          await request.response.flush();
          await Future<void>.delayed(const Duration(seconds: 30));
        case 'noranges':
          request.response
            ..headers.contentType = ContentType('audio', 'mp4')
            ..contentLength = audio.length
            ..add(audio);
        default:
          // Honour Range like the stream servers do.
          final range = request.headers.value('range');
          final match = range == null
              ? null
              : RegExp(r'bytes=(\d+)-(\d+)').firstMatch(range);
          if (match == null) {
            request.response
              ..headers.contentType = ContentType('audio', 'mp4')
              ..contentLength = audio.length
              ..add(audio);
          } else {
            final from = int.parse(match.group(1)!);
            final to = min(int.parse(match.group(2)!), audio.length - 1);
            request.response
              ..statusCode = 206
              ..headers.contentType = ContentType('audio', 'mp4')
              ..headers.set('content-range', 'bytes $from-$to/${audio.length}')
              ..contentLength = to - from + 1
              ..add(audio.sublist(from, to + 1));
          }
      }
      await request.response.close().catchError((_) {});
    });
  });

  tearDown(() async {
    await server.close(force: true);
    music.deleteSync(recursive: true);
  });

  Map<String, Object?> args() => {
        'id': 'abc',
        'url': 'http://127.0.0.1:${server.port}/a',
        'headers': <String, String>{},
        'title': 'A: Song?',
        'artist': 'Some/One',
        'album': 'Album',
        'container': 'mp4',
        'duration': 10,
      };

  test('locate re-roots a file whose app container moved', () async {
    // iOS gives the app a new container folder on every install.
    final downloads =
        DesktopDownloads(musicDirectory: music, findFfmpeg: false);
    final saved = File('${music.path}/Artist - Song [abc].opus')
      ..writeAsBytesSync([1, 2, 3]);
    final stale = 'file:///var/mobile/Containers/Data/Application/OLD/'
        'Library/Application%20Support/ARIA/Downloads/'
        'Artist%20-%20Song%20%5Babc%5D.opus';
    expect(await downloads.invokeMethod<String>('locate', {'uri': stale}),
        saved.uri.toString());
    expect(
        await downloads
            .invokeMethod<String>('locate', {'uri': saved.uri.toString()}),
        saved.uri.toString());
    saved.deleteSync();
    expect(await downloads.invokeMethod<String>('locate', {'uri': stale}),
        isNull);
  });

  test('container downloads keep the original and re-root on restore',
      () async {
    Features.debugUse(Features.resolve(TargetPlatform.iOS, preview: true));
    addTearDown(() => Features.debugUse(null));
    final vm = DownloadsViewModel(ChannelDownloadsGateway(
        DesktopDownloads(musicDirectory: music, findFfmpeg: false)));
    addTearDown(vm.close);
    expect(vm.format, DownloadFormat.original);
    final saved = File('${music.path}/A - B [x].webm')
      ..writeAsBytesSync([1, 2, 3]);
    await vm.restore({
      'downloadFiles': {
        'x': 'file:///old/container/Downloads/A%20-%20B%20%5Bx%5D.webm',
        'gone': 'file:///old/container/Downloads/missing.webm',
      }
    });
    expect(vm.state.files, {'x': saved.uri.toString()});
    expect(await vm.findFile('x'), saved.uri.toString());
  });

  test('saves the audio under a safe name and reports progress', () async {
    final downloads =
        DesktopDownloads(musicDirectory: music, findFfmpeg: false);
    final events = <Map<String, Object?>>[];
    downloads.onProgress(events.add);
    final uri = await downloads.invokeMethod<String>('download', args());
    expect(uri, isNotNull);
    final file = File(Uri.parse(uri!).toFilePath());
    expect(file.existsSync(), isTrue);
    expect(file.lengthSync(), audio.length);
    expect(file.uri.pathSegments.last, 'Some_One - A_ Song_ [abc].m4a');
    expect(await downloads.invokeMethod<bool>('exists', {'uri': uri}), isTrue);
    expect(
        await downloads.invokeMethod<int>('size', {'uri': uri}), audio.length);
    expect(await downloads.invokeMethod<bool>('delete', {'uri': uri}), isTrue);
    expect(await downloads.invokeMethod<bool>('exists', {'uri': uri}), isFalse);
    expect(music.listSync().whereType<File>(), isEmpty);
  });

  test('saves into the chosen folder, and fails early when it is unusable',
      () async {
    final chosen = Directory('${music.path}/Chosen/Sub');
    final downloads = DesktopDownloads(
        musicDirectory: Directory('${music.path}/Default'),
        findFfmpeg: false,
        pickFolder: () async => chosen.path);
    expect(await downloads.invokeMethod<String>('defaultFolder'),
        '${music.path}/Default');
    expect(await downloads.invokeMethod<String>('chooseFolder'), chosen.path);
    final uri = await downloads
        .invokeMethod<String>('download', {...args(), 'folder': chosen.path});
    expect(File(Uri.parse(uri!).toFilePath()).parent.path, chosen.path);
    expect(Directory('${music.path}/Default').existsSync(), isFalse);

    // A folder below a file cannot be created (like an unplugged drive).
    final blocker = File('${music.path}/blocker')..writeAsStringSync('x');
    await expectLater(
        downloads.invokeMethod<String>(
            'download', {...args(), 'folder': '${blocker.path}/Music'}),
        throwsA(isA<PlatformException>().having((error) => error.message,
            'message', contains('Choose another download folder'))));
  });

  test('a server that ignores ranges still downloads everything', () async {
    behaviour = 'noranges';
    final downloads =
        DesktopDownloads(musicDirectory: music, findFfmpeg: false);
    final uri = await downloads.invokeMethod<String>('download', args());
    expect(File(Uri.parse(uri!).toFilePath()).lengthSync(), audio.length);
  });

  test('refuses anything that is not audio over https or loopback', () async {
    final downloads =
        DesktopDownloads(musicDirectory: music, findFfmpeg: false);
    expect(
        () => downloads.invokeMethod<String>(
            'download', {...args(), 'url': 'http://example.com/a'}),
        throwsA(isA<PlatformException>()));
    behaviour = 'json';
    expect(() => downloads.invokeMethod<String>('download', args()),
        throwsA(isA<PlatformException>()));
    behaviour = 'error';
    expect(
        () => downloads.invokeMethod<String>('download', args()),
        throwsA(isA<PlatformException>()
            .having((e) => e.message, 'message', contains('403'))));
  });

  test('a cancelled download publishes nothing', () async {
    behaviour = 'slow';
    final downloads =
        DesktopDownloads(musicDirectory: music, findFfmpeg: false);
    final result = downloads.invokeMethod<String>('download', args());
    final failure = expectLater(result, throwsA(isA<PlatformException>()));
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await downloads.invokeMethod<void>('cancel', {'id': 'abc'});
    await failure;
    expect(music.listSync(), isEmpty);
  });

  test('encodes to MP3 with ffmpeg when it is installed', () async {
    final ffmpeg = locateFfmpeg();
    if (ffmpeg == null) {
      markTestSkipped('No ffmpeg.exe (set ARIA_FFMPEG).');
      return;
    }
    // A real WAV is needed for ffmpeg to decode; serve one.
    final wav = BytesBuilder();
    void i32(int v) => wav
        .add(Uint8List(4)..buffer.asByteData().setInt32(0, v, Endian.little));
    void i16(int v) => wav
        .add(Uint8List(2)..buffer.asByteData().setInt16(0, v, Endian.little));
    const rate = 44100, n = rate * 2;
    wav.add('RIFF'.codeUnits);
    i32(36 + n * 4);
    wav.add('WAVEfmt '.codeUnits);
    i32(16);
    i16(1);
    i16(2);
    i32(rate);
    i32(rate * 4);
    i16(4);
    i16(16);
    wav.add('data'.codeUnits);
    i32(n * 4);
    for (var k = 0; k < n; k++) {
      final v = 6000 * (k % 100 < 50 ? 1 : -1);
      i16(v);
      i16(v);
    }
    final body = wav.toBytes();
    await server.close(force: true);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response
        ..headers.contentType = ContentType('audio', 'wav')
        ..contentLength = body.length
        ..add(body);
      await request.response.close();
    });
    final downloads = DesktopDownloads(musicDirectory: music, ffmpeg: ffmpeg);
    final events = <Map<String, Object?>>[];
    downloads.onProgress(events.add);
    final uri = await downloads
        .invokeMethod<String>('download', {...args(), 'duration': 2});
    final file = File(Uri.parse(uri!).toFilePath());
    expect(file.path, endsWith('.mp3'));
    expect(file.lengthSync(), greaterThan(1000));
    final head = file.readAsBytesSync().sublist(0, 3);
    expect(String.fromCharCodes(head), 'ID3');
    expect(events.any((e) => e['stage'] == 'converting'), isTrue);
  });

  test('original keeps the streamed codec and only rewrites the container',
      () {
    final opus = downloadFfmpegArguments(
        format: 'original', webm: true, input: 'in', output: 'out');
    expect(opus, containsAllInOrder(['-c:a', 'copy', '-f', 'opus', 'out']));
    expect(opus, isNot(contains('libmp3lame')));
    final aac = downloadFfmpegArguments(
        format: 'original', webm: false, input: 'in', output: 'out');
    expect(aac, containsAllInOrder(['-c:a', 'copy', '-f', 'ipod']));
    final mp3 = downloadFfmpegArguments(
        format: 'mp3', webm: true, input: 'in', output: 'out', bitrate: '320k');
    expect(mp3, containsAllInOrder(['libmp3lame', '-b:a', '320k']));
    expect(downloadExtension('original', true), 'opus');
    expect(downloadExtension('original', false), 'm4a');
    expect(downloadExtension('mp3', true), 'mp3');
  });

  test('saves the original Opus with ffmpeg when it is installed', () async {
    final ffmpeg = locateFfmpeg();
    if (ffmpeg == null) {
      markTestSkipped('No ffmpeg.exe (set ARIA_FFMPEG).');
      return;
    }
    final scratch = Directory.systemTemp.createTempSync('aria-opus-');
    addTearDown(() => scratch.deleteSync(recursive: true));
    final source = '${scratch.path}${Platform.pathSeparator}source.webm';
    final made = await Process.run(ffmpeg, [
      '-nostdin', '-y', '-loglevel', 'error', '-f', 'lavfi', //
      '-i', 'sine=frequency=440:duration=2', '-ac', '2', //
      '-c:a', 'libopus', '-b:a', '160k', '-f', 'webm', source,
    ]);
    if (made.exitCode != 0) {
      markTestSkipped('This ffmpeg cannot encode Opus.');
      return;
    }
    final body = File(source).readAsBytesSync();
    await server.close(force: true);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response
        ..headers.contentType = ContentType('audio', 'webm')
        ..contentLength = body.length
        ..add(body);
      await request.response.close();
    });
    final downloads = DesktopDownloads(musicDirectory: music, ffmpeg: ffmpeg);
    final events = <Map<String, Object?>>[];
    downloads.onProgress(events.add);
    final uri = await downloads.invokeMethod<String>('download', {
      ...args(),
      'duration': 2,
      'container': 'webm',
      'format': 'original',
    });
    final file = File(Uri.parse(uri!).toFilePath());
    expect(file.path, endsWith('.opus'));
    expect(String.fromCharCodes(file.readAsBytesSync().sublist(0, 4)), 'OggS');
    expect(events.any((e) => e['stage'] == 'saving'), isTrue);
  });
}
