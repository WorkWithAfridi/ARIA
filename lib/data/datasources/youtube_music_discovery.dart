part of '../../app/app.dart';

/// Reads public YouTube Music browse shelves without an API key.
///
/// YouTube Music's browse API is undocumented and can change. Search-based
/// shelves remain as a graceful fallback when a browse response changes.
class YoutubeMusicDiscovery {
  YoutubeMusicDiscovery({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;
  static const _endpoint =
      'https://music.youtube.com/youtubei/v1/browse?prettyPrint=false';
  static const _searchEndpoint =
      'https://music.youtube.com/youtubei/v1/search?prettyPrint=false';
  static const _clientVersion = '1.20250414.01.00';
  static const _headers = {
    'Content-Type': 'application/json',
    'Origin': 'https://music.youtube.com',
    'Referer': 'https://music.youtube.com/',
  };

  Future<Map<String, dynamic>> _browse(String browseId) async {
    final response = await _client
        .post(Uri.parse(_endpoint),
            headers: _headers,
            body: jsonEncode({
              'browseId': browseId,
              'context': {
                'client': {
                  'clientName': 'WEB_REMIX',
                  'clientVersion': _clientVersion,
                  'hl': 'en',
                  'gl': 'BD',
                  'platform': 'DESKTOP',
                },
                'user': {'lockedSafetyMode': false},
                'request': {'useSsl': true},
              },
            }))
        .timeout(const Duration(seconds: 12));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('Browse returned ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Unexpected browse response');
    }
    return decoded;
  }

  Future<Map<String, dynamic>> _search(String query) async {
    final response = await _client
        .post(Uri.parse(_searchEndpoint),
            headers: _headers,
            body: jsonEncode({
              'query': query,
              'context': {
                'client': {
                  'clientName': 'WEB_REMIX',
                  'clientVersion': _clientVersion,
                  'hl': 'en',
                  'gl': 'BD',
                  'platform': 'DESKTOP',
                },
                'user': {'lockedSafetyMode': false},
                'request': {'useSsl': true},
              },
            }))
        .timeout(const Duration(seconds: 12));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('Search returned ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Unexpected search response');
    }
    return decoded;
  }

  Future<List<Song>> searchTracks(String query) async {
    final data = await _search(query.trim());
    final found = <Song>[];
    _collectTrackRows(data, found);
    final seen = <String>{};
    return found.where((song) => seen.add(song.id)).take(30).toList();
  }

  void _collectTrackRows(Object? node, List<Song> output) {
    if (node is List) {
      for (final value in node) {
        _collectTrackRows(value, output);
      }
    } else if (node is Map) {
      if (node.containsKey('musicResponsiveListItemRenderer')) {
        final song = _trackFromRenderer(node);
        if (song != null) output.add(song);
      }
      for (final value in node.values) {
        _collectTrackRows(value, output);
      }
    }
  }

  Future<List<DiscoverySection>> fetchBrowseSections(String browseId) async {
    final data = await _browse(browseId);
    final sections = <DiscoverySection>[];
    _collectSections(data, sections);
    final playable =
        sections.where((section) => section.tracks.isNotEmpty).toList();
    if (playable.isNotEmpty) return playable;

    // Home and Explore commonly contain playlist/album cards rather than
    // track rows. Follow a small number of those cards to turn them into
    // playable track shelves without making an unbounded request fan-out.
    final collections = <(String, String)>[];
    _collectCollectionRefs(data, collections);
    final expanded = <DiscoverySection>[];
    for (final collection in collections.take(3)) {
      try {
        final page = await _browse(collection.$1);
        final tracks = <DiscoverySection>[];
        _collectSections(page, tracks);
        final songs = tracks.expand((section) => section.tracks).toList();
        if (songs.isNotEmpty) {
          expanded.add(DiscoverySection(
              'collection:${collection.$1}', collection.$2, songs));
        }
      } catch (_) {
        // Another shelf or the repository's search fallback may still work.
      }
    }
    return expanded;
  }

  void _collectCollectionRefs(Object? node, List<(String, String)> output) {
    if (node is List) {
      for (final value in node) {
        _collectCollectionRefs(value, output);
      }
    } else if (node is Map) {
      final card = node['musicTwoRowItemRenderer'];
      if (card is Map) {
        final endpoint = card['navigationEndpoint'];
        final browse = endpoint is Map ? endpoint['browseEndpoint'] : null;
        final id = browse is Map ? browse['browseId'] : null;
        final title = _text(card['title']);
        if (id is String && id.isNotEmpty && title.isNotEmpty) {
          output.add((id, title));
        }
      }
      for (final value in node.values) {
        _collectCollectionRefs(value, output);
      }
    }
  }

