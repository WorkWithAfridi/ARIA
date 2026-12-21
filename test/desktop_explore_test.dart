import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

Future<MusicSession> _pump(WidgetTester tester, Size size,
    {Set<Feature> features = const {
      Feature.desktopInput,
      Feature.desktopMenus,
      Feature.desktopExplore,
      Feature.desktopShell
    }}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  Features.debugUse(Features.only(features));
  final s = MusicSession(persist: false);
  s.selectTab(NavigationViewModel.explore);
  final key = GlobalKey<NavigatorState>();
  await tester.pumpWidget(SessionScope(
      session: s,
      child: MaterialApp(
          navigatorKey: key,
          theme: stillwaveTheme(Brightness.dark),
          builder: (context, child) =>
              DesktopShortcuts(s: s, navigatorKey: key, child: child!),
          home: Scaffold(body: ExplorePage(s: s)))));
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (s.explore.state.cards.length > 2) break;
  }
  return s;
}

Future<void> _finish(WidgetTester tester, MusicSession s) async {
  await s.explore.deactivate();
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 13));
  s.dispose();
}

void main() {
  setUp(() => InputModality.instance.debugSet(InputKind.mouse));
  tearDown(() {
    Features.debugUse(null);
    InputModality.instance.debugSet(InputKind.touch);
  });

  testWidgets('the wheel moves one card per gesture', (tester) async {
    final s = await _pump(tester, const Size(700, 900));
    expect(s.explore.state.cards.length, greaterThan(2));
    expect(s.explore.state.index, 0);
    final at = tester.getCenter(find.byKey(const ValueKey('explore-pager')));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: at);
    addTearDown(mouse.removePointer);
    // A burst of notches is one step.
    for (var i = 0; i < 4; i++) {
      await tester.sendEventToBinding(PointerScrollEvent(
          position: at,
          kind: PointerDeviceKind.mouse,
          scrollDelta: const Offset(0, 100),
          timeStamp: Duration(milliseconds: 100 * i)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(s.explore.state.index, 1);

    // After the lock, another notch goes one further, and up goes back.
    await tester.sendEventToBinding(PointerScrollEvent(
        position: at,
        kind: PointerDeviceKind.mouse,
        scrollDelta: const Offset(0, 100),
        timeStamp: const Duration(seconds: 3)));
    await tester.pumpAndSettle();
    expect(s.explore.state.index, 2);
    await tester.sendEventToBinding(PointerScrollEvent(
        position: at,
        kind: PointerDeviceKind.mouse,
        scrollDelta: const Offset(0, -100),
        timeStamp: const Duration(seconds: 6)));
    await tester.pumpAndSettle();
    expect(s.explore.state.index, 1);
    await _finish(tester, s);
  });

  testWidgets('arrow keys, J and K step; the chevrons too', (tester) async {
    final s = await _pump(tester, const Size(700, 900));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(s.explore.state.index, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.pumpAndSettle();
    expect(s.explore.state.index, 2);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.pumpAndSettle();
    expect(s.explore.state.index, 1);
    await tester.tap(find.byKey(const ValueKey('explore-next')));
    await tester.pumpAndSettle();
    expect(s.explore.state.index, 2);
    await tester.tap(find.byKey(const ValueKey('explore-previous')));
    await tester.pumpAndSettle();
    expect(s.explore.state.index, 1);
    await _finish(tester, s);
  });

  testWidgets('a wide window shows the up next list', (tester) async {
    final s = await _pump(tester, const Size(1300, 900));
    expect(find.text('Up next'), findsOneWidget);
    final next = s.explore.state.cards[1].song;
    await tester.tap(find.byKey(ValueKey('upnext-${next.id}')));
    await tester.pumpAndSettle();
    expect(s.explore.state.index, 1);
    await _finish(tester, s);
  });

  testWidgets('a narrow window and phones keep the single card',
      (tester) async {
    var s = await _pump(tester, const Size(700, 900));
    expect(find.text('Up next'), findsNothing);
    await _finish(tester, s);

    s = await _pump(tester, const Size(1300, 900), features: const {});
    expect(find.text('Up next'), findsNothing);
    expect(find.byKey(const ValueKey('explore-next')), findsNothing);
    final at = tester.getCenter(find.byKey(const ValueKey('explore-pager')));
    await tester.sendEventToBinding(PointerScrollEvent(
        position: at,
        kind: PointerDeviceKind.mouse,
        scrollDelta: const Offset(0, 100),
        timeStamp: const Duration(seconds: 1)));
    await tester.pumpAndSettle();
    expect(s.explore.state.index, 0, reason: 'phones ignore the wheel step');
    await _finish(tester, s);
  });

  testWidgets('right click on a card opens its menu', (tester) async {
    final s = await _pump(tester, const Size(700, 900));
    await tester.tapAt(tester.getCenter(find.byKey(const ValueKey('explore-pager'))),
        buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(find.text('Loop this clip'), findsOneWidget);
    expect(find.text('Not interested'), findsOneWidget);
    await _finish(tester, s);
  });

  testWidgets('touch keeps the long-press sheet with the same actions',
      (tester) async {
    final s = await _pump(tester, const Size(500, 900), features: const {});
    InputModality.instance.debugSet(InputKind.touch);
    await tester.longPress(find
        .descendant(
            of: find.byKey(const ValueKey('explore-pager')),
            matching: find.byType(Art))
        .first);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Loop this clip'), findsOneWidget);
    expect(find.text('Play next'), findsOneWidget);
    expect(find.text('Add to playlist'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await _finish(tester, s);
  });
}
