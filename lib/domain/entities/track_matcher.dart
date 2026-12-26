part of '../domain.dart';

/// A song as another service lists it, before it is found on YouTube Music
/// (docs/TASTE_ENGINE.md, section 5).
@immutable
class SourceTrack {
  const SourceTrack(this.title, this.artists,
      {this.durationMs = 0,
      this.album = '',
      this.explicit = false,
      this.loose = false});
  final String title;
  final List<String> artists;
  final int durationMs;
  final String album;
  final bool explicit;

  /// From a typed "Artist – Title" line, where the two halves may be swapped.
  final bool loose;

  String get label =>
      artists.isEmpty ? title : '$title · ${artists.join(', ')}';
}

/// A playlist read from another service or from pasted text.
@immutable
class SourceTrackList {
  const SourceTrackList(this.title, this.tracks, {this.capped = false});
  final String title;
  final List<SourceTrack> tracks;

  /// The source only showed part of the list (Spotify's embed stops at 100).
  final bool capped;
}

enum MatchConfidence { sure, unsure, none }

/// The best YouTube Music song found for one [SourceTrack].
@immutable
class TrackMatch {
  const TrackMatch(this.source, this.song, this.score);
  final SourceTrack source;
  final Song? song;
  final double score;

  static const sureScore = .72, unsureScore = .5;

  MatchConfidence get confidence => song == null || score < unsureScore
      ? MatchConfidence.none
      : score >= sureScore
          ? MatchConfidence.sure
          : MatchConfidence.unsure;
}

/// Finds songs from other services on YouTube Music by comparing titles,
/// artists and durations. Pure: all text work, no network.
abstract final class TrackMatcher {
  static const titleWeight = .5, artistWeight = .35, durationWeight = .15;

  /// Words that mark a different recording than the original.
  static const variants = {
    'live',
    'cover',
    'karaoke',
    'instrumental',
    'acoustic',
    'remix',
    'sped',
    'slowed',
    'reverb',
    'nightcore',
    '8d',
    'lofi',
    'demo',
    'rehearsal',
  };

  /// Upload decorations that say nothing about the song.
  static final _noise = RegExp(
      r'\b(official\s+(music\s+)?(video|audio|visualizer|lyric\s+video)|lyric(s)?\s+video|lyrics|audio|visualizer|hd|4k|hq|mv|m/v)\b');

  /// Release tags that name the same recording ("Remastered 2011").
  static final _releaseTag = RegExp(
      r'remaster(ed)?|radio edit|single version|album version|original mix|'
      r'mono|stereo|deluxe|bonus track|explicit|clean|from .+|\d{4} version');

  static const _accents = {
    'à': 'a',
    'á': 'a',
    'â': 'a',
    'ã': 'a',
    'ä': 'a',
    'å': 'a',
    'æ': 'ae',
    'ç': 'c',
    'è': 'e',
    'é': 'e',
    'ê': 'e',
    'ë': 'e',
    'ì': 'i',
    'í': 'i',
    'î': 'i',
    'ï': 'i',
    'ñ': 'n',
    'ò': 'o',
    'ó': 'o',
    'ô': 'o',
    'õ': 'o',
    'ö': 'o',
    'ø': 'o',
    'ù': 'u',
    'ú': 'u',
    'û': 'u',
    'ü': 'u',
    'ý': 'y',
    'ÿ': 'y',
    'ß': 'ss',
    'œ': 'oe',
    'ł': 'l',
    'ś': 's',
    'š': 's',
    'ž': 'z',
    'ź': 'z',
    'ż': 'z',
    'č': 'c',
    'ć': 'c',
    'ř': 'r',
    'ğ': 'g',
    'ı': 'i',
    'ş': 's',
    '’': "'",
    '‘': "'",
  };

  static String fold(String text) {
    final lower = text.toLowerCase().replaceAll('\u00a0', ' ');
    final buffer = StringBuffer();
    for (final rune in lower.runes) {
      final char = String.fromCharCode(rune);
      buffer.write(_accents[char] ?? char);
    }
    return buffer.toString().replaceAll('&', ' and ').replaceAll("'", '');
  }

  static final _separator = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

  static Set<String> tokens(String text) =>
      fold(text).split(_separator).where((part) => part.isNotEmpty).toSet();

