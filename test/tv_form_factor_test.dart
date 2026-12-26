import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aria/data/datasources/tv_device.dart';
import 'package:aria/main.dart';

/// docs/TV.md D1: what counts as a TV device, and which shell shows.
void main() {
  tearDown(() => Features.debugUse(null));

  group('TvDeviceSignals.isTv', () {
    test('a phone is not a TV', () {
      expect(const TvDeviceSignals().isTv, isFalse);
      expect(
          TvDeviceSignals.fromMap(const {
            'televisionMode': false,
            'leanback': false,
            'touchscreen': true,
          }).isTv,
          isFalse);
    });

    test('the TV UI mode, leanback, or no touchscreen each mean a TV', () {
      expect(TvDeviceSignals.fromMap(const {'televisionMode': true}).isTv,
          isTrue);
      expect(TvDeviceSignals.fromMap(const {'leanback': true}).isTv, isTrue);
      // Cheap boxes that report neither still have no touchscreen.
      expect(TvDeviceSignals.fromMap(const {'touchscreen': false}).isTv,
          isTrue);
    });

    test('missing keys keep the handset defaults', () {
      final signals = TvDeviceSignals.fromMap(const {});
      expect(signals.isTv, isFalse);
      expect(signals.lowRam, isFalse);
    });
  });

  group('showsTvShell', () {
    const landscape = Size(960, 540), portrait = Size(540, 960);

    bool shows(
            {bool tvInterface = true,
            FormFactor formFactor = FormFactor.tv,
            InterfaceMode mode = InterfaceMode.automatic,
            Size size = landscape}) =>
        showsTvShell(
            tvInterface: tvInterface,
            formFactor: formFactor,
            mode: mode,
            size: size);

    test('Automatic follows the device', () {
      expect(shows(), isTrue);
      expect(shows(formFactor: FormFactor.handset), isFalse);
    });

    test('the setting overrides the device', () {
      expect(shows(formFactor: FormFactor.handset, mode: InterfaceMode.tv),
          isTrue);
      expect(shows(mode: InterfaceMode.phone), isFalse);
    });

    test('portrait always gets the phone shell', () {
      for (final mode in InterfaceMode.values) {
        expect(shows(mode: mode, size: portrait), isFalse, reason: mode.name);
      }
      expect(shows(size: const Size(800, 800)), isFalse, reason: 'square');
    });

    test('nothing shows it without the feature', () {
      for (final mode in InterfaceMode.values) {
        expect(shows(tvInterface: false, mode: mode), isFalse,
            reason: mode.name);
      }
    });
  });

  group('Interface setting', () {
    test('persists by name and defaults to Automatic', () {
      final preferences = PreferencesViewModel();
      expect(preferences.state.interfaceMode, InterfaceMode.automatic);
      preferences.restore({'interfaceMode': 'tv'});
      expect(preferences.state.interfaceMode, InterfaceMode.tv);
      preferences.close();
      // An unknown value from a newer build keeps the default.
      final fresh = PreferencesViewModel()
        ..restore({'interfaceMode': 'watch'});
      expect(fresh.state.interfaceMode, InterfaceMode.automatic);
      fresh.close();
    });

    testWidgets('TvLayout.scope answers below the root', (tester) async {
      Features.debugUse(Features.only(const {Feature.tvInterface},
          formFactor: FormFactor.tv));
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      bool? seen;
      Widget app(InterfaceMode mode) => MaterialApp(
          builder: (context, child) =>
              TvLayout.scope(context: context, mode: mode, child: child!),
          home: Builder(builder: (context) {
            seen = TvLayout.of(context);
            return const SizedBox();
          }));
      await tester.pumpWidget(app(InterfaceMode.automatic));
      expect(seen, isTrue);
      await tester.pumpWidget(app(InterfaceMode.phone));
      expect(seen, isFalse);
    });
  });
}
