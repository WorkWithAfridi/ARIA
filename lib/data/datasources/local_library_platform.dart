part of '../../app/app.dart';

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
    return AudioTagReader.read(source);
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
