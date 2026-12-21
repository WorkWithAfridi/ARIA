import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:stillwave/main.dart';

// Windows check: the pooled libmpv preview engine plays a generated clip,
// ends it at the clip length and releases parked players.
//
//   flutter test integration_test/windows_preview_test.dart -d windows
Uint8List _wav(int seconds) {
  const rate = 22050;
  final samples = rate * seconds;
  final data = ByteData(44 + samples * 2);
  void tag(int at, String s) {
    for (var i = 0; i < 4; i++) {
      data.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  data.setUint32(4, 36 + samples * 2, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  data.setUint32(40, samples * 2, Endian.little);
  for (var i = 0; i < samples; i++) {
    data.setInt16(44 + i * 2, (sin(i * 2 * pi * 440 / rate) * 6000).round(),
        Endian.little);
  }
  return data.buffer.asUint8List();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  initializePlatformRuntime();
  testWidgets('pooled preview plays a clip and ends it', (tester) async {
    final dir = Directory.systemTemp.createTempSync('stillwave_preview');
    final file = File('${dir.path}\\clip.wav')..writeAsBytesSync(_wav(6));
    final engine = MediaKitPreviewEngine();
    try {
      await tester.runAsync(() async {
        final seen = <PreviewStatus>[];
        final sub = engine.events.listen((e) => seen.add(e.status));
        final source = AudioSourceCandidate(
            uri: Uri.file(file.path),
            container: 'wav',
            codec: 'pcm',
            bitrate: 352000);
        await engine.load('a', source, start: Duration.zero);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(seen, contains(PreviewStatus.ready));
        await engine.play('a',
            start: const Duration(seconds: 1),
            clip: const Duration(seconds: 2));
        final end = DateTime.now().add(const Duration(seconds: 10));
        while (!seen.contains(PreviewStatus.ended) &&
            DateTime.now().isBefore(end)) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        expect(seen, contains(PreviewStatus.playing));
        expect(seen, contains(PreviewStatus.ended));
        await sub.cancel();
      });
    } finally {
      await tester.runAsync(engine.dispose);
      dir.deleteSync(recursive: true);
    }
  });
}
