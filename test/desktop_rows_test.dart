import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

Future<MusicSession> _pump(
    WidgetTester tester, Widget Function(MusicSession) body,
    {Set<Feature> features = const {
      Feature.desktopInput,
      Feature.desktopMenus
    }}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1200, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  Features.debugUse(Features.only(features));
  final s = MusicSession(persist: false);
  await tester.pumpWidget(SessionScope(
      session: s,
      child: MaterialApp(
          theme: stillwaveTheme(Brightness.dark),
          home: Scaffold(
              body: Center(child: SizedBox(width: 600, child: body(s)))))));
  await tester.pump(const Duration(milliseconds: 100));
  return s;
}

Future<void> _finish(WidgetTester tester, MusicSession s) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 13));
  s.dispose();
}

Future<TestGesture> _mouse(WidgetTester tester) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  addTearDown(mouse.removePointer);
  return mouse;
}

void main() {
  setUp(() => InputModality.instance.debugSet(InputKind.mouse));
  tearDown(() {
    Features.debugUse(null);
    InputModality.instance.debugSet(InputKind.touch);
  });

  testWidgets('a track row reveals Play next and More on hover',
      (tester) async {
    final s = await _pump(tester, (s) => TrackRow(song: s.current, s: s));
    expect(find.byTooltip('Play next'), findsNothing);
    final mouse = await _mouse(tester);
    await mouse.moveTo(tester.getCenter(find.byType(TrackRow)));
    await tester.pump();
    expect(find.byTooltip('Play next'), findsOneWidget);
    expect(find.byTooltip('More'), findsOneWidget);

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    expect(find.text('Add to queue'), findsOneWidget);
    await _finish(tester, s);
  });

  testWidgets('right click opens the song menu and a mouse long press does not',
      (tester) async {
    final s = await _pump(tester, (s) => TrackRow(song: s.current, s: s));
    final center = tester.getCenter(find.byType(TrackRow));
    await tester.tapAt(center,
        buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(find.text('Play next'), findsOneWidget);
    expect(find.text('Go to artist'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    await tester.longPressAt(center, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing,
        reason: 'a held mouse click is not a long press');
    await _finish(tester, s);
  });

  testWidgets('the track menu adds a song through the playlist submenu',
      (tester) async {
    final s = await _pump(tester, (s) => TrackRow(song: s.current, s: s));
    s.createPlaylist('Road trip');
    final mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
    final center = tester.getCenter(find.byType(TrackRow));
    await mouse.addPointer(location: center);
    addTearDown(mouse.removePointer);
    await mouse.down(center);
    await mouse.up();
    await tester.pumpAndSettle();
    await mouse.moveTo(tester.getCenter(find.text('Add to playlist')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('New playlist…'), findsOneWidget);
    await tester.tap(find.text('Road trip'));
    await tester.pumpAndSettle();
    expect(s.tracksForPlaylist('Road trip').map((song) => song.id),
        contains(s.current.id));
    await _finish(tester, s);
  });

  testWidgets('the Menu key opens the menu for the focused row',
      (tester) async {
    final s = await _pump(tester, (s) => TrackRow(song: s.current, s: s));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await tester.pumpAndSettle();
    expect(find.text('Add to queue'), findsOneWidget);
    await _finish(tester, s);
  });

  testWidgets('touch keeps the long-press sheet and shows no hover buttons',
      (tester) async {
    final s = await _pump(tester, (s) => TrackRow(song: s.current, s: s));
    InputModality.instance.debugSet(InputKind.touch);
    await tester.pump();
    final mouse = await _mouse(tester);
    await mouse.moveTo(tester.getCenter(find.byType(TrackRow)));
    await tester.pump();
    expect(find.byTooltip('More'), findsNothing);
    await tester.longPress(find.byType(TrackRow));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await _finish(tester, s);
  });

  testWidgets('without the flags nothing changes on a phone', (tester) async {
    final s = await _pump(tester, (s) => TrackRow(song: s.current, s: s),
        features: const {});
    final mouse = await _mouse(tester);
    await mouse.moveTo(tester.getCenter(find.byType(TrackRow)));
    await tester.pump();
    expect(find.byTooltip('More'), findsNothing);
    await tester.tapAt(tester.getCenter(find.byType(TrackRow)),
        buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(find.text('Add to queue'), findsNothing);
    await _finish(tester, s);
  });

  testWidgets('an artwork card shows a play button and a menu on a mouse',
      (tester) async {
    var played = 0;
    final s = await _pump(
        tester,
        (s) => Align(
            child: SizedBox(
                width: 160,
                height: 220,
                child: ArtworkCard(
                    song: s.current,
                    animateEntrance: false,
                    onTap: () {},
                    onPlay: () => played++,
                    actions: (_) => [(label: 'Do it', run: () {})]))));
    final mouse = await _mouse(tester);
    await mouse.moveTo(tester.getCenter(find.byType(ArtworkCard)));
    await tester.pump();
    await tester.tap(find.byTooltip('Play'));
    expect(played, 1);
    await tester.tapAt(tester.getCenter(find.byType(ArtworkCard)),
        buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(find.text('Do it'), findsOneWidget);
    await _finish(tester, s);
  });

  group('queue rows', () {
    Future<MusicSession> queue(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Features.debugUse(
          Features.only({Feature.desktopInput, Feature.desktopMenus}));
      final s = MusicSession(persist: false);
      final tracks = s.knownTracks.where((t) => t.id != s.current.id).toList();
      s.addToQueue(tracks[0]);
      s.addToQueue(tracks[1]);
      await tester.pumpWidget(SessionScope(
          session: s,
          child: MaterialApp(
              theme: stillwaveTheme(Brightness.dark), home: QueuePage(s: s))));
      await tester.pump(const Duration(milliseconds: 100));
      return s;
    }

    testWidgets('a mouse drag does not dismiss a row; the button removes it',
        (tester) async {
      final s = await queue(tester);
      final before = s.queue.length;
      final row = find.byKey(ValueKey('queue-${s.queue[1].id}'));
      expect(row, findsOneWidget);
      final drag = await _mouse(tester);
      await drag.down(tester.getCenter(row));
      for (var i = 0; i < 10; i++) {
        await drag.moveBy(const Offset(-50, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await drag.up();
      await tester.pumpAndSettle();
      expect(s.queue.length, before);

      final mouse = drag;
      await mouse.moveTo(tester.getCenter(row));
      await tester.pump();
      await tester.tap(find.byTooltip('Remove from queue').first);
      await tester.pumpAndSettle();
      expect(s.queue.length, before - 1);
      await _finish(tester, s);
    });

    testWidgets('Delete removes the focused row', (tester) async {
      final s = await queue(tester);
      final before = s.queue.length;
      for (var i = 0; i < 20; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final focus = FocusManager.instance.primaryFocus?.context;
        if (focus?.findAncestorWidgetOfExactType<QueueSongRow>() != null) {
          break;
        }
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(s.queue.length, lessThan(before));
      await _finish(tester, s);
    });
  });
}