  void _collectSections(Object? node, List<DiscoverySection> output) {
    if (node is List) {
      for (final child in node) {
        _collectSections(child, output);
      }
      return;
    }
    if (node is! Map) return;
    final carousel = node['musicCarouselShelfRenderer'];
    final shelf = node['musicShelfRenderer'];
    final playlistShelf = node['musicPlaylistShelfRenderer'];
    final renderer = carousel is Map
        ? carousel
        : shelf is Map
            ? shelf
            : playlistShelf is Map
                ? playlistShelf
                : null;
    if (renderer != null) {
      final title = _headerTitle(renderer['header']).trim();
      final contents = renderer['contents'];
      if (title.isNotEmpty && contents is List) {
        final tracks =
            contents.map(_trackFromRenderer).whereType<Song>().toList();
        if (tracks.isNotEmpty) {
          output.add(DiscoverySection(
              'ytm:${title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}',
              title,
              tracks));
        }
      }
    }
    for (final value in node.values) {
      _collectSections(value, output);
    }
  }

  String _headerTitle(Object? header) {
    if (header is List) {
      for (final value in header) {
        final title = _headerTitle(value);
        if (title.isNotEmpty) return title;
      }
    } else if (header is Map) {
      for (final entry in header.entries) {
        if (entry.key == 'title') {
          final title = _text(entry.value);
          if (title.isNotEmpty) return title;
        }
      }
      for (final value in header.values) {
        final title = _headerTitle(value);
        if (title.isNotEmpty) return title;
      }
    }
    return '';
  }

  Song? _trackFromRenderer(Object? value) {
    if (value is! Map) return null;
    final item = value['musicResponsiveListItemRenderer'];
    if (item is! Map) return null;
    final id = _findVideoId(item);
    final title = _firstColumn(item).trim();
    if (id == null || title.isEmpty) return null;
    final columns = item['flexColumns'];
    final artist = columns is List && columns.length > 1
        ? _columnText(columns[1])
            .split('•')
            .map((value) => value.trim())
            .firstWhere(
                (value) =>
                    value.isNotEmpty &&
                    !const {'song', 'video', 'episode'}
                        .contains(value.toLowerCase()) &&
                    !_durationPattern.hasMatch(value),
                orElse: () => 'YouTube Music')
        : 'YouTube Music';
    final artwork = _findThumbnail(item);
    final duration = _duration(item);
    return Song('yt:$id', title, artist.isEmpty ? 'YouTube Music' : artist,
        title, const Color(0xFF24373B), Icons.music_note, duration,
        videoId: id, artworkUrl: officialTrackArtwork(artwork));
  }

  String? _findVideoId(Object? node) {
    if (node is List) {
      for (final item in node) {
        final found = _findVideoId(item);
        if (found != null) return found;
      }
    } else if (node is Map) {
      final direct = node['videoId'];
      if (direct is String && direct.isNotEmpty) return direct;
      for (final item in node.values) {
        final found = _findVideoId(item);
        if (found != null) return found;
      }
    }
    return null;
  }

  String _firstColumn(Map item) {
    final columns = item['flexColumns'];
    return columns is List && columns.isNotEmpty
        ? _columnText(columns.first)
        : '';
  }

  String _columnText(Object? column) {
    if (column is! Map) return '';
    final flex = column['musicResponsiveListItemFlexColumnRenderer'];
    return flex is Map ? _text(flex['text']) : '';
  }

  String _text(Object? node) {
    if (node is! Map) return '';
    final runs = node['runs'];
    if (runs is List) {
      return runs
          .whereType<Map>()
          .map((run) => run['text'])
          .whereType<String>()
          .join();
    }
    return node['simpleText'] is String ? node['simpleText'] as String : '';
  }

  String? _findThumbnail(Object? node) {
    if (node is List) {
      for (final item in node.reversed) {
        final found = _findThumbnail(item);
        if (found != null) return found;
      }
    } else if (node is Map) {
      final thumbnails = node['thumbnails'];
      if (thumbnails is List && thumbnails.isNotEmpty) {
        final last = thumbnails.last;
        if (last is Map && last['url'] is String) return last['url'] as String;
      }
      for (final item in node.values) {
        final found = _findThumbnail(item);
        if (found != null) return found;
      }
    }
    return null;
  }

  static final _durationPattern = RegExp(r'^\d{1,2}:\d{2}(?::\d{2})?$');

  int _duration(Map item) {
    final durations = <String>[];
    void scan(Object? node) {
      if (node is List) {
        for (final value in node) scan(value);
      } else if (node is Map) {
        final text = node['text'];
        if (text is String && _durationPattern.hasMatch(text.trim())) {
          durations.add(text.trim());
        }
        for (final value in node.values) scan(value);
      }
    }

    scan(item['fixedColumns']);
    final columns = item['flexColumns'];
    if (durations.isEmpty && columns is List) scan(columns.skip(1).toList());
    if (durations.isEmpty) return 0;
    final parts = durations.first.split(':').map(int.tryParse).toList();
    if (parts.any((part) => part == null)) return 0;
    return parts.length == 3
        ? parts[0]! * 3600 + parts[1]! * 60 + parts[2]!
        : parts[0]! * 60 + parts[1]!;
  }

  void close() => _client.close();
}
