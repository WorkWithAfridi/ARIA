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

  /// What [song]'s file says about itself: ReplayGain, and the bit depth and
  /// rate MediaStore leaves out before Android 14. Null when unreadable.
  Future<AudioTags?> tags(Song song);
}

/// A MediaStore file read in parts over `aria/library`.
class _ContentByteSource implements AudioByteSource {
  _ContentByteSource(this.uri);
  final String uri;
  @override
  int? length;

  @override
  Future<Uint8List> read(int offset, int count) async {
    final reply = await MethodChannelLocalLibrary._channel
        .invokeMapMethod<String, Object?>(
            'read', {'uri': uri, 'offset': offset, 'count': count});
    final size = reply?['length'];
    if (size is int) length = size;
    final bytes = reply?['bytes'];
    return bytes is Uint8List ? bytes : Uint8List(0);
  }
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
  Future<AudioTags?> tags(Song song) async {
    final uri = song.localUri;
    if (uri == null) return null;
    final source = _ContentByteSource(uri);
    // The first read learns the length, which MP3 and FLAC bitrates use.
    await source.read(0, 0);
    return AudioTags.read(source);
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
