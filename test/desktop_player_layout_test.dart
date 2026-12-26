import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aria/main.dart';

import 'screen_audit_test.dart' show captureUi;

/// The wide compact player (docs/DESKTOP_COMPACT.md §5.7): the cover column
/// sits in the middle of the height and the tabs fill it, without overflow
/// from a small laptop window to a tall monitor.
void main() {
  setUpAll(() async {
    await (FontLoader('Manrope')
          ..addFont(rootBundle.load('assets/fonts/ManropeVariable.ttf')))
        .load();
  });
  tearDown(() => Features.debugUse(null));

  for (final size in const [
    Size(1280, 760),
    Size(1440, 900),
    Size(1880, 2000),
  ]) {
    testWidgets('wide player at ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Features.debugUse(Features.only(const {
        Feature.desktopShell,
        Feature.desktopInput,
        Feature.desktopPlayer,
        Feature.desktopLayouts,
        Feature.desktopCompact,
      }));
      final s = MusicSession(persist: false);
      final key = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(
          key: key,
          child: SessionScope(
              session: s,
              child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: ariaTheme(Brightness.dark,
                      pointer: true, compact: true),
                  home: NowPlaying(s: s)))));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);

      // Lyrics and the queue are tabs here, not buttons under the transport.
      expect(find.text('Lyrics'), findsOneWidget);
      expect(find.byKey(const ValueKey('player-open-queue')), findsNothing);
      expect(find.byKey(const ValueKey('player-open-lyrics')), findsNothing);

      // The cover column is centred in the height under the header.
      final play = tester.getCenter(find.byType(PlaybackControls));
      final cover = tester.getRect(find.byType(ClipRRect).first);
      final middle = (cover.top + play.dy) / 2;
      expect((middle - (kToolbarHeight + size.height) / 2).abs(),
          lessThan(size.height * .2));

      if (const bool.fromEnvironment('CAPTURE_UI')) {
        await captureUi(tester, key,
            'player-wide-${size.width.toInt()}x${size.height.toInt()}', true);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 13));
      s.dispose();
    });
  }
}
