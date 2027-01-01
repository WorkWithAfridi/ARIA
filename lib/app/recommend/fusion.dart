import '../../domain/domain.dart';
import 'identity.dart';

/// One ranked list of candidates: a song's radio, its Related page, the
/// listener's own library.
class CandidateList {
  const CandidateList(this.key, this.songs,
      {this.source = CandidateSource.radio, this.seed, this.weight = 1});
  final String key;
  final String source;

  /// The song this list was built from, when there is one.
  final Song? seed;
  final double weight;

  /// Best first.
  final List<Song> songs;
}

/// Where a candidate came from. Plain strings, because they are saved with
/// listens and older values must stay readable.
abstract final class CandidateSource {
  static const radio = 'radio';
  static const related = 'related';
  static const library = 'library';
  static const taste = 'taste';
  static const offline = 'offline';
}

/// A candidate with the lists that offered it.
class BlendedSong {
  BlendedSong(this.song);
  Song song;
  double score = 0;

  /// [score] scaled so the best candidate is 1.
  double blend = 0;

  /// The lists that offered it, strongest vote first.
  final List<CandidateList> votes = [];
  final List<double> _shares = [];

  CandidateList get strongest => votes.first;

  void _add(CandidateList list, double share) {
    score += share;
    var at = 0;
    while (at < _shares.length && _shares[at] >= share) {
      at++;
    }
    votes.insert(at, list);
    _shares.insert(at, share);
  }
}

/// Reciprocal rank fusion: a song earns `weight / (k + rank)` from every
/// list it appears in, so songs several lists agree on rise to the top. On
/// real playlists this beat following one radio by a wide margin
/// (docs/RECOMMENDER.md §3).
abstract final class RankFusion {
  static const k = 60;

  static List<BlendedSong> blend(Iterable<CandidateList> lists) {
    final merged = <String, BlendedSong>{};
    for (final list in lists) {
      if (list.weight <= 0) continue;
      final inList = <String>{};
      var rank = 0;
      for (final song in list.songs) {
        final key = songIdentity(song);
        if (!inList.add(key)) continue;
        final entry = merged.putIfAbsent(key, () => BlendedSong(song));
        entry._add(list, list.weight / (k + rank));
        rank++;
        // Prefer the plain audio track over a video of the same song.
        if (_isTrack(song) && !_isTrack(entry.song)) entry.song = song;
      }
    }
    final result = merged.values.toList();
    final order = {for (var i = 0; i < result.length; i++) result[i]: i};
    result.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      return byScore != 0 ? byScore : order[a]!.compareTo(order[b]!);
    });
    final top = result.isEmpty ? 1.0 : result.first.score;
    for (final entry in result) {
      entry.blend = entry.score / top;
    }
    return result;
  }

  static bool _isTrack(Song song) =>
      song.isLocal || song.musicVideoType?.contains('ATV') == true;
}