  /// The core title: no featured artists, release tags or upload noise.
  static String cleanTitle(String title) {
    var text = fold(title);
    // Bracketed parts: drop features and release tags, keep the rest
    // ("(Live)" must stay so the variant check sees it).
    text = text.replaceAllMapped(RegExp(r'[(\[]([^)\]]*)[)\]]'), (m) {
      final inner = m.group(1)!.trim();
      if (RegExp(r'^(feat\.?|ft\.?|featuring|with)\b').hasMatch(inner) ||
          _releaseTag.hasMatch(inner) ||
          _noise.hasMatch(inner)) {
        return ' ';
      }
      return ' $inner ';
    });
    // " - Remastered 2011", " - Radio Edit".
    text = text.replaceAllMapped(RegExp(r'\s[-–—]\s(.+)$'), (m) {
      return _releaseTag.hasMatch(m.group(1)!) ? '' : m.group(0)!;
    });
    text = text.replaceAll(RegExp(r'\b(feat\.?|ft\.?|featuring)\s.+$'), '');
    return text.replaceAll(_noise, ' ').trim();
  }

  /// Splits "A, B feat. C" into artist names. "&" stays inside a name
  /// ("Derek & The Dominos"); Spotify separates artists with commas.
  static List<String> splitArtists(String text) => text
      .replaceAll('\u00a0', ' ')
      .split(RegExp(r',|;|\s(?:feat\.?|ft\.?|featuring|x|vs\.?)\s',
          caseSensitive: false))
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();

  static double _dice(Set<String> a, Set<String> b) {
    if (a.isEmpty || b.isEmpty) return 0;
    final common = a.intersection(b).length;
    return 2 * common / (a.length + b.length);
  }

  /// 0..1 (with penalties possibly below 0): how likely [candidate] is the
  /// same recording as [source].
  static double score(SourceTrack source, Song candidate) {
    if (!source.loose) return _score(source, candidate);
    // A typed line may be "Title – Artist" as well as "Artist – Title".
    final swapped = SourceTrack(
        source.artists.isEmpty ? source.title : source.artists.first,
        [source.title],
        durationMs: source.durationMs);
    return max(_score(source, candidate), _score(swapped, candidate));
  }

  static double _score(SourceTrack source, Song candidate) {
    final sourceTitle = tokens(cleanTitle(source.title));
    final candidateArtist = tokens(candidate.artist);
    // Video uploads often put the artist in the title ("Artist - Song").
    final candidateTitle = tokens(cleanTitle(candidate.title))
        .difference(candidateArtist.length > 1 ? candidateArtist : const {});
    final title = max(
        _dice(sourceTitle, candidateTitle),
        sourceTitle.isNotEmpty &&
                candidateTitle.containsAll(sourceTitle) &&
                candidateTitle.length <= sourceTitle.length + 2
            ? .9
            : 0.0);

    double artist = 0;
    if (source.artists.isEmpty) {
      artist = .5;
    } else {
      final everywhere = {
        ...candidateArtist,
        ...tokens(candidate.title),
      };
      final primary = tokens(source.artists.first);
      final found = primary.isEmpty
          ? 0.0
          : primary.intersection(everywhere).length / primary.length;
      final others =
          source.artists.skip(1).map(tokens).where((t) => t.isNotEmpty);
      final extra = others.isEmpty
          ? 0.0
          : others
                  .where(
                      (t) => t.intersection(everywhere).length * 2 >= t.length)
                  .length /
              others.length;
      artist = min(1.0, found * .85 + extra * .15 + (found == 1 ? .15 : 0));
    }

    final sourceSeconds = source.durationMs / 1000;
    final double duration;
    if (sourceSeconds <= 0 || candidate.duration <= 0) {
      duration = .5;
    } else {
      final gap = (sourceSeconds - candidate.duration).abs();
      duration = gap <= 3
          ? 1
          : gap >= 20
              ? 0
              : 1 - (gap - 3) / 17;
    }

    final sourceWords = tokens(source.title);
    final candidateWords = tokens(candidate.title);
    var penalty = 0.0;
    for (final word in variants) {
      final inCandidate = candidateWords.contains(word);
      final inSource = sourceWords.contains(word);
      if (inCandidate && !inSource) penalty += .25;
      if (inSource && !inCandidate) penalty += .15;
    }
    final explicitBonus = source.explicit && candidate.explicit ? .02 : 0.0;
    return titleWeight * title +
        artistWeight * artist +
        durationWeight * duration -
        min(.5, penalty) +
        explicitBonus;
  }

