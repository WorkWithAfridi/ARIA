import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:stillwave/main.dart';

// iOS Explore previews (docs/IOS.md): the pooled libmpv engine loads a real
// WebM/Opus clip resolved by the shared core, plays it and ends it at the
// clip length. As in ios_playback_test.dart, the simulator has no
// `audiounit`, so the test's players fall back to libmpv's `null` output.
//
//   flutter test integration_test/ios_preview_test.dart -d <iPhone or simulator>
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  initializePlatformRuntime();
  testWidgets('iOS: pooled preview plays a resolved Opus clip', (tester) async {
    expect(Features.current.has(Feature.pooledPreview), true);
    final engine = MediaKitPreviewEngine(create: () {
      final player = mk.Player(
          configuration: const mk.PlayerConfiguration(
              bufferSize: 8 * 1024 * 1024, title: 'Stillwave preview'));
      unawaited((player.platform! as mk.NativePlayer)
          .setProperty('ao', 'audiounit,null'));
      return player;
    });
    try {
      await tester.runAsync(() async {
        final songs = await YoutubeMusicRepository().search('Daft Punk');
        final song = songs.firstWhere((s) => s.videoId != null);
        final source = (await CatalogPlatform.resolve(song, {}, true)).first;
        debugPrint('[ios-preview] ${song.title}: '
            '${source.container}/${source.codec}');
        final seen = <PreviewStatus>[];
        final sub = engine.events.listen((e) {
          seen.add(e.status);
          if (e.error != null) debugPrint('[ios-preview] error ${e.error}');
        });
        const start = Duration(seconds: 30);
        await engine.load('a', source, start: start);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(seen, contains(PreviewStatus.ready), reason: 'clip loads');
        await engine.play('a', start: start, clip: const Duration(seconds: 4));
        final end = DateTime.now().add(const Duration(seconds: 20));
        while (!seen.contains(PreviewStatus.ended) &&
            DateTime.now().isBefore(end)) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        debugPrint('[ios-preview] events ${seen.toSet()}');
        expect(seen, contains(PreviewStatus.playing), reason: 'clip plays');
        expect(seen, contains(PreviewStatus.ended), reason: 'clip ends');
        expect(seen, isNot(contains(PreviewStatus.error)));
        await sub.cancel();
      });
    } finally {
      await engine.dispose();
    }
  });
}
