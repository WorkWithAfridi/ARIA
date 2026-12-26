// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aria/main.dart';

void main() {
  testWidgets('application keyboard shortcuts and focus activation',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'welcomed': true,
      'intro_version': 2,
      'whats_new_version': IntroViewModel.whatsNewVersion
    });
    await tester.pumpWidget(const AriaApp());
    await tester.pumpAndSettle();
    final s = tester.widget<MiniPlayer>(find.byType(MiniPlayer)).s;
    expect(s.playing, false);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(s.playing, true);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(s.current, songs[1]);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    expect(FocusManager.instance.primaryFocus, isNotNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });
  for (final size in [const Size(320, 568), const Size(1200, 800)])
    testWidgets('large text layout $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final s = MusicSession(persist: false);
      for (final page in [
        Shell(state: s),
        CollectionPage(s: s, title: 'Albums', items: songs),
        CollectionPage(
            s: s,
            title: 'Glass Tides',
            items: albums.first.tracks,
            kind: 'Album'),
        NowPlaying(s: s),
        EqualizerPage(s: s)
      ]) {
        await tester.pumpWidget(MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ariaTheme(Brightness.light),
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.6)),
                child: child!),
            home: page));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull,
            reason: page.runtimeType.toString());
        await tester.pumpWidget(const SizedBox());
      }
      s.dispose();
    });
}
