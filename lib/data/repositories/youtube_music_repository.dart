part of '../../app/app.dart';

// Retains the explicit working client strategy from YTM Player. Adapted there
// from Hexer10/youtube_explode_dart#389 and yt-dlp's VISIONOS profile.
final yt.YoutubeApiClient visionOsClient = yt.YoutubeApiClient({
  'context': {
    'client': {
      'clientName': 'VISIONOS',
      'clientVersion': '1.02',
      'deviceMake': 'Apple',
      'deviceModel': 'RealityDevice17,1',
      'osName': 'visionOS',
      'osVersion': '26.5.23O471',
      'userAgent':
          'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15',
      'hl': 'en',
      'timeZone': 'UTC',
      'utcOffsetMinutes': 0
    }
  }
}, 'https://www.youtube.com/youtubei/v1/player?prettyPrint=false');

class YoutubeMusicRepository
    implements
        MusicRepository,
        RefreshablePlaybackResolver,
        HomeDiscoveryRepository {
  YoutubeMusicRepository({bool? allowWebm})
      : allowWebm = allowWebm ??
            (defaultTargetPlatform != TargetPlatform.iOS &&
                defaultTargetPlatform != TargetPlatform.macOS);
  final yt.YoutubeExplode _youtube = yt.YoutubeExplode();
  final YoutubeMusicDiscovery _discovery = YoutubeMusicDiscovery();
  final bool allowWebm;
  bool highQuality = true;
  final Map<String, Song> _cache = {};
  final Map<String, String> _matchedUploads = {};
  final Map<String, _CachedAudioSources> _streamCache = {};
  @override
  bool get isOnline => true;
  @override
  List<Song> get tracks => List.unmodifiable(_cache.values);
  @override
  Future<List<Song>> search(String query) async {
    try {
      final musicResults = await _discovery.searchTracks(query);
      if (musicResults.isNotEmpty) {
        for (final song in musicResults) {
          _cache[song.id] = song;
        }
        return musicResults;
      }
    } catch (_) {
      // Preserve the current extractor as a fallback if InnerTube search fails.
    }
    final result = (await _youtube.search.search(query))
        .whereType<yt.Video>()
        .take(30)
        .map((v) => Song(
            'yt:${v.id.value}',
            v.title,
            v.author,
            v.title,
            const Color(0xFF24373B),
            Icons.music_note,
            v.duration?.inSeconds ?? 0,
            videoId: v.id.value,
            artworkUrl: v.thumbnails.highResUrl))
        .toList();
    for (final song in result) _cache[song.id] = song;
    return result;
  }

  @override
  Future<List<DiscoverySection>> homeSections(
      {String query = '', bool personalized = false}) async {
    // Public browse shelves need no API key or account cookie. InnerTube is
    // undocumented, so a taste-based search provides an adaptive shelf.
    final browseFuture = Future.wait([
      _discovery
          .fetchBrowseSections('FEmusic_home')
          .catchError((_) => <DiscoverySection>[]),
      _discovery
          .fetchBrowseSections('FEmusic_charts')
          .catchError((_) => <DiscoverySection>[]),
      _discovery
          .fetchBrowseSections('FEmusic_explore')
          .catchError((_) => <DiscoverySection>[]),
    ]);
    final personalFuture = personalized && query.trim().isNotEmpty
        ? search(query)
            .timeout(const Duration(seconds: 25))
            .catchError((_) => <Song>[])
        : Future<List<Song>>.value(const []);
    final browseResults = await browseFuture;
    final personalTracks = await personalFuture;
    final sections = <DiscoverySection>[];
    final seenSections = <String>{};
    final seenTracks = <String>{};
    if (personalTracks.isNotEmpty) {
      sections.add(
          DiscoverySection('personalized', 'Made for you', personalTracks));
      seenSections.add('made for you');
      seenTracks.addAll(personalTracks.map((track) => track.id));
    }
    for (final section in browseResults.expand((items) => items)) {
      if (sections.length >= 6) break;
      final tracks =
          section.tracks.where((track) => seenTracks.add(track.id)).toList();
      if (tracks.isNotEmpty && seenSections.add(section.title.toLowerCase())) {
        sections.add(DiscoverySection(section.id, section.title, tracks));
      }
    }

    final fallbackQueries = <(String, String)>[
      ('Trending in Bangladesh', 'trending music Bangladesh official songs'),
      ('New music', 'new music releases official audio'),
      ('Popular songs', 'popular songs Bangladesh music'),
    ];
    if (sections.length < 5) {
      final needed = fallbackQueries
          .where((entry) => !sections.any((section) =>
              section.title.toLowerCase() == entry.$1.toLowerCase()))
          .take(5 - sections.length)
          .toList();
      final results = await Future.wait(needed.map((entry) => search(entry.$2)
          .timeout(const Duration(seconds: 25))
          .then((tracks) => (entry, tracks))));
      for (final result in results) {
        final fresh =
            result.$2.where((track) => seenTracks.add(track.id)).toList();
        if (fresh.isNotEmpty) {
          sections.add(
              DiscoverySection('search:${result.$1.$1}', result.$1.$1, fresh));
        }
      }
    }
    if (sections.isEmpty && query.trim().isNotEmpty) {
      final results = await search(query).timeout(const Duration(seconds: 25));
      if (results.isNotEmpty) {
        sections.add(DiscoverySection('search:for-you', 'For you', results));
      }
    }
    return sections;
  }

  @override
  Future<List<AudioSourceCandidate>> resolve(Song song) =>
      resolveFresh(song, const []);

  @override
  Future<List<AudioSourceCandidate>> resolveFresh(
      Song song, List<AudioSourceCandidate> failedSources) async {
    final id = song.videoId;
    if (id == null) {
      throw const _PlaybackUnavailable('This track has no YouTube source');
    }
    final failedUrls = failedSources.map((source) => source.uri).toSet();
    final cached = _cachedSources(id, failedUrls) ??
        await _loadPersistedSources(id, failedUrls);
    if (cached.isNotEmpty) return cached;

    final previousUpload = _matchedUploads[id];
    if (previousUpload != null) {
      final cached =
          await _resolveVideo(previousUpload, failedUrls, watchPage: true);
      if (cached.isNotEmpty) {
        await _cacheSources(id, cached);
        return cached;
      }
      _matchedUploads.remove(id);
    }
    final direct = await _resolveVideo(id, failedUrls);
    if (direct.isNotEmpty) {
      await _cacheSources(id, direct);
      return direct;
    }

    final upload = await _findMatchingUpload(song);
    if (upload != null && upload != previousUpload) {
      final sources = await _resolveVideo(upload, failedUrls, watchPage: true);
      if (sources.isNotEmpty) {
        if (_matchedUploads.length >= 50) {
          _matchedUploads.remove(_matchedUploads.keys.first);
        }
        _matchedUploads[id] = upload;
        await _cacheSources(id, sources);
        return sources;
      }
    }
    throw const _PlaybackUnavailable(
        'YouTube did not provide a playable audio stream for this track');
  }

  List<AudioSourceCandidate>? _cachedSources(
      String trackId, Set<Uri> failedUrls) {
    final cached = _streamCache[trackId];
    if (cached == null) return null;
    if (!cached.isValid) {
      _streamCache.remove(trackId);
      return null;
    }
    final sources = cached.sources
        .where((source) => !failedUrls.contains(source.uri))
        .toList();
    if (sources.isEmpty) _streamCache.remove(trackId);
    return sources;
  }

  Future<List<AudioSourceCandidate>> _loadPersistedSources(
      String trackId, Set<Uri> failedUrls) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final json = preferences.getString(_streamCacheKey(trackId));
      if (json == null) return const [];
      final decoded = jsonDecode(json) as Map<String, dynamic>;
      final cached = _CachedAudioSources.fromJson(decoded);
      if (!cached.isValid) {
        await preferences.remove(_streamCacheKey(trackId));
        return const [];
      }
      _streamCache[trackId] = cached;
      return cached.sources
          .where((source) => !failedUrls.contains(source.uri))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _cacheSources(
      String trackId, List<AudioSourceCandidate> sources) async {
    if (_streamCache.length >= 100) {
      _streamCache.remove(_streamCache.keys.first);
    }
    final cached = _CachedAudioSources(sources);
    _streamCache[trackId] = cached;
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(
          _streamCacheKey(trackId), jsonEncode(cached.toJson()));
    } catch (_) {
      // Playback must not depend on local cache availability.
    }
  }

  String _streamCacheKey(String trackId) =>
      'stillwave.audio_sources.v1.${Uri.encodeComponent(trackId)}';

  Future<String?> _findMatchingUpload(Song song) async {
    var recording = song;
    try {
      if (!_hasArtist(recording)) {
        final matches = await _discovery
            .searchTracks(song.title)
            .timeout(const Duration(seconds: 3));
        final metadata = matches
            .where(
                (track) => track.videoId == song.videoId && _hasArtist(track))
            .firstOrNull;
        if (metadata == null) return null;
        recording = metadata;
      }

      final artist = _normalizedName(recording.artist);
      final title = _normalizedName(recording.title);
      if (artist.isEmpty || title.isEmpty) return null;
      for (final query in [
        '${recording.artist} ${recording.title} official audio',
        '${recording.title} ${recording.artist} official',
      ]) {
        final related = await _youtube.search
            .search(query)
            .timeout(const Duration(seconds: 4));
        for (final video in related.whereType<yt.Video>().take(20)) {
          final id = video.id.value;
          final author = _normalizedName(video.author.replaceFirst(
              RegExp(r'\s*-\s*Topic$', caseSensitive: false), ''));
          final videoTitle = _normalizedName(video.title);
          final excluded = RegExp(
                  r'\b(lyrics?|remix|live|bass boosted|8d audio|nightcore|sped up|slowed|karaoke|cover|reaction|mashup)\b')
              .hasMatch(videoTitle);
          final hasArtist =
              author.contains(artist) || videoTitle.contains(artist);
          final duration = video.duration?.inSeconds;
          if (id != recording.videoId &&
              !video.isLive &&
              !excluded &&
              hasArtist &&
              videoTitle.contains(title) &&
              duration != null &&
              (recording.duration <= 0 ||
                  (recording.duration - duration).abs() <= 10)) {
            return id;
          }
        }
      }
    } catch (_) {
      // Playback can still report the original source failure.
    }
    return null;
  }

  bool _hasArtist(Song song) =>
      song.artist.trim().isNotEmpty &&
      !const {'song', 'video', 'episode', 'youtube music'}
          .contains(song.artist.trim().toLowerCase());

  String _normalizedName(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim();

  Future<List<AudioSourceCandidate>> _resolveVideo(
      String id, Set<Uri> failedUrls,
      {bool watchPage = true}) async {
    final result = await compute(_resolveVideoInBackground, {
      'id': id,
      'failedUrls': failedUrls.map((uri) => uri.toString()).toList(),
      'allowWebm': allowWebm,
      'highQuality': highQuality,
      'watchPage': watchPage,
    }).timeout(const Duration(seconds: 10));
    return result
        .map((source) => AudioSourceCandidate(
              uri: Uri.parse(source['url'] as String),
              container: source['container'] as String,
              codec: source['codec'] as String,
              bitrate: source['bitrate'] as int,
            ))
        .toList();
  }

  @override
  void close() {
    _youtube.close();
    _discovery.close();
  }
}

