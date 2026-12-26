import 'package:flutter_test/flutter_test.dart';
import 'package:aria/data/datasources/tv_device.dart';

/// docs/TV.md D1: what counts as a TV device.
void main() {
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
}
