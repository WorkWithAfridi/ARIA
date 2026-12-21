import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

Future<MusicSession> _pump(WidgetTester tester, Size size, Widget Function(MusicSession) page,
    {Set<Feature> features = const {Feature.desktopLayouts}}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  Features.debugUse(Features.only(features));
  final s = MusicSession(persist: false);
  await tester.pumpWidget(SessionScope(
      session: s,
      child: MaterialApp(
          theme: stillwaveTheme(Brightness.dark), home: page(s))));
  await tester.pump(const Duration(milliseconds: 200));
  return s;
}

Future<void> _finish(WidgetTester tester, MusicSession s) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 13));
  s.dispose();
}

void main() {
  tearDown(() => Features.debugUse(null));

  testWidgets('settings: a wide window shows one group at a time',
      (tester) async {
    final s = await _pump(tester, const Size(1300, 900), (s) => SettingsPage(s: s));
    expect(find.byKey(const ValueKey('settings-groups')), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Offline mode'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('settings-group-Downloads & connection')));
    await tester.pumpAndSettle();
    expect(find.text('Offline mode'), findsOneWidget);
    expect(find.text('Appearance'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('settings-group-Make it yours')));
    await tester.pumpAndSettle();
    expect(find.text('Replay introduction'), findsOneWidget);
    await _finish(tester, s);
  });

  testWidgets('settings: narrow windows and phones keep the one list',
      (tester) async {
    var s = await _pump(tester, const Size(700, 900), (s) => SettingsPage(s: s));
    expect(find.byKey(const ValueKey('settings-groups')), findsNothing);
    expect(find.text('Appearance'), findsOneWidget);
    await _finish(tester, s);

    s = await _pump(tester, const Size(1300, 900), (s) => SettingsPage(s: s),
        features: const {});
    expect(find.byKey(const ValueKey('settings-groups')), findsNothing);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Offline mode'), findsOneWidget);
    await _finish(tester, s);
  });

  testWidgets('song lists become a table on a wide window', (tester) async {
    final s = await _pump(
        tester,
        const Size(1300, 1200),
        (s) => CollectionPage(
            s: s,
            title: 'Mix',
            items: s.knownTracks.take(5).toList(),
            kind: 'Album'));
    expect(find.byType(TrackTableHeader), findsOneWidget);
    expect(find.text('Album'), findsWidgets);
    expect(find.text('Time'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^\d+:\d\d$')), findsWidgets);
    await _finish(tester, s);
  });

  testWidgets('narrow windows and phones keep the two-line rows',
      (tester) async {
    var s = await _pump(
        tester,
        const Size(800, 1200),
        (s) => CollectionPage(
            s: s,
            title: 'Mix',
            items: s.knownTracks.take(5).toList(),
            kind: 'Album'));
    expect(find.byType(TrackTableHeader), findsNothing);
    await _finish(tester, s);
    s = await _pump(
        tester,
        const Size(1300, 1200),
        (s) => CollectionPage(
            s: s,
            title: 'Mix',
            items: s.knownTracks.take(5).toList(),
            kind: 'Album'),
        features: const {});
    expect(find.byType(TrackTableHeader), findsNothing);
    await _finish(tester, s);
  });
}