  /// The best of [candidates] for [source], or a no-match.
  static TrackMatch best(SourceTrack source, Iterable<Song> candidates) {
    Song? best;
    var bestScore = double.negativeInfinity;
    for (final song in candidates) {
      if (song.videoId?.trim().isNotEmpty != true) continue;
      final value = score(source, song);
      if (value > bestScore) {
        best = song;
        bestScore = value;
      }
    }
    return best == null
        ? TrackMatch(source, null, 0)
        : TrackMatch(source, best, bestScore);
  }

  /// The search query for [source] on YouTube Music.
  static String query(SourceTrack source) {
    final title = cleanTitle(source.title);
    final artist = source.artists.isEmpty ? '' : source.artists.first;
    return '${title.isEmpty ? source.title : title} $artist'.trim();
  }
}

/// Reads a pasted list: a CSV export (Exportify and similar, with a header
/// row) or one song per line as "Artist – Title". Blank lines, numbering and
/// comments are skipped.
SourceTrackList parsePastedTrackList(String text, {String title = ''}) {
  final lines = const LineSplitter()
      .convert(text.replaceAll('\r', ''))
      .where((line) => line.trim().isNotEmpty)
      .toList();
  if (lines.isEmpty) return SourceTrackList(title, const []);
  final header =
      _csvRow(lines.first).map((cell) => cell.toLowerCase().trim()).toList();
  int column(List<String> names) =>
      header.indexWhere((cell) => names.any((name) => cell == name));
  final titleColumn = column(['track name', 'title', 'name', 'song', 'track']);
  final artistColumn =
      column(['artist name(s)', 'artist name', 'artists', 'artist']);
  if (titleColumn >= 0 && artistColumn >= 0) {
    final durationColumn =
        column(['track duration (ms)', 'duration (ms)', 'duration_ms']);
    final albumColumn = column(['album name', 'album']);
    final explicitColumn = column(['explicit']);
    final tracks = <SourceTrack>[];
    for (final line in lines.skip(1)) {
      final row = _csvRow(line);
      String cell(int index) =>
          index >= 0 && index < row.length ? row[index].trim() : '';
      final name = cell(titleColumn);
      if (name.isEmpty) continue;
      tracks.add(SourceTrack(
          name, TrackMatcher.splitArtists(cell(artistColumn)),
          durationMs: int.tryParse(cell(durationColumn)) ?? 0,
          album: cell(albumColumn),
          explicit: cell(explicitColumn).toLowerCase() == 'true'));
    }
    return SourceTrackList(title, tracks);
  }
  final tracks = <SourceTrack>[];
  for (var line in lines) {
    line = line.trim();
    if (line.startsWith('#') || line.startsWith('//')) continue;
    line = line.replaceFirst(RegExp(r'^\d+\s*[.)]\s*'), '');
    final dash = RegExp(r'\s[-–—]\s').firstMatch(line);
    final by = RegExp(r'\s+by\s+', caseSensitive: false).firstMatch(line);
    if (dash != null) {
      tracks.add(SourceTrack(line.substring(dash.end).trim(),
          TrackMatcher.splitArtists(line.substring(0, dash.start)),
          loose: true));
    } else if (by != null) {
      tracks.add(SourceTrack(line.substring(0, by.start).trim(),
          TrackMatcher.splitArtists(line.substring(by.end))));
    } else {
      tracks.add(SourceTrack(line, const []));
    }
  }
  return SourceTrackList(title, tracks);
}

/// One CSV row with quoted fields and doubled quotes.
List<String> _csvRow(String line) {
  final cells = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < line.length; i++) {
    final char = line[i];
    if (quoted) {
      if (char == '"') {
        if (i + 1 < line.length && line[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        cell.write(char);
      }
    } else if (char == '"') {
      quoted = true;
    } else if (char == ',') {
      cells.add(cell.toString());
      cell.clear();
    } else {
      cell.write(char);
    }
  }
  cells.add(cell.toString());
  return cells;
}
