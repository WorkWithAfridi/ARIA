part of '../../app/app.dart';

/// Reads a public Spotify playlist or album from its embed page
/// (docs/TASTE_ENGINE.md, section 5). No account, no API key.
///
/// The embed page carries the list as JSON in `__NEXT_DATA__`
/// (`props.pageProps.state.data.entity.trackList`: title, `subtitle` with
/// artists separated by ",\u00a0", duration in ms, `isExplicit`). It shows at
/// most 100 songs. Checked 2026-12-24; the page can change, so every field is
/// optional and a missing list is reported as a failure, never guessed.
class SpotifyEmbedSource {
  SpotifyEmbedSource({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  static const embedLimit = 100;
  static const timeout = Duration(seconds: 20);

  Future<SourceTrackList> load(PlaylistImportLink link) async {
    final type =
        link.kind == PlaylistImportKind.spotifyAlbum ? 'album' : 'playlist';
    final response = await _client.get(
        Uri.https('open.spotify.com', '/embed/$type/${link.id}'),
        headers: const {
          'Accept': 'text/html',
          'User-Agent': 'Mozilla/5.0 (compatible; Stillwave)',
        }).timeout(timeout);
    if (response.statusCode != 200) {
      throw StateError('Spotify returned ${response.statusCode}');
    }
    final list = parseSpotifyEmbed(utf8.decode(response.bodyBytes));
    if (list == null) throw const FormatException('No track list');
    return list;
  }

  void close() => _client.close();
}

/// Extracts the track list from a Spotify embed page; null when the page has
/// none (private, removed, or a changed page layout).
SourceTrackList? parseSpotifyEmbed(String html) {
  final match = RegExp(
          r'<script id="__NEXT_DATA__" type="application/json">(.*?)</script>',
          dotAll: true)
      .firstMatch(html);
  if (match == null) return null;
  Object? data;
  try {
    data = jsonDecode(match.group(1)!);
  } catch (_) {
    return null;
  }
  Object? at(Object? node, List<String> path) {
    for (final key in path) {
      if (node is! Map) return null;
      node = node[key];
    }
    return node;
  }

  final entity =
      at(data, const ['props', 'pageProps', 'state', 'data', 'entity']);
  final rows = at(entity, const ['trackList']);
  if (rows is! List) return null;
  final tracks = <SourceTrack>[];
  for (final row in rows) {
    if (row is! Map) continue;
    if (row['entityType'] != null && row['entityType'] != 'track') continue;
    final title = row['title']?.toString().trim() ?? '';
    if (title.isEmpty) continue;
    tracks.add(SourceTrack(
        title, TrackMatcher.splitArtists(row['subtitle']?.toString() ?? ''),
        durationMs: (row['duration'] as num?)?.toInt() ?? 0,
        explicit: row['isExplicit'] == true));
  }
  final name = (at(entity, const ['name']) ?? at(entity, const ['title']))
          ?.toString()
          .trim() ??
      '';
  return SourceTrackList(name, tracks,
      capped: at(entity, const ['type']) != 'album' &&
          rows.length >= SpotifyEmbedSource.embedLimit);
}
