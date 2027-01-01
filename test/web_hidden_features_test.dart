import 'package:aria/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A browser may not read YouTube's audio, so the equalizer and downloads are
/// hidden there (docs/WEB.md) and only there.
void main() {
  test('hidden in every browser, shown on every other platform', () {
    for (final platform in TargetPlatform.values) {
      final web = Features.resolve(platform, isWeb: true, preview: false);
      expect(web.showsEqualizer || web.showsDownloads, isFalse,
          reason: 'web on $platform');
      final app = Features.resolve(platform, preview: false);
      expect(app.showsEqualizer && app.showsDownloads, isTrue,
          reason: '$platform');
    }
  });

  for (final isWeb in [true, false]) {
    testWidgets('Settings ${isWeb ? 'hides' : 'shows'} them, web: $isWeb',
        (tester) async {
      tester.view
        ..physicalSize = const Size(500, 3000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Features.debugUse(Features.resolve(TargetPlatform.android,
          isWeb: isWeb, preview: false));
      addTearDown(() => Features.debugUse(null));
      final session = MusicSession(persist: false);
      await tester.pumpWidget(MaterialApp(
          theme: ariaTheme(Brightness.dark), home: SettingsPage(s: session)));
      await tester.pump(const Duration(seconds: 1));
      final matcher = isWeb ? findsNothing : findsOneWidget;
      for (final label in [
        'Equalizer',
        'Downloads',
        'Offline library',
        'Offline mode',
        'Wi-Fi downloads only',
      ]) {
        expect(find.text(label), matcher, reason: label);
      }
      expect(find.text('System status'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 13));
      session.dispose();
    });
  }
}
