part of '../../app/app.dart';

// Providers with their own catalog (docs/PROVIDERS.md §2.2): the listener's
// own server (Subsonic, Jellyfin) and free catalogs (Audius, the Internet
// Archive, Jamendo). A song is found by title, artist and duration with
// [TrackMatcher]; only a sure match plays on its own.

/// One track as a provider lists it.
@immutable
class ProviderCandidate {
  const ProviderCandidate(this.id, this.title, this.artist,
      {this.seconds = 0, this.data = const {}});
  final String id, title, artist;
  final int seconds;

  /// What the provider needs later to build the stream (format, bitrate).
  final Map<String, Object?> data;
}

/// The best of [rows] for [song], or null when none comes close.
///
/// [TrackMatcher] also finds the artist in the title, as YouTube uploads put
/// it there. In another catalog that is usually someone else's re-upload
/// ("M83 - Midnight City" by a stranger), so a row whose own artist field
/// shares no word with the song's artists is never a sure match: it can be
/// picked in "Try another source", but does not play by itself.
ProviderMatch? bestProviderMatch(Song song, Iterable<ProviderCandidate> rows) {
  final artists = TrackMatcher.splitArtists(song.artist);
  final source = SourceTrack(song.title, artists,
      durationMs: song.duration * 1000, explicit: song.explicit);
  final artistWords = {
    for (final artist in artists) ...TrackMatcher.tokens(artist)
  };
  ProviderMatch? best;
  for (final row in rows) {
    var score = TrackMatcher.score(
        source,
        Song('match:${row.id}', row.title, row.artist, '', Colors.black,
            Icons.music_note, row.seconds));
    final credited = artistWords.isEmpty ||
        artistWords.intersection(TrackMatcher.tokens(row.artist)).isNotEmpty;
    if (!credited) score = min(score, TrackMatch.sureScore - .01);
    if (best == null || score > best.score) {
      best = ProviderMatch(row.id, score, title: row.title, artist: row.artist);
    }
  }
  return best == null || best.score < TrackMatch.unsureScore ? null : best;
}

/// Matches found per provider and song, so a song is not searched again on
/// every play. Hits last 30 days, misses a day. Persisted with the session.
class ProviderMatchCache {
  ProviderMatchCache({DateTime Function()? clock, this.onChange})
      : _clock = clock ?? DateTime.now;
  final DateTime Function() _clock;
  VoidCallback? onChange;
  static const hitLife = Duration(days: 30), missLife = Duration(days: 1);
  static const limit = 1000;
  final Map<String, ({ProviderMatch? match, DateTime at})> _entries = {};

  /// `(true, match)` when known (the match may be null: no match).
  (bool, ProviderMatch?) lookup(String provider, String songId) {
    final key = '$provider|$songId';
    final entry = _entries[key];
    if (entry == null) return (false, null);
    final life = entry.match == null ? missLife : hitLife;
    if (_clock().difference(entry.at) > life) {
      _entries.remove(key);
      return (false, null);
    }
    return (true, entry.match);
  }

  void store(String provider, String songId, ProviderMatch? match) {
    final key = '$provider|$songId';
    _entries.remove(key);
    _entries[key] = (match: match, at: _clock());
    while (_entries.length > limit) {
      _entries.remove(_entries.keys.first);
    }
    onChange?.call();
  }

  /// Forgets a provider's matches (its settings changed).
  void clear(String provider) =>
      _entries.removeWhere((key, _) => key.startsWith('$provider|'));

  Map<String, Object> toJson() => {
        for (final entry in _entries.entries)
          entry.key: {
            't': entry.value.at.millisecondsSinceEpoch,
            if (entry.value.match != null) 'm': entry.value.match!.toJson(),
          }
      };

  void restore(Object? data) {
    if (data is! Map) return;
    for (final entry in data.entries) {
      final row = entry.value;
      if (entry.key is! String || row is! Map || row['t'] is! int) continue;
      _entries[entry.key as String] = (
        match: ProviderMatch.tryParse(row['m']),
        at: DateTime.fromMillisecondsSinceEpoch(row['t'] as int)
      );
    }
  }
}

/// A provider that searches its catalog for the song and streams the best
/// match.
abstract class MatchingProvider implements MatchingStreamProvider {
  MatchingProvider(this.cache);
  final ProviderMatchCache cache;

  /// Tracks in the provider's catalog that might be [song].
  Future<List<ProviderCandidate>> search(Song song);

