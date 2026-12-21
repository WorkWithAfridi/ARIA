import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

import 'screen_audit_test.dart' show captureUi;

Future<MusicSession> _pump(WidgetTester tester, Size size, Set<Feature> features,
    {GlobalKey? boundary}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  Features.debugUse(Features.only(features));
  final s = MusicSession(persist: false);
  await tester.pumpWidget(RepaintBoundary(
      key: boundary,
      child: SessionScope(
          session: s,
          child: MaterialApp(
              theme: stillwaveTheme(Brightness.dark),
              home: Shell(state: s)))));
  await tester.pump(const Duration(milliseconds: 100));
  return s;
}

Future<void> _finish(WidgetTester tester, MusicSession s) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 13));
  s.dispose();
}

const _desktop = {
  Feature.desktopShell,
  Feature.desktopInput,
  Feature.desktopPlayer,
  Feature.desktopLayouts,
};

void main() {
  setUp(() {
    final d = DesktopController.instance;
    d.panelOpen = true;
    d.panel = DesktopPanel.nowPlaying;
  });
  tearDown(() => Features.debugUse(null));

  testWidgets('the docked panel opens on Now playing with artwork and cards',
      (tester) async {
    final key = GlobalKey();
    final s = await _pump(tester, const Size(1440, 900), _desktop,
        boundary: key);
    s.play(s.current);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(NowPlayingPanel), findsOneWidget);
    expect(tester.takeException(), isNull);
    if (const bool.fromEnvironment('CAPTURE_UI')) {
      await captureUi(tester, key, 'windows-1440-now-playing-panel', true);
    }
    await tester.scrollUntilVisible(find.text('Next in queue'), 200,
        scrollable: find.descendant(
            of: find.byType(NowPlayingPanel),
            matching: find.byType(Scrollable)));
    expect(find.text('Credits'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('About the artist'), -200,
        scrollable: find.descendant(
            of: find.byType(NowPlayingPanel),
            matching: find.byType(Scrollable)));
    await _finish(tester, s);
  });

  test('artist fields with a kind and counts split into name and detail', () {
    final video = panelArtistParts('Video • Backstreet Boys • 1.8B views');
    expect(video.name, 'Backstreet Boys');
    expect(video.detail, '1.8B views');
    expect(panelArtistParts('Queen').name, 'Queen');
    expect(panelArtistParts('Queen').detail, isNull);
    expect(panelArtistParts('Video').name, 'Video');
  });

  testWidgets('one side menu: no tabs, and Queue jumps to the full queue',
      (tester) async {
    final s = await _pump(tester, const Size(1440, 900), _desktop);
    s.play(s.current);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(SegmentedButton<DesktopPanel>), findsNothing);
    await tester.tap(find.byTooltip('Queue (Ctrl+Q)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    expect(find.text('Next in queue'), findsNothing);
    expect(find.text('Queue'), findsOneWidget);
    expect(find.text('Show less'), findsWidgets);
    await _finish(tester, s);
  });

  testWidgets('a child screen keeps its title bar between the rail and panel',
      (tester) async {
    final key = GlobalKey();
    final s = await _pump(tester, const Size(1440, 900), _desktop,
        boundary: key);
    s.play(s.current);
    await tester.pump(const Duration(seconds: 1));
    openScreen(
        tester.element(find.byType(NowPlayingBar)),
        DetailFrame(
            s: s, title: 'Child screen', child: const SizedBox.expand()));
    await tester.pump(const Duration(seconds: 1));
    for (var i = 0; i < 5; i++) { await tester.pump(const Duration(milliseconds: 300)); }
    final bar = tester.getRect(find.byType(AppBar, skipOffstage: false).last);
    final panel = tester.getRect(find.byType(NowPlayingPanel));
    expect(bar.left, greaterThan(60), reason: 'starts after the rail');
    expect(bar.right, lessThanOrEqualTo(panel.left + 1),
        reason: 'ends before the side panel');
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(tester.takeException(), isNull);
    if (const bool.fromEnvironment('CAPTURE_UI')) {
      await captureUi(tester, key, 'windows-1440-child-title-bar', true);
    }
    await _finish(tester, s);
  });

  testWidgets('the full screen player centres its content on a wide window',
      (tester) async {
    final key = GlobalKey();
    final s = await _pump(tester, const Size(1440, 1000), _desktop,
        boundary: key);
    s.play(s.current);
    await tester.pump(const Duration(seconds: 1));
    openPlayer(tester.element(find.byType(NowPlayingBar)), s);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    final content = tester.getRect(find.byType(PlaybackControls));
    final art = tester.getRect(find.byTooltip('View album'));
    expect(tester.takeException(), isNull);
    final top = art.top;
    final bottom = content.bottom;
    final screen = tester.getRect(find.byType(NowPlaying));
    // Space above the cover and below the controls differ by less than the
    // header would, instead of all of it sitting at the bottom.
    expect(((screen.bottom - bottom) - (top - screen.top)).abs(), lessThan(120));
    if (const bool.fromEnvironment('CAPTURE_UI')) {
      await captureUi(tester, key, 'windows-1440-player-centred', true);
    }
    await _finish(tester, s);
  });

  testWidgets('the bar track toggles the panel; its artwork goes full screen',
      (tester) async {
    final s = await _pump(tester, const Size(1440, 900), _desktop);
    s.play(s.current);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.descendant(
        of: find.byType(NowPlayingBar), matching: find.text(s.current.title)));
    await tester.pump();
    expect(find.byType(NowPlayingPanel), findsNothing);
    await tester.tap(find.descendant(
        of: find.byType(NowPlayingBar), matching: find.text(s.current.title)));
    await tester.pump();
    expect(find.byType(NowPlayingPanel), findsOneWidget);
    // The bar keeps only like, queue, output and volume, with the slider.
    expect(find.byTooltip('Now playing view'), findsNothing);
    expect(find.byTooltip('Full screen player'), findsNothing);
    expect(
        find.descendant(
            of: find.byType(NowPlayingBar), matching: find.byType(Slider)),
        findsNWidgets(2), reason: 'seek bar and volume');
    await tester.tap(find.bySemanticsLabel('Open full screen player'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.byType(NowPlaying), findsOneWidget);
    await _finish(tester, s);
  });

  testWidgets('a narrow window overlays the panel; phones never get it',
      (tester) async {
    var s = await _pump(tester, const Size(1000, 800), _desktop);
    s.play(s.current);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(NowPlayingPanel), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _finish(tester, s);
    s = await _pump(tester, const Size(390, 844), {});
    s.play(s.current);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(NowPlayingPanel), findsNothing);
    expect(find.byType(NowPlayingBar), findsNothing);
    await _finish(tester, s);
  });
}
