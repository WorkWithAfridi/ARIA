part of '../../app/app.dart';

// Providers that play the same YouTube Music song by its video id through
// different code (docs/PROVIDERS.md §2.1). A second engine helps when one
// library falls behind a YouTube change; it cannot help when YouTube blocks
// the address, which only a self-hosted instance (Piped, Invidious) can.

/// InnerTubeX in the shared Kotlin core: the primary provider.
class InnerTubeProvider implements StreamProvider {
  InnerTubeProvider(this.repository);
  final YoutubeMusicRepository repository;
  @override
  String get id => 'innertubex';
  @override
  String get label => 'YouTube Music';
  @override
  ProviderKind get kind => ProviderKind.youtube;
  @override
  bool get available => CatalogPlatform.available;
  @override
  bool handles(Song song) => song.videoId != null;
  @override
  Future<List<AudioSourceCandidate>> resolve(Song song,
          {List<AudioSourceCandidate> failed = const [],
          bool fresh = false,
          bool allowUnsure = false}) =>
      repository.resolveWithCore(song, failed);
}

/// NewPipeExtractor in the same core (JVM and Android only): an independent
/// signature and n-parameter implementation.
class NewPipeProvider implements StreamProvider {
  NewPipeProvider(this.repository);
  final YoutubeMusicRepository repository;
  @override
  String get id => 'newpipe';
  @override
  String get label => 'NewPipe';
  @override
  ProviderKind get kind => ProviderKind.youtube;
  @override
  bool get available =>
      CatalogPlatform.available && Features.current.has(Feature.newPipeEngine);
  @override
  bool handles(Song song) => song.videoId != null;
  @override
  Future<List<AudioSourceCandidate>> resolve(Song song,
          {List<AudioSourceCandidate> failed = const [],
          bool fresh = false,
          bool allowUnsure = false}) =>
      repository.resolveWithCore(song, failed, engine: 'newpipe');
}

/// youtube_explode_dart in Dart: always there, the last in-process fallback.
class BuiltInYoutubeProvider implements StreamProvider {
  BuiltInYoutubeProvider(this.repository);
  final YoutubeMusicRepository repository;
  @override
  String get id => 'explode';
  @override
  String get label => 'Built-in';
  @override
  ProviderKind get kind => ProviderKind.youtube;
  /// It reads YouTube's own pages, which a browser may not.
  @override
  bool get available => !Features.current.has(Feature.webCore);
  @override
  bool handles(Song song) => song.videoId != null;
  @override
  Future<List<AudioSourceCandidate>> resolve(Song song,
          {List<AudioSourceCandidate> failed = const [],
          bool fresh = false,
          bool allowUnsure = false}) =>
      repository.resolveBuiltIn(song, failed);
}

/// Shared HTTP for providers: a JSON GET with a timeout, readable failures
/// and no URL in any message.
class ProviderHttp {
  ProviderHttp([http.Client? client]) : client = client ?? http.Client();
  final http.Client client;
  static const userAgent = 'ARIA music player';

  Future<Object?> getJson(Uri uri,
      {Map<String, String> headers = const {},
      Duration timeout = const Duration(seconds: 8)}) async {
    final http.Response response;
    try {
      response = await client.get(uri, headers: {
        'Accept': 'application/json',
        'User-Agent': userAgent,
        ...headers,
      }).timeout(timeout);
    } on TimeoutException {
      throw ProviderFailure('${uri.host} did not answer in time.');
    } catch (_) {
      throw ProviderFailure('Couldn’t reach ${uri.host}.');
    }
    return decode(response, uri.host);
  }

