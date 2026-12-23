import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('headroom respects boosts, manual trim and bypass', () {
    AudioEqualizerSettings settings(
            {bool enabled = true, bool auto = true, double preamp = -2}) =>
        AudioEqualizerSettings(
            enabled: enabled,
            bands: [8, 5, 0, -2, -3],
            preampDb: preamp,
            autoHeadroom: auto);
    // Automatic headroom follows the real response, which overlapping
    // low-band boosts push a little past the largest slider.
    expect(settings().effectivePreampDb, inInclusiveRange(-11.5, -8));
    expect(settings().volume,
        closeTo(pow(10, settings().effectivePreampDb / 20), .0001));
    expect(settings(preamp: -12).effectivePreampDb, -12);
    expect(settings(auto: false).effectivePreampDb, -2);
    expect(settings(enabled: false).volume, 1);
  });

  test('named curves are independent and invalid adjustments are ignored',
      () async {
    final vm = EqualizerViewModel();
    vm.adjustBand(0, 7.5);
    expect(vm.savePreset(' My sound '), isNull);
    vm.adjustBand(0, -3);
    vm.selectPreset('My sound');
    expect(vm.state.bands.first, 7.5);
    expect(vm.savePreset('my SOUND'), isNotNull);
    expect(vm.savePreset('Flat'), isNotNull);
    vm.adjustBand(-1, 2);
    vm.adjustBand(0, double.nan);
    expect(vm.state.bands.first, 7.5);
    vm.setPreamp(-99);
    expect(vm.state.preampDb, -12);
    vm.deletePreset('My sound');
    expect(vm.state.bands.first, 7.5);
    expect(vm.state.preset, 'Custom');
    expect(vm.state.savedPresets, isEmpty);
    await vm.close();
  });

  test('extended settings persist and legacy settings retain defaults',
      () async {
    SharedPreferences.setMockInitialValues({});
    final s = MusicSession(persist: false);
    s.equalizer.adjustBand(2, 3.5);
    s.equalizer.savePreset('Evening');
    s.equalizer.setPreamp(-4.5);
    s.equalizer.setAutoHeadroom(false);
    await s.save();
    final restored = MusicSession(persist: false);
    await restored.restore();
    expect(restored.equalizer.state.savedPresets['Evening'],
        [0, 0, 3.5, 0, 0, 0, 0, 0, 0, 0]);
    expect(restored.equalizer.state.preampDb, -4.5);
    expect(restored.equalizer.state.autoHeadroom, false);
    final legacy = EqualizerViewModel();
    legacy.restore({
      'eq': false,
      'preset': 'Bass',
      'bands': [8, 5, 0, -2, -3]
    });
    expect(legacy.state.enabled, false);
    expect(legacy.state.autoHeadroom, false);
    expect(legacy.state.preampDb, 0);
    legacy.restore({
      'bands': [double.nan],
      'preampDb': 'bad',
      'equalizerPresets': {
        'broken': [1]
      }
    });
    expect(legacy.state.savedPresets, isEmpty);
    // Five-band snapshots from before the 10-band EQ are spread over ten.
    expect(legacy.state.bands, EqualizerViewModel.presets['Bass']);
    expect(legacy.state.bands, hasLength(10));
    await legacy.close();
    await s.close();
    await restored.close();
  });

  test('native EQ coalesces updates, isolates failures and cancels on stop',
      () async {
    const methods = MethodChannel('stillwave/media3');
    const events = MethodChannel('stillwave/media3/events');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    var failEq = false;
    messenger.setMockMethodCallHandler(events, (_) async => null);
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call);
      if (call.method == 'equalizer') {
        if (failEq) throw PlatformException(code: 'unsupported');
        return 'active';
      }
      return null;
    });
    final engine = NativeMedia3AudioEngine();
    final statuses = <EqualizerProcessingStatus>[];
    final snapshots = <PlaybackSnapshot>[];
    final eqSub = engine.equalizerStatuses.listen(statuses.add);
    final playerSub = engine.snapshots.listen(snapshots.add);
    AudioEqualizerSettings settings(double gain) =>
        AudioEqualizerSettings(enabled: true, bands: [gain, 0, 0, 0, 0]);
    engine.updateEqualizer(settings(2));
    await Future<void>.delayed(const Duration(milliseconds: 70));
    expect(calls, isEmpty);
    await engine.play([
      AudioSourceCandidate(
          uri: Uri.parse('https://example.com/audio'),
          container: 'mp4',
          codec: 'aac',
          bitrate: 128000)
    ], generation: 1);
    expect((calls.single.arguments as Map)['equalizer']['bands'],
        [2.0, 0, 0, 0, 0]);
    engine.updateEqualizer(settings(3));
    engine.updateEqualizer(settings(6));
    await Future<void>.delayed(const Duration(milliseconds: 80));
    final updates = calls.where((call) => call.method == 'equalizer').toList();
    expect(updates, hasLength(1));
    expect((updates.single.arguments as Map)['bands'], [6.0, 0, 0, 0, 0]);
    expect(statuses.last, EqualizerProcessingStatus.active);
    failEq = true;
    engine.updateEqualizer(settings(4));
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(statuses.last, EqualizerProcessingStatus.unavailable);
    expect(snapshots.any((snapshot) => snapshot.status == PlaybackStatus.error),
        false);
    expect(calls.where((call) => call.method == 'play'), hasLength(1));
    engine.updateEqualizer(settings(5));
    await engine.stop();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(calls.where((call) => call.method == 'equalizer'), hasLength(2));
    await eqSub.cancel();
    await playerSub.cancel();
    await engine.dispose();
    messenger.setMockMethodCallHandler(methods, null);
    messenger.setMockMethodCallHandler(events, null);
  });

  testWidgets('EQ remains usable on a small screen with large text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = MusicSession(persist: false);
    await tester.pumpWidget(MaterialApp(
        theme: stillwaveTheme(Brightness.dark),
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!),
        home: EqualizerPage(s: s)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(find.text('Save as…'), 250,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('Save as…'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save as…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Night listening');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(s.equalizer.state.savedPresets, contains('Night listening'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
    await tester.pump();
  });

  testWidgets('player toolbar exposes EQ and keeps queue in overflow',
      (tester) async {
    final s = MusicSession(persist: false);
    await tester.pumpWidget(MaterialApp(
        theme: stillwaveTheme(Brightness.dark), home: NowPlaying(s: s)));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Equalizer'), findsOneWidget);
    expect(find.byTooltip('Open queue'), findsNothing);
    await tester.tap(find.byTooltip('Player options'));
    await tester.pumpAndSettle();
    expect(find.text('Queue'), findsOneWidget);
    expect(find.text('Full-screen lyrics'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
    await tester.pump(const Duration(seconds: 15));
  });
}
