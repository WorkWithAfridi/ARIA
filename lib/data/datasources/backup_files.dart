part of '../../app/app.dart';

/// Saves and opens library backup files through the system file picker.
/// Android only (channel `stillwave/backup`); elsewhere the backup page falls
/// back to copy and paste.
class BackupFiles {
  const BackupFiles._();
  static const _channel = MethodChannel('stillwave/backup');

  static bool get available =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Asks where to save [text]. True once written, false if cancelled.
  static Future<bool> save(String name, String text) async =>
      await _channel.invokeMethod<String>('save', {'name': name, 'text': text}) ==
      'saved';

  /// Lets the listener pick a backup file. Null if cancelled.
  static Future<String?> open() => _channel.invokeMethod<String>('open');
}