  /// True when [uri] answers 200, whatever the body.
  Future<bool> ping(Uri uri) async {
    try {
      final response = await client.get(uri, headers: {
        'User-Agent': userAgent
      }).timeout(const Duration(seconds: 8));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Object? decode(http.Response response, String host) {
    final status = response.statusCode;
    if (status == 401 || status == 403) {
      throw ProviderFailure('$host refused the request ($status).',
          forbidden: true);
    }
    if (status == 404) return null;
    if (status < 200 || status >= 300) {
      throw ProviderFailure('$host answered $status.');
    }
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw ProviderFailure('$host sent something that isn’t JSON.');
    }
  }
}

/// Reads an instance address typed by the listener: adds https:// when no
/// scheme is given and drops a trailing slash. Null when it is not a URL.
Uri? parseInstanceUrl(String text) {
  var value = text.trim();
  if (value.isEmpty) return null;
  if (!value.contains('://')) value = 'https://$value';
  final uri = Uri.tryParse(value);
  if (uri == null ||
      !(uri.scheme == 'https' || uri.scheme == 'http') ||
      uri.host.isEmpty) return null;
  final path = uri.path.endsWith('/')
      ? uri.path.substring(0, uri.path.length - 1)
      : uri.path;
  return uri.replace(path: path, query: null, fragment: null);
}

int _intOf(Object? value) => switch (value) {
      int v => v,
      num v => v.round(),
      String v => int.tryParse(v) ?? 0,
      _ => 0,
    };

/// A Piped instance the listener runs (docs/PROVIDERS.md §2.1): its API
/// resolves the stream and its proxy serves it, so it also gets around an
/// address YouTube blocked.
class PipedProvider implements ConfigurableStreamProvider {
  PipedProvider({http.Client? client}) : _http = ProviderHttp(client);
  final ProviderHttp _http;
  Uri? _api;
  @override
  String get id => 'piped';
  @override
  String get label => 'Piped';
  @override
  ProviderKind get kind => ProviderKind.youtube;
  @override
  bool get available =>
      Features.current.has(Feature.pipedSource) && _api != null;
  @override
  bool get configured => _api != null;
  @override
  List<ProviderField> get fields => const [
        ProviderField('url', 'API address',
            hint: 'https://pipedapi.example.com'),
      ];
  @override
  void configure(Map<String, String> values) =>
      _api = parseInstanceUrl(values['url'] ?? '');
  @override
  bool handles(Song song) => song.videoId != null;

  @override
  Future<void> check() async {
    final api = _api;
    if (api == null) throw const ProviderFailure('Add the API address first.');
    if (await _http.ping(api.replace(path: '${api.path}/healthcheck'))) {
      return;
    }
    // Older instances have no health check; the trending list answers.
    final trending = await _http.getJson(api.replace(
        path: '${api.path}/trending', queryParameters: {'region': 'US'}));
    if (trending is! List) {
      throw const ProviderFailure('That address isn’t a Piped API.');
    }
  }

  @override
  Future<List<AudioSourceCandidate>> resolve(Song song,
      {List<AudioSourceCandidate> failed = const [],
      bool fresh = false,
      bool allowUnsure = false}) async {
    final api = _api, videoId = song.videoId;
    if (api == null || videoId == null) return const [];
    final data =
        await _http.getJson(api.replace(path: '${api.path}/streams/$videoId'));
    if (data is! Map) return const [];
    final error = data['error'];
    if (error is String && error.isNotEmpty) {
      throw ProviderFailure('Piped couldn’t play this song.');
    }
    final streams = [
      for (final row in (data['audioStreams'] as List? ?? const []))
        if (row is Map && row['url'] is String)
          AudioSourceCandidate(
              uri: Uri.parse(row['url'] as String),
              container:
                  (row['format'] as String? ?? '').toLowerCase() == 'webm'
                      ? 'webm'
                      : 'mp4',
              codec: row['codec'] as String? ?? '',
              bitrate: _intOf(row['bitrate']),
              videoId: videoId,
              title: song.title,
              artist: song.artist,
              album: song.album,
              artworkUrl: song.artworkUrl),
    ]..sort((a, b) => b.bitrate.compareTo(a.bitrate));
    return streams;
  }
}

/// An Invidious instance the listener runs, with `local=true` so audio comes
/// through the instance.
class InvidiousProvider implements ConfigurableStreamProvider {
  InvidiousProvider({http.Client? client}) : _http = ProviderHttp(client);
  final ProviderHttp _http;
  Uri? _base;
  @override
  String get id => 'invidious';
  @override
  String get label => 'Invidious';
  @override
  ProviderKind get kind => ProviderKind.youtube;
  @override
  bool get available =>
      Features.current.has(Feature.pipedSource) && _base != null;
  @override
  bool get configured => _base != null;
  @override
  List<ProviderField> get fields => const [
        ProviderField('url', 'Instance address',
            hint: 'https://invidious.example.com'),
      ];
  @override
  void configure(Map<String, String> values) =>
      _base = parseInstanceUrl(values['url'] ?? '');
  @override
  bool handles(Song song) => song.videoId != null;

  @override
  Future<void> check() async {
    final base = _base;
    if (base == null) {
      throw const ProviderFailure('Add the instance address first.');
    }
    final stats =
        await _http.getJson(base.replace(path: '${base.path}/api/v1/stats'));
    if (stats is! Map) {
      throw const ProviderFailure('That address isn’t an Invidious API.');
    }
  }

