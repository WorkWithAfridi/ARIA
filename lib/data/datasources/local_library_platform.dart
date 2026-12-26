part of '../../app/app.dart';

/// The music files on this device (channel `aria/library`, Android
/// MediaStore). docs/AUDIO_HIFI.md H4a.
abstract interface class LocalLibrarySource {
  /// True when the app may read audio files. Never prompts.
  Future<bool> hasAccess();

  /// Shows the system prompt. True when access was given.
  Future<bool> requestAccess();

  /// Every music file MediaStore knows, newest first.
  Future<List<Song>> scan();

  /// Covers for albums, `{album id: a track's URI}` in, `{album id: artwork
  /// URL}` out. Albums without art are left out.
  Future<Map<String, String>> artwork(Map<String, String> albums);
}

class MethodChannelLocalLibrary implements LocalLibrarySource {
  const MethodChannelLocalLibrary();
  static const _channel = MethodChannel('aria/library');

  @override
  Future<bool> hasAccess() async {
    try {
      return await _channel.invokeMethod<String>('status') == 'granted';
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<bool> requestAccess() async {
    try {
      return await _channel.invokeMethod<bool>('request') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<Map<String, String>> artwork(Map<String, String> albums) async {
    if (albums.isEmpty) return const {};
    final found = await _channel
        .invokeMapMethod<String, String>('artwork', {'albums': albums});
    return found ?? const {};
  }

  @override
  Future<List<Song>> scan() async {
    final rows = await _channel.invokeListMethod<Object?>('scan') ?? const [];
    return [
      for (final row in rows)
        if (row is Map) Song.fromLocalRow(row),
    ].whereType<Song>().toList();
  }
}
