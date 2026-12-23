import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

final _navigatorKey = GlobalKey<NavigatorState>();

Future<MusicSession> _pump(WidgetTester tester, Size size,
    {required bool desktop, Set<Feature> extra = const {}}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  Features.debugUse(
      Features.only(desktop ? {Feature.desktopShell, ...extra} : {}));
  final s = MusicSession(persist: false);
  await tester.pumpWidget(SessionScope(
      session: s,
      child: MaterialApp(
          navigatorKey: _navigatorKey,
          theme: stillwaveTheme(Brightness.dark),
          builder: (context, child) => DesktopShortcuts(
              s: s, navigatorKey: _navigatorKey, child: child!),
          home: Shell(state: s))));
  await tester.pump(const Duration(milliseconds: 100));
  return s;
}

Future<void> _finish(WidgetTester tester, MusicSession s) async {
  await tester.pumpWidget(const SizedBox());
  // Artwork colour extraction leaves a 12 second timer behind.
  await tester.pump(const Duration(seconds: 13));
  s.dispose();
}

void main() {
  tearDown(() => Features.debugUse(null));

  testWidgets('phones and Android never get the desktop frame', (tester) async {
    final s = await _pump(tester, const Size(1440, 900), desktop: false);
    s.play(s.current);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(NowPlayingBar), findsNothing);
    expect(find.byType(PlayerSidePanel), findsNothing);
    await _finish(tester, s);
  });

  testWidgets('the desktop shell shows the bar and a docked panel',
      (tester) async {
    final s = await _pump(tester, const Size(1440, 900), desktop: true);
    s.play(s.current);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(NowPlayingBar), findsOneWidget);
    expect(find.byType(PlayerSidePanel), findsOneWidget);
    DesktopController.instance.closePanel();
    await tester.pump();
    expect(find.byType(PlayerSidePanel), findsNothing);
    await _finish(tester, s);
  });

  for (final desktop in [true, false]) {
    testWidgets(
        'tab transitions run ${desktop ? 'vertically' : 'horizontally'}',
        (tester) async {
      final s = await _pump(tester, const Size(1440, 900), desktop: desktop);
      final home = find.byType(HomePage);
      final search = find.byType(SearchPage);
      final origin = tester.getTopLeft(home);

      s.selectTab(NavigationViewModel.search);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      final entering = tester.getTopLeft(search) - origin;
      final leaving = tester.getTopLeft(home) - origin;
      if (desktop) {
        expect(entering.dx, closeTo(0, 0.01));
        expect(entering.dy, greaterThan(0));
        expect(leaving.dy, lessThan(0));
      } else {
        expect(entering.dx, greaterThan(0));
        expect(entering.dy, closeTo(0, 0.01));
        expect(leaving.dx, lessThan(0));
      }

      await tester.pump(const Duration(milliseconds: 160));
      expect(tester.getTopLeft(search), origin);

      s.selectTab(NavigationViewModel.home);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      final returning = tester.getTopLeft(home) - origin;
      expect(desktop ? returning.dy : returning.dx, lessThan(0));
      await _finish(tester, s);
    });
  }

  testWidgets('a narrow window overlays the panel and keeps the bar compact',
      (tester) async {
    final s = await _pump(tester, const Size(1000, 800), desktop: true);
    s.play(s.current);
    DesktopController.instance.togglePanel(DesktopPanel.queue);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(NowPlayingBar), findsOneWidget);
    expect(find.byType(DesktopPanelOverlay), findsOneWidget);
    await _finish(tester, s);
  });

  testWidgets('keyboard shortcuts control playback', (tester) async {
    final s = await _pump(tester, const Size(1440, 900), desktop: true);
    s.play(s.current);
    await tester.pump(const Duration(seconds: 1));
    final before = s.playing;
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(s.playing, !before);
    final shuffle = s.shuffle;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(s.shuffle, !shuffle);
    await _finish(tester, s);
  });

  testWidgets('macOS uses ⌘ and leaves ⌘Q to the system (D6)', (tester) async {
    final s = await _pump(tester, const Size(1440, 900),
        desktop: true, extra: {Feature.commandKeyShortcuts});
    final shuffle = s.shuffle;
    // Ctrl+S does nothing on macOS…
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(s.shuffle, shuffle);
    // …⌘S toggles shuffle.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pump();
    expect(s.shuffle, !shuffle);
    // ⌘Q is not the queue; ⌥⌘U is.
    final desktop = DesktopController.instance;
    (DesktopPanel, bool) panelState() => (desktop.panel, desktop.panelOpen);
    final panel = panelState();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    final quit = await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pump();
    expect(quit, isFalse, reason: '⌘Q must reach the menu bar');
    expect(panelState(), panel);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyU);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pump();
    expect(panelState(), isNot(panel));
    await _finish(tester, s);
  });

  test('shortcut labels follow the platform', () {
    Features.debugUse(Features.only({}));
    expect(shortcutLabel('Queue (Ctrl+Q)'), 'Queue (Ctrl+Q)');
    Features.debugUse(Features.only({Feature.commandKeyShortcuts}));
    expect(shortcutLabel('Queue (Ctrl+Q)'), 'Queue (⌥⌘U)');
    expect(shortcutLabel('Ctrl+→ / Ctrl+←'), '⌘→ / ⌘←');
    expect(shortcutLabel('Alt+← / Esc'), '⌘[ / Esc');
    expect(shortcutLabel('F11'), '⌃⌘F');
    expect(shortcutLabel('Ctrl F'), '⌘F');
    expect(desktopShortcutHelp.map((row) => row.$1).join(' '),
        isNot(contains('Ctrl')));
  });
}
