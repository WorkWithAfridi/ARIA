import 'dart:async';

import 'package:aria/data/datasources/preferences_stores.dart';
import 'package:aria/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Port implements EmbedPort {
  final _in = StreamController<Object?>.broadcast(sync: true);
  final sent = <Map<String, Object?>>[];

  @override
  Stream<Object?> get messages => _in.stream;
  @override
  void send(Map<String, Object?> message) => sent.add(message);

  void receive(Map<String, Object?> message) => _in.add({'aria': 1, ...message});
  Iterable<Map<String, Object?>> of(String type) =>
      sent.where((m) => m['type'] == type);
}

Future<(MusicSession, _Port)> _pump(WidgetTester tester,
    {Size size = const Size(1280, 800)}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  Features.debugUse(
      Features.resolve(TargetPlatform.windows, isWeb: true, preview: false));
  addTearDown(() => Features.debugUse(null));
  final session =
      MusicSession(persist: false, introStore: const EmbedIntroStore());
  final port = _Port();
  await tester.pumpWidget(AriaApp(session: session, embed: port));
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  return (session, port);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _mini(WidgetTester tester, _Port port,
    {Size size = const Size(360, 72), double textScale = 1}) async {
  port.receive({'type': 'mode', 'mode': 'mini'});
  tester.view.physicalSize = size;
  await tester.pump();
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _end(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 13));
}

