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
    implements MusicRepository, PlaybackResolver, HomeDiscoveryRepository {
  YoutubeMusicRepository({bool? allowWebm})
      : allowWebm = allowWebm ??
            (defaultTargetPlatform != TargetPlatform.iOS &&
                defaultTargetPlatform != TargetPlatform.macOS);
  final yt.YoutubeExplode _youtube = yt.YoutubeExplode();
  final YoutubeMusicDiscovery _discovery = YoutubeMusicDiscovery();
  final bool allowWebm;
  bool highQuality = true;
  final Map<String, Song> _cache = {};
  @override
  bool get isOnline => true;
  @override
  List<Song> get tracks => List.unmodifiable(_cache.values);
  @override
  Future<List<Song>> search(String query) async {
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
  Future<List<DiscoverySection>> homeSections({String query = ''}) async {
    // Public browse shelves need no API key or account cookie. InnerTube is
    // undocumented, so search shelves provide graceful content fallback.
    final browseResults = await Future.wait([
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
    final sections = <DiscoverySection>[];
    final seenSections = <String>{};
    final seenTracks = <String>{};
    for (final section in browseResults.expand((items) => items)) {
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
    if (sections.length < 3) {
      final needed = fallbackQueries
          .where((entry) => !sections.any((section) =>
              section.title.toLowerCase() == entry.$1.toLowerCase()))
          .take(3 - sections.length)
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
  Future<List<AudioSourceCandidate>> resolve(Song song) async {
    final id = song.videoId;
    if (id == null)
      throw StateError('Search for this track to play it online.');
    Object? lastError;
    for (final client in <yt.YoutubeApiClient>[
      visionOsClient,
      yt.YoutubeApiClient.androidSdkless
    ]) {
      try {
        final manifest =
            await _youtube.videos.streams.getManifest(id, ytClients: [client]);
        final sources = selectAudioSources(
            manifest.audioOnly.map((s) => AudioSourceCandidate(
                uri: s.url,
                container: s.container.name,
                codec: s.audioCodec,
                bitrate: s.bitrate.bitsPerSecond)),
            allowWebm: allowWebm);
        if (sources.isNotEmpty) {
          if (!highQuality)
            sources.sort((a, b) {
              final rank = _rank(a).compareTo(_rank(b));
              return rank != 0 ? rank : a.bitrate.compareTo(b.bitrate);
            });
          return sources;
        }
        lastError = StateError('No compatible stream.');
      } catch (error) {
        lastError = error;
      }
    }
    throw lastError ?? StateError('No compatible audio source.');
  }

  @override
  void close() {
    _youtube.close();
    _discovery.close();
  }
}