  @override
  Future<List<AudioSourceCandidate>> resolve(Song song,
      {List<AudioSourceCandidate> failed = const [],
      bool fresh = false,
      bool allowUnsure = false}) async {
    final base = _base, videoId = song.videoId;
    if (base == null || videoId == null) return const [];
    final data = await _http.getJson(base.replace(
        path: '${base.path}/api/v1/videos/$videoId',
        queryParameters: {'local': 'true', 'fields': 'adaptiveFormats'}));
    if (data is! Map) return const [];
    final sources = <AudioSourceCandidate>[];
    for (final row in (data['adaptiveFormats'] as List? ?? const [])) {
      if (row is! Map || row['url'] is! String) continue;
      final type = row['type'] as String? ?? '';
      if (!type.startsWith('audio/')) continue;
      var url = Uri.parse(row['url'] as String);
      // local=true answers with a path on the instance.
      if (!url.hasScheme) url = base.resolveUri(url);
      final codec = RegExp(r'codecs="([^"]+)"').firstMatch(type)?.group(1) ??
          row['encoding'] as String? ??
          '';
      sources.add(AudioSourceCandidate(
          uri: url,
          container: row['container'] as String? ??
              (type.contains('webm') ? 'webm' : 'mp4'),
          codec: codec,
          bitrate: _intOf(row['bitrate']),
          videoId: videoId,
          title: song.title,
          artist: song.artist,
          album: song.album,
          artworkUrl: song.artworkUrl));
    }
    sources.sort((a, b) => b.bitrate.compareTo(a.bitrate));
    return sources;
  }
}

/// yt-dlp on the desktop (opt-in): the extractor that fixes YouTube changes
/// fastest. Needs `yt-dlp` (and the JavaScript runtime it asks for) on the
/// PATH or at the path the listener gives.
class YtDlpProvider implements ConfigurableStreamProvider {
  YtDlpProvider({Future<io.ProcessResult> Function(String, List<String>)? run})
      : _run = run ??
            ((executable, arguments) => io.Process.run(executable, arguments,
                stdoutEncoding: utf8, stderrEncoding: utf8));
  final Future<io.ProcessResult> Function(String, List<String>) _run;
  String _executable = 'yt-dlp';
  @override
  String get id => 'ytdlp';
  @override
  String get label => 'yt-dlp';
  @override
  ProviderKind get kind => ProviderKind.youtube;
  @override
  bool get available => Features.current.has(Feature.ytDlpEngine);
  @override
  bool get configured => true;
  @override
  List<ProviderField> get fields => const [
        ProviderField('path', 'Program path',
            hint: 'Leave empty to use yt-dlp from PATH', optional: true),
      ];
  @override
  void configure(Map<String, String> values) {
    final path = values['path']?.trim() ?? '';
    _executable = path.isEmpty ? 'yt-dlp' : path;
  }

  @override
  bool handles(Song song) => song.videoId != null;

  @override
  Future<void> check() async {
    try {
      final result = await _run(_executable, const ['--version']);
      if (result.exitCode != 0) {
        throw const ProviderFailure('yt-dlp didn’t start.');
      }
    } on ProviderFailure {
      rethrow;
    } catch (_) {
      throw const ProviderFailure(
          'yt-dlp isn’t installed, or the path is wrong.');
    }
  }

  @override
  Future<List<AudioSourceCandidate>> resolve(Song song,
      {List<AudioSourceCandidate> failed = const [],
      bool fresh = false,
      bool allowUnsure = false}) async {
    final videoId = song.videoId;
    if (videoId == null) return const [];
    final io.ProcessResult result;
    try {
      result = await _run(_executable, [
        '--dump-json',
        '--no-playlist',
        '--no-warnings',
        '--format',
        'bestaudio',
        'https://music.youtube.com/watch?v=$videoId',
      ]);
    } catch (_) {
      throw const ProviderFailure('yt-dlp isn’t installed.');
    }
    if (result.exitCode != 0) {
      final message = '${result.stderr}';
      throw ProviderFailure('yt-dlp couldn’t play this song.',
          forbidden: message.contains('403') || message.contains('Sign in'));
    }
    return parseYtDlp('${result.stdout}', song);
  }

  /// The selected format of `yt-dlp --dump-json`.
  static List<AudioSourceCandidate> parseYtDlp(String output, Song song) {
    final Object? data;
    try {
      data = jsonDecode(output.trim().split('\n').last);
    } catch (_) {
      return const [];
    }
    if (data is! Map || data['url'] is! String) return const [];
    final headers = <String, String>{
      if (data['http_headers'] is Map)
        for (final entry in (data['http_headers'] as Map).entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
    };
    final abr = data['abr'];
    return [
      AudioSourceCandidate(
          uri: Uri.parse(data['url'] as String),
          container: data['ext'] as String? ?? '',
          codec: data['acodec'] as String? ?? '',
          bitrate: abr is num ? (abr * 1000).round() : 0,
          headers: headers,
          videoId: song.videoId,
          title: song.title,
          artist: song.artist,
          album: song.album,
          artworkUrl: song.artworkUrl),
    ];
  }
}
