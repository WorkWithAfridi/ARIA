import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

void main() {
  tearDown(() => Features.debugUse(null));

  testWidgets('plain shortcuts type into a focused text field',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Features.debugUse(Features.only({
      Feature.desktopShell,
      Feature.desktopInput,
      Feature.desktopPlayer,
      Feature.desktopLayouts,
    }));
    final s = MusicSession(persist: false);
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(SessionScope(
        session: s,
        child: MaterialApp(
            navigatorKey: navigatorKey,
            theme: stillwaveTheme(Brightness.dark),
            builder: (context, child) => DesktopShortcuts(
                s: s, navigatorKey: navigatorKey, child: child!),
            home: Shell(state: s))));
    await tester.pump(const Duration(seconds: 1));
    s.play(s.current);
    await tester.pump(const Duration(seconds: 1));
    s.selectTab(NavigationViewModel.search);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    final field = find.byType(TextField).first;
    await tester.tap(field);
    await tester.pump();
    final playing = s.playing;
    final volume = DesktopController.instance.muted;
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await tester.pump();
    expect(s.playing, playing, reason: 'space must not play or pause');
    expect(DesktopController.instance.muted, volume,
        reason: 'M must not mute');
    // With no text field focused the same keys are shortcuts again.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(s.playing, !playing, reason: 'space plays or pauses off a field');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 13));
    s.dispose();
  });
}
