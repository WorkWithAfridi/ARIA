part of '../../app/app.dart';

/// Catalog bridge backed by the Android and iOS channel, the desktop sidecar
/// or the core running in the page (web).
class CatalogPlatform {
  static ProviderTransport _channel = MethodChannelTransport('aria/catalog');

  /// Replaces how provider calls travel. Android keeps the method channel;
  /// Windows uses the sidecar process. Tests pass a fake.
  static void useTransport(ProviderTransport transport) => _channel = transport;

  static bool get available =>
      Features.current.has(Feature.nativeProvider) ||
      Features.current.has(Feature.providerSidecar) ||
      Features.current.has(Feature.webCore);

  static Future<List<Song>> search(String query,
      {String category = 'Songs'}) async {
    if (!available) return const [];
    try {
      final rows = await _channel.invokeListMethod<Object?>('search', {
        'query': query,
        'category': category,
      });
      return (rows ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map(songFromRow)
          .whereType<Song>()
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<SearchItemsPage> searchItems(
      String query, String category) async {
    if (!available) return const SearchItemsPage();
    try {
      final response = await _channel.invokeMapMethod<Object?, Object?>(
          'searchTyped', {'query': query, 'category': category});
      return _searchItemsPage(response);
    } catch (_) {
      return const SearchItemsPage();
    }
  }

  static Future<SearchItemsPage> searchMore(String pageToken) async {
    if (!available) return const SearchItemsPage();
    final response = await _channel.invokeMapMethod<Object?, Object?>(
        'searchMore', {'pageToken': pageToken});
    return _searchItemsPage(response);
  }

  static SearchItemsPage _searchItemsPage(Map<Object?, Object?>? response) {
    final rows = response?['items'] as List<Object?>? ?? const [];
    final items = rows
        .whereType<Map<Object?, Object?>>()
        .map(SearchHit.fromMap)
        .where((hit) => hit.title.isNotEmpty)
        .toList();
    return SearchItemsPage(
        items: items, nextPageToken: response?['nextPageToken'] as String?);
  }

  static Future<SearchSuggestionData> searchSuggestions(String query) async {
    if (!available || query.trim().length < 2)
      return const SearchSuggestionData();
    try {
      final row = await _channel
          .invokeMapMethod<Object?, Object?>('suggestions', {'query': query});
      final queries = (row?['queries'] as List<Object?>? ?? const [])
          .whereType<String>()
          .toList();
      final tracks = (row?['tracks'] as List<Object?>? ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map(songFromRow)
          .whereType<Song>()
          .toList();
      return SearchSuggestionData(queries: queries, tracks: tracks);
    } catch (_) {
      return const SearchSuggestionData();
    }
  }

  /// The provider Home page, or one chip's shelves when [chip] (its `params`)
  /// is given.
  static Future<({List<DiscoverySection> sections, List<HomeChip> chips})>
      home({String? chip}) async {
    if (!available) return (sections: const <DiscoverySection>[], chips: const <HomeChip>[]);
    final response = await _channel
        .invokeMapMethod<Object?, Object?>('home', {'chip': chip});
    return (
      sections: _sections(response?['sections']),
      chips: (response?['chips'] as List<Object?>? ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map((row) => HomeChip(
              (row['title'] as String? ?? '').trim(),
              (row['params'] as String? ?? '').trim()))
          .where((chip) => chip.title.isNotEmpty && chip.params.isNotEmpty)
          .toList(),
    );
  }

  static List<DiscoverySection> _sections(Object? rows) =>
      (rows as List<Object?>? ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map((row) {
            List<Map<Object?, Object?>> maps(String key) =>
                (row[key] as List<Object?>? ?? const [])
                    .whereType<Map<Object?, Object?>>()
                    .toList();
            return DiscoverySection(
              row['id'] as String? ?? 'metrolist-home',
              row['title'] as String? ?? 'Music',
              maps('tracks').map(songFromRow).whereType<Song>(),
              artists: maps('artists')
                  .map(SearchHit.fromMap)
                  .where((hit) => hit.kind == 'artist' && hit.title.isNotEmpty),
              collections: maps('collections').map(SearchHit.fromMap).where(
                  (hit) =>
                      (hit.kind == 'album' || hit.kind == 'playlist') &&
                      hit.id.isNotEmpty &&
                      hit.title.isNotEmpty),
            );
          })
          .where((section) =>
              section.tracks.isNotEmpty ||
              section.artists.isNotEmpty ||
              section.collections.isNotEmpty)
          .toList();

  static Future<RelatedPage> relatedPage(String videoId) async {
    if (!available || videoId.isEmpty) return RelatedPage(const []);
    final response = await _channel.invokeMapMethod<Object?, Object?>(
        'relatedPage', {'videoId': videoId});
    return RelatedPage(
        (response?['tracks'] as List<Object?>? ?? const [])
            .whereType<Map<Object?, Object?>>()
            .map(songFromRow)
            .whereType<Song>(),
        sections: _sections(response?['sections']));
  }

  /// Where listeners replay [videoId] most ("Most replayed"), or null when
  /// YouTube has no heat markers for it.
  static Future<Duration?> hook(String videoId) async {
    if (!available || videoId.isEmpty) return null;
    final response = await _channel
        .invokeMapMethod<Object?, Object?>('hook', {'videoId': videoId});
    final start = (response?['startMs'] as num?)?.toInt();
    return start == null || start < 0 ? null : Duration(milliseconds: start);
  }

  static Future<List<MoodGroup>> moods() async {
    if (!available) return const [];
    final response =
        await _channel.invokeMapMethod<Object?, Object?>('moods');
    final groups = <MoodGroup>[];
    for (final group in (response?['groups'] as List? ?? const [])
        .whereType<Map<Object?, Object?>>()) {
      final tiles = <MoodTile>[];
      for (final row in (group['tiles'] as List? ?? const [])
          .whereType<Map<Object?, Object?>>()) {
        final title = (row['title'] as String? ?? '').trim();
        final browseId = (row['browseId'] as String? ?? '').trim();
        if (title.isEmpty || browseId.isEmpty) continue;
        final params = (row['params'] as String?)?.trim();
        tiles.add(MoodTile(title, browseId,
            params: params == null || params.isEmpty ? null : params,
            color: (row['color'] as num?)?.toInt()));
      }
      if (tiles.isNotEmpty) {
        groups.add(MoodGroup((group['title'] as String? ?? '').trim(), tiles));
      }
    }
    return groups;
  }

  static Future<ChartArtists> chartArtists(List<String> countries) async {
    if (!available) return ChartArtists();
    final response = await _channel.invokeMapMethod<Object?, Object?>(
        'chartArtists', {'countries': countries});
    final markets = <String, List<SearchHit>>{};
    for (final market in (response?['markets'] as List? ?? const [])
        .whereType<Map<Object?, Object?>>()) {
      final code = (market['country'] as String? ?? '').trim();
      if (code.isEmpty) continue;
      markets[code] = [
        for (final row in (market['artists'] as List? ?? const [])
            .whereType<Map<Object?, Object?>>())
          if ((row['id'] as String? ?? '').isNotEmpty &&
              (row['title'] as String? ?? '').trim().isNotEmpty)
            SearchHit.fromMap({...row, 'kind': 'artist'})
      ];
    }
    final names = <String, String>{
      for (final row in (response?['countries'] as List? ?? const [])
          .whereType<Map<Object?, Object?>>())
        if ((row['code'] as String? ?? '').isNotEmpty)
          row['code'] as String: (row['name'] as String? ?? '').trim()
    };
    return ChartArtists(markets: markets, countries: names);
  }

  static Future<List<DiscoverySection>> moodPage(MoodTile tile) async {
    if (!available) return const [];
    final response = await _channel.invokeMapMethod<Object?, Object?>(
        'moodPage', {'browseId': tile.browseId, 'params': tile.params});
    return _sections(response?['sections']);
  }

  static Future<RecommendationPage> recommendations(String videoId,
      {String? pageToken}) async {
    if (!available || videoId.isEmpty) return RecommendationPage(const []);
    final row = await _channel.invokeMapMethod<Object?, Object?>(
        'radio', {'videoId': videoId, 'pageToken': pageToken});
    return RecommendationPage(
        (row?['tracks'] as List? ?? const [])
            .whereType<Map<Object?, Object?>>()
            .map(songFromRow)
            .whereType<Song>(),
        nextPageToken: row?['nextPageToken'] as String?);
  }

  static Future<List<Song>> relatedTracks(String videoId) async {
    if (!available || videoId.isEmpty) return const [];
    try {
      final rows = await _channel
          .invokeListMethod<Object?>('relatedTracks', {'videoId': videoId});
      return (rows ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map(songFromRow)
          .whereType<Song>()
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<ProviderCollectionPage?> collection(
    String kind,
    String id, {
    String? pageToken,
  }) async {
    if (!available) return null;
    try {
      final row = await _channel.invokeMapMethod<Object?, Object?>(
        'collection',
        {'kind': kind, 'id': id, 'pageToken': pageToken},
      );
      if (row == null) return null;
      final tracks = (row['tracks'] as List<Object?>? ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map(songFromRow)
          .whereType<Song>()
          .toList();
      final sections = (row['sections'] as List<Object?>? ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map((section) {
            final items = (section['items'] as List<Object?>? ?? const [])
                .whereType<Map<Object?, Object?>>()
                .map(SearchHit.fromMap)
                .where((hit) => hit.title.isNotEmpty)
                .toList();
            return ProviderArtistSection(
                section['title'] as String? ?? '', items);
          })
          .where((section) => section.items.isNotEmpty)
          .toList();
      return ProviderCollectionPage(
        title: row['title'] as String? ?? kind,
        description: row['description'] as String? ?? '',
        subtitle: row['subtitle'] as String? ?? '',
        artist: row['artist'] as String?,
        artistId: row['artistId'] as String?,
        artworkUrl: row['artworkUrl'] as String?,
        tracks: tracks,
        sections: sections,
        nextPageToken: row['nextPageToken'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<List<AudioSourceCandidate>> resolve(
    Song song,
    Set<Uri> failed,
    bool highQuality, {
    String engine = 'innertubex',
  }) async {
    if (!available || song.videoId == null) return const [];
    try {
      final rows = await _channel.invokeListMethod<Object?>('resolve', {
        'videoId': song.videoId,
        if (engine != 'innertubex') 'engine': engine,
        'highQuality': highQuality,
        'explicit': song.explicit,
        'failedUrls': failed.map((uri) => uri.toString()).toList(),
      });
      return (rows ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map((row) {
            final rawHeaders = row['headers'];
            final headers = <String, String>{};
            if (rawHeaders is Map<Object?, Object?>) {
              for (final entry in rawHeaders.entries) {
                if (entry.key is String && entry.value is String) {
                  headers[entry.key! as String] = entry.value! as String;
                }
              }
            }
            final rawUrl = row['url'] as String?;
            if (rawUrl == null) return null;
            final rawExpiry = row['expiresAtMillis'];
            final expiresAt = rawExpiry is int
                ? DateTime.fromMillisecondsSinceEpoch(rawExpiry, isUtc: true)
                : null;
            final loudness = row['loudnessDb'];
            return AudioSourceCandidate(
              loudnessDb: loudness is num && loudness.isFinite
                  ? loudness.toDouble()
                  : null,
              uri: Uri.parse(rawUrl),
              container: row['container'] as String? ?? 'audio',
              codec: row['codec'] as String? ?? '',
              bitrate: row['bitrate'] as int? ?? 0,
              headers: headers,
              expiresAt: expiresAt,
              clientName: row['clientName'] as String?,
              profileId: row['profileId'] as String?,
              videoId: song.videoId,
              explicit: song.explicit,
              title: song.title,
              artist: song.artist,
              album: song.album,
              artworkUrl: song.artworkUrl,
            );
          })
          .whereType<AudioSourceCandidate>()
          .where((source) =>
              !failed.contains(source.uri) &&
              (source.expiresAt == null ||
                  source.expiresAt!.isAfter(DateTime.now().toUtc().add(
                        const Duration(seconds: 30),
                      ))))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> reportPlaybackFailure(
    AudioSourceCandidate source, {
    int? httpStatus,
  }) async {
    if (!available || source.profileId == null) return;
    try {
      await _channel.invokeMethod<void>('reportPlaybackFailure', {
        'videoId': source.videoId,
        'profileId': source.profileId,
        'explicit': source.explicit,
        'httpStatus': httpStatus,
      });
    } catch (_) {}
  }

  static Future<void> reportPlaybackSuccess(AudioSourceCandidate source) async {
    if (!available || source.profileId == null) return;
    try {
      await _channel.invokeMethod<void>('reportPlaybackSuccess', {
        'videoId': source.videoId,
        'profileId': source.profileId,
        'explicit': source.explicit,
      });
    } catch (_) {}
  }

  static int? httpStatusFrom(Object error) {
    final match =
        RegExp(r'(?:HTTP|code)\s*[: ]?\s*(\d{3})', caseSensitive: false)
            .firstMatch(error.toString());
    return int.tryParse(match?.group(1) ?? '');
  }

  static Song? songFromRow(Map<Object?, Object?> row) {
    final videoId = row['videoId'] as String? ?? row['id'] as String?;
    final title = row['title'] as String?;
    if (videoId == null || title == null) return null;
    return Song(
      'yt:$videoId',
      title,
      row['artist'] as String? ?? 'Unknown artist',
      row['album'] as String? ?? title,
      (row['duration'] as num?)?.toInt() ?? 0,
      videoId: videoId,
      artworkUrl: officialTrackArtwork(row['artworkUrl'] as String?),
      providerAlbumId: row['albumId'] as String?,
      providerArtistId: row['artistId'] as String?,
      providerArtists: ArtistCredit.listFromJson(row['artists']),
      providerPlaylistId: row['providerPlaylistId'] as String?,
      providerPlaylistName: row['providerPlaylistName'] as String?,
      explicit: row['explicit'] as bool? ?? false,
      musicVideoType: row['musicVideoType'] as String?,
    );
  }
}
