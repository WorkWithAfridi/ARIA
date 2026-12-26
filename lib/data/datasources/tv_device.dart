import 'package:flutter/services.dart';

/// What Android reports about the device over `aria/tv` (docs/TV.md §5.8).
class TvDeviceSignals {
  const TvDeviceSignals({
    this.televisionMode = false,
    this.leanback = false,
    this.touchscreen = true,
    this.lowRam = false,
  });

  /// From a `deviceSignals` reply; missing keys keep the handset defaults.
  factory TvDeviceSignals.fromMap(Map<Object?, Object?> map) =>
      TvDeviceSignals(
        televisionMode: map['televisionMode'] == true,
        leanback: map['leanback'] == true,
        touchscreen: map['touchscreen'] != false,
        lowRam: map['lowRam'] == true,
      );

  final bool televisionMode;
  final bool leanback;
  final bool touchscreen;
  final bool lowRam;

  /// A TV UI mode, the leanback feature, or no touchscreen at all (cheap
  /// boxes report neither of the first two) (docs/TV.md D1).
  bool get isTv => televisionMode || leanback || !touchscreen;

  static const _channel = MethodChannel('aria/tv');

  /// Asks the platform once. Any failure, including a platform without the
  /// channel, reads as a handset.
  static Future<TvDeviceSignals> read() async {
    try {
      final map = await _channel
          .invokeMapMethod<Object?, Object?>('deviceSignals')
          .timeout(const Duration(seconds: 2));
      return map == null ? const TvDeviceSignals() : TvDeviceSignals.fromMap(map);
    } catch (_) {
      return const TvDeviceSignals();
    }
  }
}
