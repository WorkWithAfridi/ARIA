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
    final previousUpload = _matchedUploads[id];
    if (previousUpload != null) {
      final cached =
          await _resolveVideo(previousUpload, failedUrls, watchPage: true);
      if (cached.isNotEmpty) return cached;
      _matchedUploads.remove(id);
    }
    final direct = await _resolveVideo(id, failedUrls);
    if (direct.isNotEmpty) return direct;

    final upload = await _findMatchingUpload(song);
    if (upload != null && upload != previousUpload) {
      final sources = await _resolveVideo(upload, failedUrls, watchPage: true);
      if (sources.isNotEmpty) {
        if (_matchedUploads.length >= 50) {
          _matchedUploads.remove(_matchedUploads.keys.first);
        }
        _matchedUploads[id] = upload;
        return sources;
      }
    }
    throw const _PlaybackUnavailable(
        'YouTube did not provide a playable audio stream for this track');
  }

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
    try {
      final checks = [
        for (var i = 0; i < profiles.length; i++)
          _resolveProfile(extractors[i], probe, id, profiles[i], failedUrls,
                  watchPage: watchPage)
              .then((sources) {
            if (sources.isNotEmpty && !firstPlayable.isCompleted) {
              firstPlayable.complete(sources);
            }
          }),
      ];
      await Future.any<void>([firstPlayable.future, Future.wait(checks)])
          .timeout(const Duration(seconds: 8));
      return firstPlayable.isCompleted ? await firstPlayable.future : const [];
    } on TimeoutException {
      return const [];
    } finally {
      probe.close();
      for (final extractor in extractors) {
        extractor.close();
      }
    }
  }

  Future<List<AudioSourceCandidate>> _resolveProfile(
    yt.YoutubeExplode extractor,
    http.Client probe,
    String id,
    yt.YoutubeApiClient profile,
    Set<Uri> failedUrls, {
    required bool watchPage,
  }) async {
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
        return await _canReadAudio(probe, source.uri) ? source : null;
      }));
      return checked.whereType<AudioSourceCandidate>().toList();
    } catch (_) {
      return const [];
    }
  }

  Future<bool> _canReadAudio(http.Client client, Uri uri) async {
    try {
      // Read enough data to reject URLs that accept the request but stall
      // before delivering a useful amount of media.
      const probeBytes = 16384;
      final request = http.Request('GET', uri.removeFragment())
        ..headers['Range'] = 'bytes=0-${probeBytes - 1}';
      final response =
          await client.send(request).timeout(const Duration(seconds: 2));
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

  @override
  void close() {
    _youtube.close();
    _discovery.close();
  }
}