  /// The stream of a matched track.
  Future<List<AudioSourceCandidate>> sourcesFor(ProviderMatch match, Song song);

  /// Search terms: the cleaned title and the first artist.
  static String queryFor(Song song) => TrackMatcher.query(
      SourceTrack(song.title, TrackMatcher.splitArtists(song.artist)));

  @override
  bool handles(Song song) =>
      !song.isLocal && song.title.trim().isNotEmpty && song.duration >= 0;

  @override
  Future<ProviderMatch?> match(Song song) async {
    final (known, cached) = cache.lookup(id, song.id);
    if (known) return cached;
    final match = bestProviderMatch(song, await search(song));
    cache.store(id, song.id, match);
    return match;
  }

  @override
  Future<List<AudioSourceCandidate>> resolve(Song song,
      {List<AudioSourceCandidate> failed = const [],
      bool fresh = false,
      bool allowUnsure = false}) async {
    final found = await match(song);
    if (found == null) return const [];
    if (found.confidence != MatchConfidence.sure && !allowUnsure) {
      return const [];
    }
    return [
      for (final source in await sourcesFor(found, song))
        source.withProvider(id, label, matchScore: found.score),
    ];
  }

  AudioSourceCandidate source(Song song, Uri uri,
          {String container = '',
          String codec = '',
          int bitrate = 0,
          int? sampleRate,
          int? bitDepth,
          Map<String, String> headers = const {}}) =>
      AudioSourceCandidate(
          uri: uri,
          container: container,
          codec: codec,
          bitrate: bitrate,
          sampleRate: sampleRate,
          bitDepth: bitDepth,
          headers: headers,
          title: song.title,
          artist: song.artist,
          album: song.album,
          artworkUrl: song.artworkUrl);
}

/// Audius: free, official API with full MP3 streams of independent artists.
/// An app name is required; an API key (`--dart-define=AUDIUS_API_KEY`) is
/// sent when the build has one.
class AudiusProvider extends MatchingProvider {
  AudiusProvider(super.cache, {http.Client? client, Uri? api})
      : _http = ProviderHttp(client),
        _api = api ?? Uri.parse('https://api.audius.co/v1');
  final ProviderHttp _http;
  final Uri _api;
  static const _key = String.fromEnvironment('AUDIUS_API_KEY');
  @override
  String get id => 'audius';
  @override
  String get label => 'Audius';
  @override
  ProviderKind get kind => ProviderKind.catalog;
  @override
  bool get available => Features.current.has(Feature.catalogSources);

  Map<String, String> get _params =>
      {'app_name': 'ARIA', if (_key.isNotEmpty) 'api_key': _key};

  @override
  Future<List<ProviderCandidate>> search(Song song) async {
    final data = await _http.getJson(_api.replace(
        path: '${_api.path}/tracks/search',
        queryParameters: {
          ..._params,
          'query': MatchingProvider.queryFor(song)
        }));
    final rows = data is Map ? data['data'] : null;
    return [
      for (final row in (rows is List ? rows : const []))
        if (row is Map &&
            row['id'] is String &&
            row['is_streamable'] != false &&
            row['stream_conditions'] == null)
          ProviderCandidate(
              row['id'] as String,
              row['title'] as String? ?? '',
              (row['user'] is Map ? row['user']['name'] : null) as String? ??
                  '',
              seconds: _intOf(row['duration'])),
    ];
  }

  @override
  Future<List<AudioSourceCandidate>> sourcesFor(
          ProviderMatch match, Song song) async =>
      [
        source(
            song,
            _api.replace(
                path: '${_api.path}/tracks/${match.id}/stream',
                queryParameters: _params),
            container: 'mp3',
            codec: 'mp3',
            bitrate: 320000),
      ];
}

/// The Internet Archive: public-domain recordings, netlabels and the Live
/// Music Archive, often in FLAC. Keyless search and metadata APIs.
class InternetArchiveProvider extends MatchingProvider {
  InternetArchiveProvider(super.cache, {http.Client? client, Uri? base})
      : _http = ProviderHttp(client),
        _base = base ?? Uri.parse('https://archive.org');
  final ProviderHttp _http;
  final Uri _base;
  @override
  String get id => 'archive';
  @override
  String get label => 'Internet Archive';
  @override
  ProviderKind get kind => ProviderKind.catalog;
  @override
  bool get available => Features.current.has(Feature.catalogSources);

