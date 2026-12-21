import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

const _features = {
  Feature.desktopInput,
  Feature.desktopMenus,
  Feature.desktopLayouts
};

Future<MusicSession> _pump(
    WidgetTester tester, Widget Function(MusicSession) page,
    {Set<Feature> features = _features,
    Size size = const Size(900, 1400)}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  Features.debugUse(Features.only(features));
  final s = MusicSession(persist: false);
  await tester.pumpWidget(SessionScope(
      session: s,
      child:
          MaterialApp(theme: stillwaveTheme(Brightness.dark), home: page(s))));
  await tester.pump(const Duration(milliseconds: 200));
  return s;
}

Future<void> _finish(WidgetTester tester, MusicSession s) async {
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

  Widget album(MusicSession s) => CollectionPage(
      s: s, title: 'Mix', items: s.knownTracks.take(6).toList(), kind: 'Album');

  testWidgets('Ctrl+click picks a song, Shift+click a range, Ctrl+A all',
      (tester) async {
    final s = await _pump(tester, album);
    final songs = s.knownTracks.take(6).toList();
    final played = s.current;

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.tap(find.text(songs[1].title));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(s.current, played, reason: 'a Ctrl+click does not play');
    expect(find.byKey(ValueKey('select-${songs[1].id}')), findsOneWidget);
    expect(
        tester
            .widget<CheckboxListTile>(
                find.byKey(ValueKey('select-${songs[1].id}')))
            .value,
        isTrue);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.tap(find.byKey(ValueKey('select-${songs[4].id}')));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    for (var i = 1; i <= 4; i++) {
      expect(
          tester
              .widget<CheckboxListTile>(
                  find.byKey(ValueKey('select-${songs[i].id}')))
              .value,
          isTrue,
          reason: 'song $i is in the range');
    }
    expect(
        tester
            .widget<CheckboxListTile>(
                find.byKey(ValueKey('select-${songs[0].id}')))
            .value,
        isFalse);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<CheckboxListTile>(
                find.byKey(ValueKey('select-${songs[0].id}')))
            .value,
        isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsNothing);
    await _finish(tester, s);
  });

  testWidgets('a plain click still plays, and phones never pick on Ctrl',
      (tester) async {
    var s = await _pump(tester, album);
    final songs = s.knownTracks.take(6).toList();
    await tester.tap(find.text(songs[2].title));
    await tester.pump();
    expect(s.current.id, songs[2].id);
    expect(find.byType(CheckboxListTile), findsNothing);
    await _finish(tester, s);

    s = await _pump(tester, album, features: const {});
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.tap(find.text(songs[3].title));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(find.byType(CheckboxListTile), findsNothing);
    await _finish(tester, s);
  });

  testWidgets('dragging a song onto a playlist adds it', (tester) async {
    final s = await _pump(
        tester,
        (s) => Scaffold(
                body: Column(children: [
              TrackRow(song: s.knownTracks.first, s: s),
              PlaylistRow(s: s, name: 'Road trip'),
            ])));
    s.createPlaylist('Road trip');
    await tester.pump();
    final song = s.knownTracks.first;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.down(tester.getCenter(find.text(song.title)));
    await mouse.moveBy(const Offset(0, 20));
    await mouse.moveTo(tester.getCenter(find.text('Road trip')));
    await tester.pump();
    await mouse.up();
    await tester.pumpAndSettle();
    expect(
        s.tracksForPlaylist('Road trip').map((x) => x.id), contains(song.id));
    await _finish(tester, s);
  });

  testWidgets('queue selections remove upcoming songs in bulk', (tester) async {
    final s = await _pump(tester, (s) => QueuePage(s: s));
    final first = s.knownTracks.firstWhere((song) => song.id != s.current.id);
    final second = s.knownTracks
        .firstWhere((song) => song.id != s.current.id && song.id != first.id);
    s.addToQueue(first);
    s.addToQueue(second);
    await tester.pumpAndSettle();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.tap(find.text(first.title));
    await tester.tap(find.text(second.title));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Remove'));
    await tester.pumpAndSettle();
    final remaining =
        QueueSections.of(s.playback.state).all.map((song) => song.id);
    expect(remaining, isNot(contains(first.id)));
    expect(remaining, isNot(contains(second.id)));
    await _finish(tester, s);
  });

  testWidgets('the mouse back button goes back', (tester) async {
    Features.debugUse(Features.only({Feature.desktopInput}));
    var backs = 0;
    var forwards = 0;
    await tester.pumpWidget(DesktopInputHost(
        onBack: () => backs++,
        onForward: () => forwards++,
        child: const Directionality(
            textDirection: TextDirection.ltr, child: SizedBox.expand())));
    final mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse, buttons: kBackMouseButton);
    await mouse.addPointer(location: const Offset(10, 10));
    await mouse.down(const Offset(10, 10));
    await mouse.up();
    expect(backs, 1);
    await mouse.removePointer();
    final forwardMouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse, buttons: kForwardMouseButton);
    await forwardMouse.addPointer(location: const Offset(10, 10));
    addTearDown(forwardMouse.removePointer);
    await forwardMouse.down(const Offset(10, 10));
    await forwardMouse.up();
    expect(forwards, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
