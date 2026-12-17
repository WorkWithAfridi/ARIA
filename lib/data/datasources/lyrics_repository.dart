part of '../../app/app.dart';

class LyricLine {
  const LyricLine(this.at, this.text);
  final Duration at;
  final String text;
}

class TrackLyrics {
  const TrackLyrics({required this.lines, required this.synced});
  final List<LyricLine> lines;
  final bool synced;
}

/// LRCLIB is a free, keyless community lyrics catalog. Cache both hits and
/// misses per track for this app session to avoid repeated requests on rebuilds.
class LyricsRepository {
  final Map<String, Future<TrackLyrics?>> _cache = {};

  Future<TrackLyrics?> forSong(Song song) =>
      _cache.putIfAbsent(song.id, () => _fetch(song));

  Future<TrackLyrics?> _fetch(Song song) async {
    final uri = Uri.https('lrclib.net', '/api/get', {
      'track_name': song.title,
      'artist_name': song.artist,
      'album_name': song.album,
      if (song.duration > 0) 'duration': '${song.duration}',
    });
    try {
      final response = await http.get(uri, headers: const {
        'User-Agent': 'Stillwave/1.0 (lyrics display)'
      }).timeout(const Duration(seconds: 8));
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
