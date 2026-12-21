part of '../../app/app.dart';

/// Saves and opens library backup files through the system file picker.
/// Android (channel `stillwave/backup`) and Windows (native file dialogs on
/// `stillwave/windows`, files read and written here); elsewhere the backup page falls
/// back to copy and paste.
class BackupFiles {
  const BackupFiles._();
  static const _channel = MethodChannel('stillwave/backup');
  static const _desktop = MethodChannel('stillwave/windows');

  static bool get available =>
      Features.current.has(Feature.backupFiles) || _desktopFiles;
  static bool get _desktopFiles =>
      Features.current.has(Feature.desktopBackup);

  /// Asks where to save [text]. True once written, false if cancelled.
  static Future<bool> save(String name, String text) async {
    if (_desktopFiles) {
      final path = await _desktop
          .invokeMethod<String>('pickFile', {'save': true, 'name': name});
      if (path == null) return false;
      await io.File(path).writeAsString(text, flush: true);
      return true;
    }
    return await _channel
            .invokeMethod<String>('save', {'name': name, 'text': text}) ==
        'saved';
  }

  /// Lets the listener pick a backup file. Null if cancelled.
  static Future<String?> open() async {
    if (_desktopFiles) {
      final path =
          await _desktop.invokeMethod<String>('pickFile', {'save': false});
      return path == null ? null : io.File(path).readAsString();
    }
    return _channel.invokeMethod<String>('open');
  }
}
