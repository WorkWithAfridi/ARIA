part of '../../app/app.dart';

/// Runtime permissions on Android (channel `stillwave/permissions`).
class AppPermissions {
  const AppPermissions._();
  static const _channel = MethodChannel('stillwave/permissions');

  static bool get available =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// `granted`, `denied` or `notNeeded`; null when unknown (other platforms,
  /// or the channel is missing).
  static Future<String?> notificationStatus() async {
    if (!available) return null;
    try {
      return await _channel.invokeMethod<String>('notificationStatus');
    } catch (_) {
      return null;
    }
  }

  /// Shows the system prompt. True when notifications may be shown.
  static Future<bool> requestNotifications() async {
    if (!available) return false;
    try {
      return await _channel.invokeMethod<bool>('requestNotifications') ?? false;
    } catch (_) {
      return false;
    }
  }
}
