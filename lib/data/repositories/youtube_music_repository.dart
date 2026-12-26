part of '../../app/app.dart';

/// Download sources: a file the downloader can fetch directly. Playback on
/// desktop may get only the sidecar's loopback (SABR) stream, so without a
/// direct source this asks YouTube for the plain stream URL instead.
/// [_primary] is the provider chain when there is one.
class _YoutubeDownloadResolver implements PlaybackResolver {
  const _YoutubeDownloadResolver(this._repository, [this._primary]);

  final YoutubeMusicRepository _repository;
  final PlaybackResolver? _primary;

  @override
  Future<List<AudioSourceCandidate>> resolve(Song song) async {
    try {
      final sources = await (_primary ?? _repository).resolve(song);
      final videoId = song.videoId;
      if (videoId == null ||
          sources.any((source) =>
              source.uri.scheme == 'https' || source.uri.scheme == 'aria-sabr')) {
        return sources;
      }
      return await _repository._resolveVideo(videoId, {});
    } on PlatformException catch (error) {
      throw DownloadFailure(error.message);
    }
  }
}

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
        CategorizedMusicSearchRepository,
        TypedMusicSearchRepository,
        ProviderCollectionRepository,
        RefreshablePlaybackResolver,
        HomeDiscoveryRepository,
        HomeChipsRepository,
        RelatedTracksRepository,
        RelatedPageRepository,
        MoodsRepository,
        ChartArtistsRepository,
        PaginatedRecommendationsRepository {
  YoutubeMusicRepository({bool? allowWebm})
      : allowWebm = allowWebm ?? Features.current.has(Feature.webmAudio);
  final yt.YoutubeExplode _youtube = yt.YoutubeExplode();
  final YoutubeMusicDiscovery _discovery = YoutubeMusicDiscovery();
  final bool allowWebm;
  bool highQuality = true;

  /// Set when quality is Auto and the engine can tell metered networks apart.
  Future<bool> Function()? meteredCheck;

  Future<bool> _highQualityNow() async {
    final check = meteredCheck;
    if (!highQuality || check == null) return highQuality;
    try {
      return !await check().timeout(const Duration(milliseconds: 300));
    } catch (_) {
      return true;
    }
  }
  final Map<String, Song> _cache = {};
  final Map<String,
          ({String title, String? artwork, String? artist, String? artistId})>
      _collectionMetadata = {};
  final Map<String, String> _matchedUploads = {};
  final Map<String, _CachedAudioSources> _streamCache = {};
  @override
  bool get isOnline => true;
  @override
  List<Song> get tracks => List.unmodifiable(_cache.values);
  @override
  Future<List<Song>> search(String query) => searchCategory(query, 'Songs');

  @override
  Future<List<Song>> searchCategory(String query, String category) async {
    if (CatalogPlatform.available) {
      final songs = await CatalogPlatform.search(query, category: category);
      if (songs.isNotEmpty) {
        for (final song in songs) {
          _cache[song.id] = song;
        }
        return songs;
      }
    }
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
            v.duration?.inSeconds ?? 0,
            videoId: v.id.value,
            artworkUrl: v.thumbnails.highResUrl))
        .toList();
    for (final song in result) _cache[song.id] = song;
    return result;
  }

  @override
  Future<SearchItemsPage> searchItems(String query, String category) async {
    if (CatalogPlatform.available) {
      return CatalogPlatform.searchItems(query, category);
    }
    final songs = await searchCategory(query, category);
    return SearchItemsPage(
        items: songs
            .map((song) => SearchHit(
                  kind: 'song',
                  id: song.id,
                  title: song.title,
                  subtitle: song.artist,
                  artworkUrl: song.artworkUrl,
                  song: song,
                ))
            .toList());
  }

  @override
  Future<SearchItemsPage> searchMore(String pageToken) =>
      CatalogPlatform.searchMore(pageToken);

  @override
  Future<SearchSuggestionData> searchSuggestions(String query) async {
    if (CatalogPlatform.available) {
      return CatalogPlatform.searchSuggestions(query);
    }
    final tracks = await searchCategory(query, 'Songs');
    return SearchSuggestionData(
        queries: tracks.isEmpty
            ? [query]
            : [query, ...tracks.take(4).map((s) => '${s.artist} ${s.title}')],
        tracks: tracks.take(6).toList());
  }

  @override
  Future<ProviderCollectionPage?> loadProviderCollection(
    String kind,
    String id, {
    String? pageToken,
  }) async {
    kind = kind.toLowerCase();
    final page =
        await CatalogPlatform.collection(kind, id, pageToken: pageToken);
    if (page == null) return null;
    final key = '$kind:$id';
    var metadata = _collectionMetadata[key];
    if ((kind == 'album' || kind == 'playlist') &&
        page.title.trim().isNotEmpty &&
        page.title.toLowerCase() != kind) {
      bool usableArtist(String? value) =>
          value?.trim().isNotEmpty == true &&
          !isPlaceholderArtist(value!) &&
          !isPlayCountArtist(value);
      final subtitleArtist = kind == 'album'
          ? page.subtitle.split('·').first.trim()
          : null;
      final collectionArtist = usableArtist(page.artist)
          ? page.artist!.trim()
          : usableArtist(subtitleArtist)
              ? subtitleArtist
              : null;
      final candidates = page.tracks
          .where((song) =>
              usableArtist(song.artist))
          .toList();
      final artistCounts = <String, int>{};
      for (final song in candidates) {
        artistCounts[song.artist] = (artistCounts[song.artist] ?? 0) + 1;
      }
      final dominantArtist = artistCounts.entries.isEmpty
          ? null
          : artistCounts.entries.reduce((a, b) => a.value >= b.value ? a : b);
      final inferredArtist = kind == 'playlist' &&
              dominantArtist != null &&
              dominantArtist.value * 2 >= candidates.length
          ? candidates.firstWhere((song) => song.artist == dominantArtist.key)
          : null;
      metadata = (
        title: page.title,
        artwork: page.artworkUrl ?? metadata?.artwork,
        artist: collectionArtist ?? inferredArtist?.artist ?? metadata?.artist,
        artistId: page.artistId ??
            inferredArtist?.providerArtistId ??
            metadata?.artistId
      );
      _collectionMetadata.remove(key);
      _collectionMetadata[key] = metadata;
      if (_collectionMetadata.length > 32)
        _collectionMetadata.remove(_collectionMetadata.keys.first);
    }
    final title = metadata?.title;
    final tracks = page.tracks.map((song) {
      if (kind != 'album' && kind != 'playlist') return song;
      return Song.fromJson({
        ...song.toJson(),
        if (isPlayCountArtist(song.artist) && metadata?.artist != null) ...{
          'artist': metadata!.artist,
          'providerArtistId': metadata.artistId ?? song.providerArtistId,
        },
        if (kind == 'album' &&
            (song.providerAlbumId == null || song.providerAlbumId == id)) ...{
          'providerAlbumId': id,
          'album': title ?? (song.providerAlbumId != null ? song.album : ''),
          'artworkUrl': song.artworkUrl ?? page.artworkUrl ?? metadata?.artwork,
        },
        if (kind == 'playlist') ...{
          'providerPlaylistId': id,
          'providerPlaylistName': title ?? song.providerPlaylistName,
        },
      });
    }).toList();
    for (final song in tracks) {
      _cache[song.id] = song;
    }
    return ProviderCollectionPage(
        title: page.title,
        tracks: tracks,
        description: page.description,
        subtitle: page.subtitle,
        artist: metadata?.artist,
        artistId: metadata?.artistId,
        artworkUrl: page.artworkUrl,
        nextPageToken: page.nextPageToken,
        sections: page.sections);
  }

  List<HomeChip> _chips = const [];
  @override
  List<HomeChip> get homeChips => _chips;

  @override
  Future<List<DiscoverySection>> homeSections(
      {String query = '', bool personalized = false}) async {
    // Keep the Home feed in YouTube Music's own order and use its quick-pick
    // shelf. Search results are not a substitute for recommendation shelves.
    final page = await CatalogPlatform.home();
    if (page.chips.isNotEmpty) _chips = page.chips;
    for (final track in page.sections.expand((section) => section.tracks)) {
      _cache[track.id] = track;
    }
    return page.sections;
  }

  @override
  Future<List<DiscoverySection>> homeChipSections(HomeChip chip) async {
    final page = await CatalogPlatform.home(chip: chip.params);
    for (final track in page.sections.expand((section) => section.tracks)) {
      _cache[track.id] = track;
    }
    return page.sections;
  }

  List<MoodGroup>? _moods;
  DateTime? _moodsAt;

  /// Mood and genre tiles change rarely, so they are cached for a day.
  @override
  Future<List<MoodGroup>> moodGroups() async {
    final at = _moodsAt;
    if (_moods != null &&
        at != null &&
        DateTime.now().difference(at) < const Duration(days: 1)) {
      return _moods!;
    }
    final groups = await CatalogPlatform.moods();
    if (groups.isNotEmpty) {
      _moods = groups;
      _moodsAt = DateTime.now();
    }
    return groups.isEmpty ? (_moods ?? groups) : groups;
  }

  @override
  Future<ChartArtists> chartArtists(List<String> countries) =>
      CatalogPlatform.chartArtists(countries);

  @override
  Future<List<DiscoverySection>> moodSections(MoodTile tile) async {
    final sections = await CatalogPlatform.moodPage(tile);
    for (final track in sections.expand((section) => section.tracks)) {
      _cache[track.id] = track;
    }
    return sections;
  }

  @override
  Future<RelatedPage> relatedPage(Song seed) async {
    final id = seed.videoId;
    if (id == null) return RelatedPage(const []);
    final page = await CatalogPlatform.relatedPage(id);
    for (final song in [
      ...page.tracks,
      ...page.sections.expand((section) => section.tracks)
    ]) {
      _cache[song.id] = song;
    }
    return page;
  }

  @override
  Future<List<Song>> relatedTracks(Song seed) async {
    final id = seed.videoId;
    if (id == null) return const [];
    final tracks = await CatalogPlatform.relatedTracks(id);
    for (final song in tracks) {
      _cache[song.id] = song;
    }
    return tracks;
  }

  @override
  Future<RecommendationPage> recommendations(Song seed,
      {String? pageToken}) async {
    final page = await CatalogPlatform.recommendations(seed.videoId ?? '',
        pageToken: pageToken);
    for (final song in page.tracks) {
      _cache[song.id] = song;
    }
    return page;
  }

  @override
  Future<List<AudioSourceCandidate>> resolve(Song song) =>
      resolveFresh(song, const []);

  @override
  Future<List<AudioSourceCandidate>> resolveFresh(
          Song song, List<AudioSourceCandidate> failedSources) =>
      CatalogPlatform.available
          ? resolveWithCore(song, failedSources)
          : resolveBuiltIn(song, failedSources);

  /// Resolves through the shared Kotlin core with one of its extraction
  /// [engine]s: `innertubex` (the default) or `newpipe` (docs/PROVIDERS.md).
  Future<List<AudioSourceCandidate>> resolveWithCore(
      Song song, List<AudioSourceCandidate> failedSources,
      {String engine = 'innertubex'}) async {
    final sources = await CatalogPlatform.resolve(
      song,
      failedSources.map((source) => source.uri).toSet(),
      await _highQualityNow(),
      engine: engine,
    );
    if (sources.isEmpty) {
      throw const PlaybackUnavailable(
          'This track can’t be played right now. Try again later.');
    }
    return sources;
  }

  /// Whether [Feature.audioQuality]'s current mode asks for high quality.
  Future<bool> highQualityNow() => _highQualityNow();

  /// Resolves with the built-in Dart extractor (youtube_explode_dart): the
  /// last in-process fallback, and the only path without the Kotlin core.
  Future<List<AudioSourceCandidate>> resolveBuiltIn(
      Song song, List<AudioSourceCandidate> failedSources) async {
    final id = song.videoId;
    if (id == null) {
      throw const PlaybackUnavailable('This track can’t be played right now.');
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
    throw const PlaybackUnavailable(
        'This track can’t be played right now. Try again later.');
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
      'aria.audio_sources.v1.${Uri.encodeComponent(trackId)}';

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
      !const {'song', 'video', 'episode'}
              .contains(song.artist.trim().toLowerCase()) &&
      !isPlaceholderArtist(song.artist);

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
      'highQuality': await _highQualityNow(),
      'preferOpus': Features.current.has(Feature.audioQuality),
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
  final preferOpus = args['preferOpus'] as bool? ?? false;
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
        preferOpus: preferOpus,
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
            headers:
                Map<String, String>.from(source['headers'] as Map? ?? const {}),
            clientName: source['clientName'] as String?,
            profileId: source['profileId'] as String?,
            videoId: source['videoId'] as String?,
            explicit: source['explicit'] as bool?,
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
                  'headers': source.headers,
                  'clientName': source.clientName,
                  'profileId': source.profileId,
                  'videoId': source.videoId,
                  'explicit': source.explicit,
                })
            .toList(),
      };

  static DateTime _expiryFor(List<AudioSourceCandidate> sources) {
    final now = DateTime.now().toUtc();
    final expirations = sources.map((source) {
      if (source.expiresAt != null) return source.expiresAt!;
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
