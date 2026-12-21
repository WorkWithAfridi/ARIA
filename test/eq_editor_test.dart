import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

import 'screen_audit_test.dart' show captureUi;

const _rich = {
  Feature.parametricEq,
  Feature.headphoneCorrection,
  Feature.equalizer,
};

Future<MusicSession> _pump(WidgetTester tester, Size size, Set<Feature> features,
    {GlobalKey? key}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  Features.debugUse(Features.only(features));
  final s = MusicSession(persist: false);
  await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: SessionScope(
          session: s,
          child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: stillwaveTheme(Brightness.dark),
              home: EqualizerPage(s: s)))));
  await tester.pump(const Duration(seconds: 2));
  return s;
}

Future<void> _finish(WidgetTester tester, MusicSession s) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 13));
  s.dispose();
}

void main() {
  tearDown(() => Features.debugUse(null));

  testWidgets('without the flag the screen is the ten-band equalizer',
      (tester) async {
    final s = await _pump(tester, const Size(420, 900), {Feature.equalizer});
    expect(find.text('Detailed'), findsOneWidget);
    expect(find.byType(EqCurveView), findsNothing);
    expect(find.text('Parametric'), findsNothing);
    await _finish(tester, s);
  });

  testWidgets('parametric mode edits the curve by dragging and keys',
      (tester) async {
    final key = GlobalKey();
    final s = await _pump(tester, const Size(1000, 1400), _rich, key: key);
    expect(find.byType(EqCurveView), findsOneWidget);
    await tester.ensureVisible(find.text('Parametric'));
    await tester.pump();
    await tester.tap(find.text('Parametric'));
    await tester.pump();
    expect(s.equalizer.state.mode, EqMode.parametric);
    await tester.ensureVisible(find.text('Add filter'));
    await tester.pump();
    await tester.tap(find.text('Add filter'));
    await tester.pump();
    expect(s.equalizer.state.parametric, hasLength(1));
    await tester.scrollUntilVisible(find.byType(EqCurveView), -300,
        scrollable: find.byType(Scrollable).first);
    await tester.pump();
    final curve = tester.getRect(find
        .descendant(
            of: find.byType(EqCurveView), matching: find.byType(CustomPaint))
        .first);
    // The node sits at 1 kHz, 0 dB: halfway up, on a 20 Hz-20 kHz log axis.
    final node = Offset(
        curve.left + curve.width * log(1000 / 20) / log(1000), curve.top + 84);
    await tester.tapAt(node);
    // The double-tap recognizer holds the arena until its timeout.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(s.equalizer.state.parametric.single.gainDb, .5);
    final gesture = await tester.startGesture(node);
    await gesture.moveBy(const Offset(0, -40));
    await gesture.up();
    await tester.pump();
    expect(s.equalizer.state.parametric.single.gainDb, greaterThan(2));
    s.equalizer.setBass(4);
    await tester.pump();
    expect(tester.takeException(), isNull);
    if (const bool.fromEnvironment('CAPTURE_UI')) {
      await captureUi(tester, key, 'eq-parametric-1000', true);
    }
    await _finish(tester, s);
  });

  testWidgets('31 bands and tone controls lay out on a phone', (tester) async {
    final key = GlobalKey();
    final s = await _pump(tester, const Size(390, 844), _rich, key: key);
    await tester.ensureVisible(find.text('31 bands'));
    await tester.pump();
    await tester.tap(find.text('31 bands'));
    await tester.pump();
    expect(s.equalizer.state.mode, EqMode.graphic31);
    await tester.scrollUntilVisible(find.text('Headphone correction'), 300,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Headphone correction'), findsOneWidget);
    expect(tester.takeException(), isNull);
    if (const bool.fromEnvironment('CAPTURE_UI')) {
      await captureUi(tester, key, 'eq-31-phone', true);
    }
    await _finish(tester, s);
  });
}
