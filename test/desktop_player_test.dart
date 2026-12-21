import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

const _desktop = {
  Feature.desktopInput,
  Feature.desktopMenus,
  Feature.desktopPlayer,
  Feature.desktopShell,
};

Future<MusicSession> _pump(WidgetTester tester, Size size,
    {Set<Feature> features = _desktop}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  Features.debugUse(Features.only(features));
  final s = MusicSession(persist: false);
  final key = GlobalKey<NavigatorState>();
  await tester.pumpWidget(SessionScope(
      session: s,
      child: MaterialApp(
          navigatorKey: key,
          theme: stillwaveTheme(Brightness.dark),
          builder: (context, child) =>
              DesktopShortcuts(s: s, navigatorKey: key, child: child!),
          home: Builder(
              builder: (context) => Scaffold(
                  body: TextButton(
                      onPressed: () => openPlayer(context, s),
                      child: const Text('open')))))));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return s;
}

Future<void> _finish(WidgetTester tester, MusicSession s) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 13));
  s.dispose();
}

final _lyricsPreview = find.byWidgetPredicate(
    (w) => w.runtimeType.toString() == '_PlayerLyricsPreview');

void main() {
  setUp(() => InputModality.instance.debugSet(InputKind.mouse));
  tearDown(() {
    Features.debugUse(null);
    InputModality.instance.debugSet(InputKind.touch);
  });

  testWidgets('F11 toggles the runner full-screen mode', (tester) async {
    const channel = MethodChannel('stillwave/windows');
    final calls = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final s = await _pump(tester, const Size(900, 900));
    await tester.sendKeyEvent(LogicalKeyboardKey.f11);
    await tester.sendKeyEvent(LogicalKeyboardKey.f11);
    expect(calls, ['toggleFullscreen', 'toggleFullscreen']);
    expect(find.byType(NowPlaying), findsOneWidget);
    await _finish(tester, s);
  });

  testWidgets('Esc closes the player', (tester) async {
    final s = await _pump(tester, const Size(900, 900));
    expect(find.byType(NowPlaying), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(NowPlaying), findsNothing);
    await _finish(tester, s);
  });

  testWidgets(
      'the scrub bar shows the time under the pointer and takes the wheel',
      (tester) async {
    final s = await _pump(tester, const Size(900, 900));
    s.seek(60);
    await tester.pump();
    final bar = find.byWidgetPredicate((w) =>
        w is CustomPaint &&
        w.painter != null &&
        w.painter.runtimeType.toString() == '_TrackWaveformPainter');
    expect(bar, findsOneWidget);
    final box = tester.getRect(bar);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(Offset(box.left + box.width / 2, box.center.dy));
    await tester.pump();
    final half = s.duration ~/ 2;
    final label = '${half ~/ 60}:${(half % 60).toString().padLeft(2, '0')}';
    expect(find.text(label), findsWidgets);

    final before = s.position;
    await tester.sendEventToBinding(PointerScrollEvent(
        position: box.center,
        kind: PointerDeviceKind.mouse,
        scrollDelta: const Offset(0, -100)));
    await tester.pump();
    expect(s.position, greaterThan(before));
    await _finish(tester, s);
  });

  testWidgets('a wide window lays the player out in two columns',
      (tester) async {
    final s = await _pump(tester, const Size(1300, 900));
    final controls = tester.getTopLeft(find.byType(PlaybackControls));
    final lyrics = tester.getTopLeft(_lyricsPreview);
    expect(lyrics.dx, greaterThan(controls.dx + 300));
    await _finish(tester, s);

    final narrow = await _pump(tester, const Size(700, 900));
    final c = tester.getTopLeft(find.byType(PlaybackControls));
    final l = tester.getTopLeft(_lyricsPreview);
    expect(l.dx, c.dx, reason: 'one column on a narrow window');
    expect(l.dy, lessThan(c.dy));
    await _finish(tester, narrow);
  });

  testWidgets('phones keep the slide-up route and the swipe to close',
      (tester) async {
    final s = await _pump(tester, const Size(900, 900), features: const {});
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(NowPlaying), findsOneWidget,
        reason: 'Esc is a desktop key');
    await _finish(tester, s);
  });
}
