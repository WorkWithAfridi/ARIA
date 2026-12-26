part of '../../app/app.dart';

/// Translates typed download requests to the existing native and desktop protocol.
class ChannelDownloadsGateway implements DownloadsGateway {
  ChannelDownloadsGateway(this._channel) {
    _channel.onProgress((event) {
      final id = event['id'];
      final amount = event['progress'];
      if (id is String && amount is num) {
        _progress.add((
          id: id,
          progress: amount.toDouble(),
          stage: event['stage'] as String? ?? 'downloading',
        ));
      }
    });
  }

  final DownloadsChannel _channel;
  final _progress =
      StreamController<TrackDownloadProgress>.broadcast(sync: true);

  @override
  Stream<TrackDownloadProgress> get progress => _progress.stream;

  @override
  Future<String?> download(
    Song song,
    AudioSourceCandidate source, {
    required bool wifiOnly,
    required DownloadFormat format,
    required String mp3Bitrate,
    String? folder,
  }) async {
    try {
      return await _channel.invokeMethod<String>('download', {
        'id': song.id,
        'url': source.uri.toString(),
        'headers': source.headers,
        'title': song.title,
        'artist': song.artist,
        'album': song.album,
        'container': source.container,
        'duration': song.duration,
        'wifiOnly': wifiOnly,
        'format': format.name,
        'mp3Bitrate': mp3Bitrate,
        if (folder != null) 'folder': folder,
      });
    } on PlatformException catch (error) {
      throw DownloadFailure(error.message);
    }
  }

  @override
  Future<void> cancel(String id) =>
      _channel.invokeMethod<void>('cancel', {'id': id});

  @override
  Future<bool> exists(String uri) async =>
      await _channel.invokeMethod<bool>('exists', {'uri': uri}) == true;

  @override
  Future<String?> locate(String uri) async {
    if (await exists(uri)) return uri;
    try {
      // Only a platform that moves files (iOS) answers this.
      return await _channel.invokeMethod<String>('locate', {'uri': uri});
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<String?> defaultFolder() async {
    try {
      return await _channel.invokeMethod<String>('defaultFolder');
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<String?> chooseFolder() async {
    try {
      final path = await _channel.invokeMethod<String>('chooseFolder');
      return path == null || path.trim().isEmpty ? null : path;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<Map<String, String>> recovered() async {
    try {
      final found = await _channel.invokeMethod<Map>('recovered');
      return {
        for (final entry in (found ?? const {}).entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String
      };
    } on MissingPluginException {
      return const {};
    }
  }

  @override
  Future<bool> delete(String uri) async =>
      await _channel.invokeMethod<bool>('delete', {'uri': uri}) == true;

  @override
  Future<int?> size(String uri) =>
      _channel.invokeMethod<int>('size', {'uri': uri});

  @override
  Future<void> share(String uri) =>
      _channel.invokeMethod<void>('share', {'uri': uri});
}