Future<List<Map<String, Object>>> _resolveVideoInBackground(
    Map<String, Object?> args) async {
  final id = args['id']! as String;
  final failedUrls = (args['failedUrls']! as List<Object?>)
      .map((value) => Uri.parse(value! as String))
      .toSet();
  final allowWebm = args['allowWebm']! as bool;
  final highQuality = args['highQuality']! as bool;
  final watchPage = args['watchPage']! as bool;
  final profiles = [
    visionOsClient,
    yt.YoutubeApiClient.androidVr,
    yt.YoutubeApiClient.ios,
    yt.YoutubeApiClient.androidSdkless,
    yt.YoutubeApiClient.tv,
  ];
  final extractors = [for (final _ in profiles) yt.YoutubeExplode()];
  final probe = http.Client();
  final firstPlayable = Completer<List<AudioSourceCandidate>>();
  Future<bool> canReadAudio(Uri uri) async {
    try {
      const probeBytes = 16384;
      final request = http.Request('GET', uri.removeFragment())
        ..headers['Range'] = 'bytes=0-${probeBytes - 1}';
      final response =
          await probe.send(request).timeout(const Duration(seconds: 2));
      if (response.statusCode != 206 && response.statusCode != 200) {
        await response.stream.listen(null).cancel();
        return false;
      }
      final type = response.headers['content-type'] ?? '';
      if (!type.startsWith('audio/') && !type.startsWith('video/')) {
        await response.stream.listen(null).cancel();
        return false;
      }
      var received = 0;
      await for (final chunk in response.stream.timeout(
          const Duration(seconds: 1),
          onTimeout: (sink) => sink.close())) {
        received += chunk.length;
        if (received >= min(probeBytes, response.contentLength ?? probeBytes)) {
          return received > 0;
        }
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<List<AudioSourceCandidate>> resolveProfile(
      yt.YoutubeExplode extractor, yt.YoutubeApiClient profile) async {
    try {
      final manifest = await extractor.videos.streams
          .getManifest(id, ytClients: [profile], requireWatchPage: watchPage)
          .timeout(const Duration(seconds: 6));
      final sources = selectAudioSources(
        manifest.audioOnly.where((stream) => stream.fragments.isEmpty).map(
              (stream) => AudioSourceCandidate(
                uri: stream.url,
                container: stream.container.name,
                codec: stream.audioCodec,
                bitrate: stream.bitrate.bitsPerSecond,
              ),
            ),
        allowWebm: allowWebm,
        highQuality: highQuality,
      ).where((source) => !failedUrls.contains(source.uri)).toList();
      if (sources.isEmpty) return const [];
      final primary = sources.first;
      final fallback = sources.skip(1).firstWhere(
          (source) => source.container != primary.container,
          orElse: () => sources.last);
      final candidates = [primary, if (fallback.uri != primary.uri) fallback];
      final checked = await Future.wait(candidates.map((source) async {
        return await canReadAudio(source.uri) ? source : null;
      }));
      return checked.whereType<AudioSourceCandidate>().toList();
    } catch (_) {
      return const [];
    }
  }

  try {
    final checks = [
      for (var i = 0; i < profiles.length; i++)
        resolveProfile(extractors[i], profiles[i]).then((sources) {
          if (sources.isNotEmpty && !firstPlayable.isCompleted) {
            firstPlayable.complete(sources);
          }
        }),
    ];
    await Future.any<void>([firstPlayable.future, Future.wait(checks)])
        .timeout(const Duration(seconds: 8));
    final sources =
        firstPlayable.isCompleted ? await firstPlayable.future : const [];
    return sources
        .map((source) => <String, Object>{
              'url': source.uri.toString(),
              'container': source.container,
              'codec': source.codec,
              'bitrate': source.bitrate,
            })
        .toList();
  } on TimeoutException {
    return const [];
  } finally {
    probe.close();
    for (final extractor in extractors) {
      extractor.close();
    }
  }
}

class _CachedAudioSources {
  _CachedAudioSources(List<AudioSourceCandidate> sources)
      : sources = List.unmodifiable(sources),
        expiresAt = _expiryFor(sources);

  _CachedAudioSources.fromJson(Map<String, dynamic> json)
      : sources =
            List.unmodifiable((json['sources'] as List<dynamic>).map((value) {
          final source = value as Map<String, dynamic>;
          return AudioSourceCandidate(
            uri: Uri.parse(source['url'] as String),
            container: source['container'] as String,
            codec: source['codec'] as String,
            bitrate: source['bitrate'] as int,
          );
        })),
        expiresAt = DateTime.fromMillisecondsSinceEpoch(
            json['expiresAt'] as int,
            isUtc: true);

  final List<AudioSourceCandidate> sources;
  final DateTime expiresAt;

  bool get isValid => DateTime.now()
      .toUtc()
      .add(const Duration(seconds: 30))
      .isBefore(expiresAt);

  Map<String, dynamic> toJson() => {
        'expiresAt': expiresAt.millisecondsSinceEpoch,
        'sources': sources
            .map((source) => {
                  'url': source.uri.toString(),
                  'container': source.container,
                  'codec': source.codec,
                  'bitrate': source.bitrate,
                })
            .toList(),
      };

  static DateTime _expiryFor(List<AudioSourceCandidate> sources) {
    final now = DateTime.now().toUtc();
    final expirations = sources.map((source) {
      final rawExpiry = source.uri.queryParameters['expire'];
      final epochSeconds = int.tryParse(rawExpiry ?? '');
      return epochSeconds == null
          ? now.add(const Duration(hours: 6))
          : DateTime.fromMillisecondsSinceEpoch(epochSeconds * 1000,
              isUtc: true);
    });
    return expirations.reduce((a, b) => a.isBefore(b) ? a : b);
  }
}
