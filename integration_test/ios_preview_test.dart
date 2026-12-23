import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:stillwave/main.dart';

// iOS Explore previews (docs/IOS.md): the pooled libmpv engine parks real
// WebM/Opus clips resolved by the shared core and hands the one audio output
// from clip to clip (Feature.exclusiveAudioOutput): parked clips sit on
// libmpv's `null` output, only the playing clip holds the real one.
//
// The real output is `audiounit` on a device. The simulator libmpv has no
// `audiounit`, so there it is libmpv's `pcm` file writer, which also proves
// decoded audio reached an output.
//
//   flutter test integration_test/ios_preview_test.dart -d <iPhone or simulator>
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  initializePlatformRuntime();
  testWidgets('iOS: pooled previews hand the audio output over',
      (tester) async {
    expect(Features.current.has(Feature.pooledPreview), true);
    expect(Features.current.has(Feature.exclusiveAudioOutput), true);
    final dir = Directory.systemTemp.createTempSync('stillwave_preview');
    final players = <mk.NativePlayer>[];
    final engine = MediaKitPreviewEngine(
        handOverOutput: true,
        liveOutput: 'audiounit,pcm',
        create: () {
          final player = mk.Player(
              configuration: const mk.PlayerConfiguration(
                  bufferSize: 8 * 1024 * 1024, title: 'Stillwave preview'));
          final native = player.platform! as mk.NativePlayer;
          unawaited(native.setProperty(
              'ao-pcm-file', '${dir.path}/clip${players.length}.wav'));
          players.add(native);
          return player;
        });
    Future<String> output(int i) => players[i].getProperty('current-ao');
    try {
      await tester.runAsync(() async {
        final songs = (await YoutubeMusicRepository().search('Daft Punk'))
            .where((s) => s.videoId != null)
            .take(3)
            .toList();
        final seen = <String, List<PreviewStatus>>{};
        final sub = engine.events.listen((e) {
          (seen[e.id] ??= []).add(e.status);
          if (e.error != null) debugPrint('[ios-preview] error ${e.error}');
        });
        const start = Duration(seconds: 30);
        for (final song in songs) {
          final source = (await CatalogPlatform.resolve(song, {}, true)).first;
          debugPrint('[ios-preview] park ${song.title}: '
              '${source.container}/${source.codec}');
          await engine.load(song.id, source, start: start);
        }
        await Future<void>.delayed(const Duration(milliseconds: 300));
        for (final song in songs) {
          expect(seen[song.id], contains(PreviewStatus.ready),
              reason: '${song.title} loads');
        }
        debugPrint('[ios-preview] parked outputs '
            '${[for (var i = 0; i < 3; i++) await output(i)]}');
        for (var i = 0; i < 3; i++) {
          expect(await output(i), anyOf('null', ''),
              reason: 'parked clip $i has no real output');
        }

        Future<void> playUntilEnd(int i) async {
          final id = songs[i].id;
          await engine.play(id, start: start, clip: const Duration(seconds: 3));
          final outputs = [for (var j = 0; j < 3; j++) await output(j)];
          debugPrint('[ios-preview] playing $i, outputs $outputs');
          expect(outputs[i], isNot(anyOf('null', '')),
              reason: 'the playing clip holds the real output');
          for (var j = 0; j < 3; j++) {
            if (j != i) {
              expect(outputs[j], anyOf('null', ''), reason: 'clip $j parked');
            }
          }
          final end = DateTime.now().add(const Duration(seconds: 20));
          while (!(seen[id] ?? []).contains(PreviewStatus.ended) &&
              DateTime.now().isBefore(end)) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
          expect(seen[id], contains(PreviewStatus.playing));
          expect(seen[id], contains(PreviewStatus.ended));
          expect(seen[id], isNot(contains(PreviewStatus.error)));
        }

        await playUntilEnd(0);
        await playUntilEnd(1);
        final rendered = [
          for (var i = 0; i < 3; i++)
            File('${dir.path}/clip$i.wav').existsSync()
                ? File('${dir.path}/clip$i.wav').lengthSync()
                : 0
        ];
        debugPrint('[ios-preview] bytes rendered per clip $rendered');
        await sub.cancel();
      });
    } finally {
      await engine.dispose();
      dir.deleteSync(recursive: true);
    }
  });
}
