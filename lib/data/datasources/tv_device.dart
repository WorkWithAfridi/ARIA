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
  factory TvDeviceSignals.fromMap(Map<Object?, Object?> map) => TvDeviceSignals(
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
      return map == null
          ? const TvDeviceSignals()
          : TvDeviceSignals.fromMap(map);
    } catch (_) {
      return const TvDeviceSignals();
    }
  }

  /// Whether this device reported low RAM: the TV build keeps fewer decoded
  /// images (docs/TV.md T5).
  static bool lowRamDevice = false;
}

/// The other `aria/tv` calls (docs/TV.md §5.7–§5.8). Each fails quietly: a
/// platform without them simply has no voice search or screen hold.
abstract final class TvPlatform {
  static const _channel = MethodChannel('aria/tv');

  /// The spoken query, or null when cancelled or unavailable.
  static Future<String?> voiceSearch() async {
    try {
      return await _channel.invokeMethod<String>('voiceSearch');
    } catch (_) {
      return null;
    }
  }

  /// Holds the screen on while the ambient player shows.
  static Future<void> keepScreenOn(bool on) async {
    try {
      await _channel.invokeMethod<void>('keepScreenOn', on);
    } catch (_) {}
  }
}