  static String _quoted(String text) =>
      '"${text.replaceAll(RegExp(r'["\\]'), ' ').trim()}"';

  static int _seconds(Object? length) {
    if (length is num) return length.round();
    if (length is! String) return 0;
    final parts = length.split(':').map(double.tryParse).toList();
    if (parts.any((part) => part == null)) return 0;
    var total = 0.0;
    for (final part in parts) {
      total = total * 60 + part!;
    }
    return total.round();
  }

  static const _formats = {
    'Flac': ('flac', 0),
    '24bit Flac': ('flac', 0),
    'VBR MP3': ('mp3', 1),
    '320Kbps MP3': ('mp3', 1),
    '128Kbps MP3': ('mp3', 2),
    'Ogg Vorbis': ('vorbis', 2),
  };

  @override
  Future<List<ProviderCandidate>> search(Song song) async {
    final title = TrackMatcher.cleanTitle(song.title);
    final artists = TrackMatcher.splitArtists(song.artist);
    final query = [
      'mediatype:audio',
      'title:(${_quoted(title.isEmpty ? song.title : title)})',
      if (artists.isNotEmpty) 'creator:(${_quoted(artists.first)})',
    ].join(' AND ');
    final data = await _http
        .getJson(_base.replace(path: '/advancedsearch.php', queryParameters: {
      'q': query,
      'fl[]': ['identifier', 'title', 'creator'],
      'rows': '5',
      'output': 'json',
    }));
    final docs = data is Map && data['response'] is Map
        ? data['response']['docs']
        : null;
    final rows = <ProviderCandidate>[];
    for (final doc in (docs is List ? docs : const []).take(3)) {
      if (doc is! Map || doc['identifier'] is! String) continue;
      final item = doc['identifier'] as String;
      final creator = switch (doc['creator']) {
        String value => value,
        List value => value.whereType<String>().join(', '),
        _ => '',
      };
      final meta = await _http
          .getJson(_base.replace(path: '/metadata/$item'))
          .catchError((Object _) => null);
      final files = meta is Map ? meta['files'] : null;
      for (final file in (files is List ? files : const [])) {
        if (file is! Map || file['name'] is! String) continue;
        final format = _formats[file['format']];
        if (format == null) continue;
        rows.add(ProviderCandidate(
            '$item/${file['name']}',
            file['title'] as String? ?? '',
            file['creator'] as String? ?? file['artist'] as String? ?? creator,
            seconds: _seconds(file['length']),
            data: {'codec': format.$1, 'rank': format.$2}));
      }
    }
    // Lossless first: the matcher keeps the first of equal scores.
    rows.sort(
        (a, b) => (a.data['rank'] as int).compareTo(b.data['rank'] as int));
    return rows;
  }

  @override
  Future<List<AudioSourceCandidate>> sourcesFor(
      ProviderMatch match, Song song) async {
    final name = match.id;
    final codec = name.toLowerCase().endsWith('.flac')
        ? 'flac'
        : name.toLowerCase().endsWith('.ogg')
            ? 'vorbis'
            : 'mp3';
    return [
      source(
          song, _base.replace(pathSegments: ['download', ...name.split('/')]),
          container: codec == 'vorbis' ? 'ogg' : codec, codec: codec),
    ];
  }
}

/// Jamendo: Creative Commons music, free for non-commercial use. Needs a
/// client id at build time (`--dart-define=JAMENDO_CLIENT_ID`).
class JamendoProvider extends MatchingProvider {
  JamendoProvider(super.cache,
      {http.Client? client, String clientId = _clientId})
      : _http = ProviderHttp(client),
        _id = clientId;
  final ProviderHttp _http;
  final String _id;
  static const _clientId = String.fromEnvironment('JAMENDO_CLIENT_ID');
  static final _api = Uri.parse('https://api.jamendo.com/v3.0/tracks/');
  @override
  String get id => 'jamendo';
  @override
  String get label => 'Jamendo';
  @override
  ProviderKind get kind => ProviderKind.catalog;
  @override
  bool get available =>
      Features.current.has(Feature.catalogSources) && _id.isNotEmpty;

  Future<List<Map>> _tracks(Map<String, String> query) async {
    final data = await _http.getJson(_api.replace(queryParameters: {
      'client_id': _id,
      'format': 'json',
      'audioformat': 'mp32',
      ...query,
    }));
    final results = data is Map ? data['results'] : null;
    return [
      for (final row in (results is List ? results : const []))
        if (row is Map) row
    ];
  }

