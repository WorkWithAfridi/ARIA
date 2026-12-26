part of '../../app/app.dart';

class LyricLine {
  const LyricLine(this.at, this.text);
  final Duration at;
  final String text;
}

/// Lines turn active this long after their timestamp: LRCLIB times can lead
/// the vocal slightly.
const lyricsLeadMilliseconds = 250;

/// The line being sung at [positionMs], with the lyrics shifted [offsetMs]
/// later (docs/LYRICS.md). Before the first line, the first.
int activeLyricLine(List<LyricLine> lines, int positionMs,
    {int offsetMs = 0}) {
  final at = positionMs - lyricsLeadMilliseconds - offsetMs;
  return max(0, lines.lastIndexWhere((line) => line.at.inMilliseconds <= at));
}

class TrackLyrics {
  const TrackLyrics({required this.lines, required this.synced});
  final List<LyricLine> lines;
  final bool synced;
}

/// Successful lyrics survive restarts; failed requests may be retried.
class LyricsRepository {
  LyricsRepository({http.Client? client}) : _client = client;
  final http.Client? _client;
  final Map<String, Future<TrackLyrics?>> _cache = {};

  static String metadataKey(Song song) =>
      jsonEncode([song.id, song.title, song.artist, song.album, song.duration]);

  Future<TrackLyrics?> forSong(Song song) {
    final key = metadataKey(song);
    return _cache.putIfAbsent(
        key,
        () => _load(song, key).then((lyrics) {
              if (lyrics == null) _cache.remove(key);
              return lyrics;
            }));
  }

  Future<TrackLyrics?> _load(Song song, String key) async {
    SharedPreferences? prefs;
    final storageKey = 'lyrics-v1:$key';
    try {
      prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw != null) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        final lines = (data['lines'] as List)
            .map((row) => LyricLine(
                Duration(milliseconds: row[0] as int), row[1] as String))
            .toList();
        if (lines.isNotEmpty)
          return TrackLyrics(lines: lines, synced: data['synced'] as bool);
      }
    } catch (_) {/* Damaged or unavailable storage must not block fetching. */}
    final lyrics = await _fetch(song);
    if (lyrics != null && prefs != null) {
      try {
        await prefs.setString(
            storageKey,
            jsonEncode({
              'synced': lyrics.synced,
              'lines': lyrics.lines
                  .map((line) => [line.at.inMilliseconds, line.text])
                  .toList(),
            }));
      } catch (_) {/* Lyrics remain usable if storage is unavailable. */}
    }
    return lyrics;
  }

  Future<TrackLyrics?> _fetch(Song song) async {
    final uri = Uri.https('lrclib.net', '/api/get', {
      'track_name': song.title,
      'artist_name': song.artist,
      'album_name': song.album,
      if (song.duration > 0) 'duration': '${song.duration}',
    });
    try {
      final response = await (_client?.get(uri, headers: const {
                'User-Agent': 'ARIA/1.0 (lyrics display)'
              }) ??
              http.get(uri, headers: const {
                'User-Agent': 'ARIA/1.0 (lyrics display)'
              }))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final synced =
          data[' syncedLyrics'] as String? ?? data['syncedLyrics'] as String?;
      final plain = data['plainLyrics'] as String?;
      final lrc = synced == null ? null : _parseLrc(synced);
      if (lrc != null && lrc.isNotEmpty)
        return TrackLyrics(lines: lrc, synced: true);
      if (plain == null || plain.trim().isEmpty) return null;
      return TrackLyrics(
          lines: plain
              .trim()
              .split('\n')
              .map((line) => LyricLine(Duration.zero, line.trim()))
              .where((line) => line.text.isNotEmpty)
              .toList(),
          synced: false);
    } catch (_) {
      return null;
    }
  }

  List<LyricLine> _parseLrc(String value) {
    final result = <LyricLine>[];
    final pattern = RegExp(r'\[(\d{2}):(\d{2})(?:\.(\d{1,3}))?\](.*)');
    for (final row in value.split('\n')) {
      final match = pattern.firstMatch(row);
      if (match == null) continue;
      final fraction = (match.group(3) ?? '0').padRight(3, '0');
      final ms = int.tryParse(fraction) ?? 0;
      final text = match.group(4)!.trim();
      if (text.isEmpty) continue;
      result.add(LyricLine(
          Duration(
              minutes: int.parse(match.group(1)!),
              seconds: int.parse(match.group(2)!),
              milliseconds: ms),
          text));
    }
    result.sort((a, b) => a.at.compareTo(b.at));
    return result;
  }
}