void main() {
  group('protocol', () {
    test('keeps only real origins', () {
      expect(
          parseEmbedOrigins('https://a.app, http://localhost:5173,'
              'https://b.app/path,*,null,ftp://c,'),
          {'https://a.app', 'http://localhost:5173', 'https://b.app'});
      expect(parseEmbedOrigins(''), isEmpty);
    });

    test('ignores anything that is not its own', () {
      for (final data in [
        null,
        'mode',
        {'type': 'pause'},
        {'aria': 2, 'type': 'pause'},
        {'aria': 1, 'type': 'mode', 'mode': 'huge'},
        {'aria': 1, 'type': 'play'},
      ]) {
        expect(EmbedCommand.tryParse(data), isNull, reason: '$data');
      }
      // The browser hands every number over as a double.
      expect(EmbedCommand.tryParse({'aria': 1.0, 'type': 'pause'}),
          isA<EmbedPauseCommand>());
    });
  });

  testWidgets('tells the page when the rail is in view', (tester) async {
    final (_, port) = await _pump(tester);
    List<Object?> shown() => [for (final m in port.of('rail')) m['shown']];
    expect(shown(), [true]);
    // Another page has its own rail, so nothing changes for the page.
    await tester.tap(find.byKey(const ValueKey('rail-settings')));
    await _settle(tester);
    expect(shown(), [true]);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    navigator.pop();
    await _settle(tester);
    expect(shown(), [true]);
    await tester.tap(find.byKey(const ValueKey('rail-player')));
    await _settle(tester);
    expect(shown(), [true, false]);
    navigator.pop();
    await _settle(tester);
    expect(shown(), [true, false, true]);
    await _end(tester);
  });

  testWidgets('opens without onboarding and reports state on change only',
      (tester) async {
    final (session, port) = await _pump(tester);
    expect(find.byType(IntroFlow), findsNothing);
    expect(find.byType(Shell), findsOneWidget);
    expect(port.sent.first['type'], 'ready');
    expect(port.sent.first, contains('version'));
    expect(port.of('state').single, {
      'aria': 1,
      'type': 'state',
      'hasTrack': true,
      'playing': false,
      'title': session.current.title,
      'artist': session.current.artist,
    });
    session.toggle();
    await tester.pump(const Duration(seconds: 3));
    expect(port.of('state').length, 2, reason: 'ticks are not sent');
    expect(port.of('state').last['playing'], isTrue);
    port.receive({'type': 'pause'});
    await tester.pump();
    expect(session.playing, isFalse);
    port.receive({'type': 'pause'});
    await tester.pump();
    expect(session.playing, isFalse, reason: 'pause never starts music');
    await _end(tester);
  });

  testWidgets('the mode decides the layout, and full returns to the same place',
      (tester) async {
    final (session, port) = await _pump(tester);
    session.selectTab(NavigationViewModel.library);
    await tester.pump(const Duration(seconds: 1));
    final shell = tester.element(find.byType(Shell));

    // A small window alone is not the mini player.
    tester.view.physicalSize = const Size(360, 72);
    await tester.pump();
    expect(find.byType(EmbedMiniPlayer), findsNothing);
    expect(tester.takeException(), isNull);

    await _mini(tester, port);
    expect(find.byType(EmbedMiniPlayer), findsOneWidget);
    expect(find.byType(Shell), findsNothing, reason: 'offstage');
    expect(tester.getSize(find.byType(EmbedMiniPlayer)), const Size(360, 72));
    expect(tester.takeException(), isNull);

    port.receive({'type': 'mode', 'mode': 'full'});
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(EmbedMiniPlayer), findsNothing);
    expect(tester.element(find.byType(Shell)), same(shell));
    expect(session.tab, NavigationViewModel.library);
    await _end(tester);
  });

  for (final size in const [Size(320, 72), Size(360, 72), Size(800, 72)]) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets('mini player fits ${size.width} at ${scale}x and is labelled',
          (tester) async {
        final semantics = tester.ensureSemantics();
        final (session, port) = await _pump(tester);
        await _mini(tester, port, size: size, textScale: scale);
        expect(tester.takeException(), isNull);
        final buttons = [
          'Previous song',
          'Play',
          'Next song',
          'Open ARIA',
          'Close player',
        ];
        for (final label in buttons) {
          final button = find.bySemanticsLabel(label);
          expect(button, findsOneWidget, reason: label);
          final box = tester.getRect(button);
          expect(box.width >= 24 && box.height >= 24, isTrue, reason: label);
          expect((Offset.zero & size).contains(box.center), isTrue);
        }
        expect(find.bySemanticsLabel(RegExp('Install')), findsNothing);

        final first = session.current.id;
        await tester.tap(find.bySemanticsLabel('Next song'));
        await tester.pump(const Duration(milliseconds: 400));
        expect(session.current.id, isNot(first));
        if (!session.playing) {
          await tester.tap(find.bySemanticsLabel('Play'));
          await tester.pump(const Duration(milliseconds: 400));
        }
        expect(session.playing, isTrue);
        await tester.tap(find.bySemanticsLabel('Open ARIA'));
        expect(port.sent.last['type'], 'open');
        await tester.tap(find.bySemanticsLabel('Close player'));
        await tester.pump();
        expect(port.of('close').length, 1);
        expect(session.playing, isFalse, reason: 'close pauses');
        semantics.dispose();
        await _end(tester);
      });
    }
  }

  testWidgets('the page theme never changes the saved one', (tester) async {
    final (session, port) = await _pump(tester);
    final saved = session.theme;
    Brightness brightness() =>
        Theme.of(tester.element(find.byType(Shell))).brightness;
    for (final (name, value) in [
      ('light', Brightness.light),
      ('dark', Brightness.dark),
    ]) {
      port.receive({'type': 'appearance', 'theme': name, 'reducedMotion': true});
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(brightness(), value);
      expect(
          MediaQuery.disableAnimationsOf(tester.element(find.byType(Shell))),
          isTrue);
    }
    expect(session.theme, saved);
    await _end(tester);
  });

  testWidgets('hands search and the last Escape back to the page',
      (tester) async {
    final (session, port) = await _pump(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(port.of('shortcut').single['key'], 'search');

    openSettings(tester.element(find.byType(Shell)), session);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(SettingsPage), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(port.of('shortcut').length, 1, reason: 'Escape closed Settings');
    expect(find.byType(SettingsPage), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(port.of('shortcut').last['key'], 'escape');
    await _end(tester);
  });

  testWidgets('without an embedding page nothing is added', (tester) async {
    SharedPreferences.setMockInitialValues({'welcomed': true, 'whats_new_version': 99});
    await tester.pumpWidget(AriaApp(session: MusicSession(persist: false)));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(EmbedFrame), findsNothing);
    await _end(tester);
  });
}