  @override
  Future<List<ProviderCandidate>> search(Song song) async => [
        for (final row in await _tracks(
            {'search': MatchingProvider.queryFor(song), 'limit': '10'}))
          if (row['id'] != null)
            ProviderCandidate('${row['id']}', row['name'] as String? ?? '',
                row['artist_name'] as String? ?? '',
                seconds: _intOf(row['duration'])),
      ];

  @override
  Future<List<AudioSourceCandidate>> sourcesFor(
      ProviderMatch match, Song song) async {
    final rows = await _tracks({'id': match.id});
    final audio = rows.firstOrNull?['audio'];
    if (audio is! String || audio.isEmpty) return const [];
    return [
      source(song, Uri.parse(audio),
          container: 'mp3', codec: 'mp3', bitrate: 192000)
    ];
  }
}

/// A Subsonic or OpenSubsonic server the listener runs (Navidrome, Airsonic,
/// Gonic …): their own files, often lossless, tried before any stream.
class SubsonicProvider extends MatchingProvider
    implements ConfigurableStreamProvider {
  SubsonicProvider(super.cache, {http.Client? client, Random? random})
      : _http = ProviderHttp(client),
        _random = random ?? Random.secure();
  final ProviderHttp _http;
  final Random _random;
  Uri? _base;
  String _user = '', _password = '';
  @override
  String get id => 'subsonic';
  @override
  String get label => 'Subsonic server';
  @override
  ProviderKind get kind => ProviderKind.owned;
  @override
  bool get available =>
      Features.current.has(Feature.serverSources) && configured;
  @override
  bool get configured =>
      _base != null && _user.isNotEmpty && _password.isNotEmpty;
  @override
  List<ProviderField> get fields => const [
        ProviderField('url', 'Server address',
            hint: 'https://music.example.com'),
        ProviderField('user', 'User name'),
        ProviderField('password', 'Password', secret: true),
      ];
  @override
  void configure(Map<String, String> values) {
    final base = parseInstanceUrl(values['url'] ?? '');
    if (base != _base) cache.clear(id);
    _base = base;
    _user = values['user']?.trim() ?? '';
    _password = values['password'] ?? '';
  }

  /// Token authentication: md5(password + salt), never the password itself.
  Map<String, String> _auth() {
    const hex = '0123456789abcdef';
    final salt =
        List.generate(12, (_) => hex[_random.nextInt(hex.length)]).join();
    final token = crypto.md5.convert(utf8.encode('$_password$salt')).toString();
    return {
      'u': _user,
      't': token,
      's': salt,
      'v': '1.16.1',
      'c': 'ARIA',
      'f': 'json'
    };
  }

  Uri _uri(String method, [Map<String, String> query = const {}]) {
    final base = _base!;
    return base.replace(
        path: '${base.path}/rest/$method.view',
        queryParameters: {..._auth(), ...query});
  }

  Future<Map> _call(String method,
      [Map<String, String> query = const {}]) async {
    if (!configured) {
      throw const ProviderFailure('Add the server, user name and password.');
    }
    final data = await _http.getJson(_uri(method, query));
    final response = data is Map ? data['subsonic-response'] : null;
    if (response is! Map) {
      throw const ProviderFailure('That address isn’t a Subsonic server.');
    }
    if (response['status'] != 'ok') {
      final error = response['error'];
      final code = error is Map ? error['code'] : null;
      throw ProviderFailure(
          code == 40 || code == 41
              ? 'The server didn’t accept the user name or password.'
              : 'The server answered with an error.',
          forbidden: code == 40 || code == 41);
    }
    return response;
  }

  @override
  Future<void> check() => _call('ping');

  @override
  Future<List<ProviderCandidate>> search(Song song) async {
    final response = await _call('search3', {
      'query': MatchingProvider.queryFor(song),
      'songCount': '10',
      'albumCount': '0',
      'artistCount': '0',
    });
    final result = response['searchResult3'];
    final songs = result is Map ? result['song'] : null;
    return [
      for (final row in (songs is List ? songs : const []))
        if (row is Map && row['id'] != null)
          ProviderCandidate('${row['id']}', row['title'] as String? ?? '',
              row['artist'] as String? ?? '',
              seconds: _intOf(row['duration']),
              data: {
                'suffix': row['suffix'],
                'bitRate': row['bitRate'],
                'samplingRate': row['samplingRate'],
                'bitDepth': row['bitDepth'],
              }),
    ];
  }

  @override
  Future<List<AudioSourceCandidate>> sourcesFor(
      ProviderMatch match, Song song) async {
    if (!configured) return const [];
    // The original file: no server-side transcoding.
    return [
      source(song, _uri('stream', {'id': match.id, 'format': 'raw'}))
    ];
  }
}

/// A Jellyfin server the listener runs.
class JellyfinProvider extends MatchingProvider
    implements ConfigurableStreamProvider {
  JellyfinProvider(super.cache, {http.Client? client})
      : _http = ProviderHttp(client);
  final ProviderHttp _http;
  Uri? _base;
  String _user = '', _password = '';
  String? _token, _userId;
  @override
  String get id => 'jellyfin';
  @override
  String get label => 'Jellyfin server';
  @override
  ProviderKind get kind => ProviderKind.owned;
  @override
  bool get available =>
      Features.current.has(Feature.serverSources) && configured;
  @override
  bool get configured => _base != null && _user.isNotEmpty;
  @override
  List<ProviderField> get fields => const [
        ProviderField('url', 'Server address',
            hint: 'https://jellyfin.example.com'),
        ProviderField('user', 'User name'),
        ProviderField('password', 'Password', secret: true, optional: true),
      ];
  @override
  void configure(Map<String, String> values) {
    final base = parseInstanceUrl(values['url'] ?? '');
    if (base != _base) cache.clear(id);
    _base = base;
    _user = values['user']?.trim() ?? '';
    _password = values['password'] ?? '';
    _token = null;
    _userId = null;
  }

  static const _client =
      'MediaBrowser Client="ARIA", Device="ARIA", DeviceId="aria-music-player", Version="1"';

  Future<void> _signIn() async {
    if (_token != null) return;
    final base = _base;
    if (base == null || _user.isEmpty) {
      throw const ProviderFailure('Add the server and user name.');
    }
    final uri = base.replace(path: '${base.path}/Users/AuthenticateByName');
    final http.Response response;
    try {
      response = await _http.client
          .post(uri,
              headers: {
                'Content-Type': 'application/json',
                'Authorization': _client,
                'User-Agent': ProviderHttp.userAgent,
              },
              body: jsonEncode({'Username': _user, 'Pw': _password}))
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      throw ProviderFailure('Couldn’t reach ${uri.host}.');
    }
    if (response.statusCode == 401) {
      throw const ProviderFailure(
          'The server didn’t accept the user name or password.',
          forbidden: true);
    }
    final data = ProviderHttp.decode(response, uri.host);
    final token = data is Map ? data['AccessToken'] : null;
    final user = data is Map && data['User'] is Map ? data['User']['Id'] : null;
    if (token is! String || user is! String) {
      throw const ProviderFailure('That address isn’t a Jellyfin server.');
    }
    _token = token;
    _userId = user;
  }

  @override
  Future<void> check() async {
    _token = null;
    await _signIn();
  }

  @override
  Future<List<ProviderCandidate>> search(Song song) async {
    try {
      return await _search(song);
    } on ProviderFailure catch (error) {
      if (!error.forbidden || _token == null) rethrow;
      // The session ended on the server: sign in again once.
      _token = null;
      return _search(song);
    }
  }

  Future<List<ProviderCandidate>> _search(Song song) async {
    await _signIn();
    final base = _base!;
    final data = await _http.getJson(
        base.replace(path: '${base.path}/Items', queryParameters: {
          'searchTerm': MatchingProvider.queryFor(song),
          'IncludeItemTypes': 'Audio',
          'Recursive': 'true',
          'Limit': '10',
          'Fields': 'MediaSources',
          'userId': _userId!,
        }),
        headers: {'Authorization': '$_client, Token="$_token"'});
    final items = data is Map ? data['Items'] : null;
    return [
      for (final row in (items is List ? items : const []))
        if (row is Map && row['Id'] is String)
          ProviderCandidate(
              row['Id'] as String,
              row['Name'] as String? ?? '',
              switch (row['Artists']) {
                List artists when artists.isNotEmpty =>
                  artists.whereType<String>().join(', '),
                _ => row['AlbumArtist'] as String? ?? '',
              },
              seconds: _intOf(row['RunTimeTicks']) ~/ 10000000),
    ];
  }

  @override
  Future<List<AudioSourceCandidate>> sourcesFor(
      ProviderMatch match, Song song) async {
    await _signIn();
    final base = _base!;
    return [
      source(
          song,
          base.replace(
              path: '${base.path}/Audio/${match.id}/stream',
              queryParameters: {'static': 'true', 'api_key': _token!})),
    ];
  }
}
