import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

import 'screen_audit_test.dart' show captureUi;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('Manrope')
          ..addFont(rootBundle.load('assets/fonts/ManropeVariable.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  for (final (platform, size) in const [
    ('Windows', Size(1440, 900)),
    ('Windows', Size(1000, 800)),
    ('Windows', Size(520, 800)),
    ('Phone', Size(390, 844)),
  ]) {
    final desktop = platform == 'Windows';
    testWidgets(
        '$platform shell at ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Features.debugUse(Features.only(desktop
          ? {
              Feature.desktopShell,
              Feature.desktopInput,
              Feature.desktopMenus,
              Feature.desktopExplore,
              Feature.desktopPlayer,
              Feature.desktopLayouts,
            }
          : {}));
      addTearDown(() => Features.debugUse(null));
      DesktopController.instance.closePanel();
      final session = MusicSession(persist: false);
      final shell = Shell(state: session);
      final key = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(
          key: key,
          child: SessionScope(
              session: session,
              child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: stillwaveTheme(Brightness.dark, pointer: desktop),
                  home: desktop ? DesktopInputHost(child: shell) : shell))));
      for (final (label, tab) in [
        ('home', NavigationViewModel.home),
        ('search', NavigationViewModel.search),
        ('library', NavigationViewModel.library)
      ]) {
        session.selectTab(tab);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: label);
        expect(find.byType(NowPlayingBar),
            desktop ? findsOneWidget : findsNothing);
        if (const bool.fromEnvironment('CAPTURE_UI')) {
          await captureUi(tester, key,
              '${platform.toLowerCase()}-${size.width.toInt()}-$label', true);
        }
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 13));
      session.dispose();
    });
  }
}
