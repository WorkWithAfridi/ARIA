import '../../domain/domain.dart';

final _identities = Expando<String>('songIdentity');
final _versions = Expando<Set<String>>('songVersions');

final _brackets = RegExp(r'\s*[\(\[\{][^\)\]\}]*[\)\]\}]');
final _versionWords = RegExp(
    r'sped ?up|slowed|reverb|nightcore|\b8d\b|lyrics?|official|video|audio|'
    r'visuali[sz]er|remaster|\bmix\b|remix|\blive\b|acoustic|karaoke|'
    r'instrumental|cover|version|edit\b|\bfeat\b|\bft\b|\bfeaturing\b|\bhd\b|'
    r'\bhq\b|\b4k\b|\bprod\b|\bwith\b|from ',
    caseSensitive: false);
final _featTail =
    RegExp(r'\s+(?:feat\.?|ft\.?|featuring)\s.*$', caseSensitive: false);
final _nonWord = RegExp(r'[^\p{L}\p{N}\p{M}]+', unicode: true);

String _squash(String value) =>
    value.toLowerCase().replaceAll(_nonWord, '').trim();

/// One key for every upload of a recording: the audio track, its video, a
/// "lyrics" or "slowed" copy and a remaster all share it. Built from the
/// title without version notes plus the lead artist. Used on every surface,
/// so a song never appears twice under two ids.
String songIdentity(Song song) => _identities[song] ??= _identity(song);

String _identity(Song song) {
  final credits = song.artistCredits;
  var artist = credits.isEmpty ? song.artist : credits.first.name;
  var title = song.title.replaceAllMapped(_brackets, (match) {
    // "(I Can't Get No) Satisfaction" keeps its words; "(Official Video)"
    // goes.
    final text = match[0]!;
    return _versionWords.hasMatch(text) ? '' : text;
  });
  // Uploads such as "Tum Hi Ho | Aashiqui 2 | Full Video".
  final bar = title.indexOf('|');
  if (bar > 1) title = title.substring(0, bar);
  title = title.replaceAll(_featTail, '');
  final dash = title.indexOf(' - ');
  if (dash > 0) {
    final left = title.substring(0, dash), right = title.substring(dash + 3);
    final leftKey = _squash(left), artistKey = _squash(artist);
    if (_versionWords.hasMatch(right) && !_versionWords.hasMatch(left)) {
      title = left;
    } else if (artistKey.isEmpty ||
        leftKey.contains(artistKey) ||
        artistKey.contains(leftKey) ||
        (song.musicVideoType?.contains('ATV') != true &&
            song.musicVideoType != null)) {
      // A video titled "Artist - Title", often from a label's channel.
      title = right;
      artist = left.split(RegExp(r'\s*(?:,|&|\bx\b|\bfeat)\s*')).first;
    }
  }
  final key = _squash(title);
  if (key.isEmpty) return song.id;
  return '$key|${_squash(artist)}';
}

const _versionTags = {
  'slowed': r'slowed|reverb',
  'sped': r'sped ?up|nightcore',
  'live': r'[\(\[\-–][^\)\]]*\blive\b',
  'remix': r'remix|\brmx\b|mashup',
  'cover': r'[\(\[\-–][^\)\]]*\bcover\b|\bcover by\b',
  'karaoke': r'karaoke|instrumental|backing track',
  '8d': r'\b8d\b',
};
final _versionTests = {
  for (final entry in _versionTags.entries)
    entry.key: RegExp(entry.value, caseSensitive: false)
};

/// Which alternative versions [song] is: `slowed`, `sped`, `live`, `remix`,
/// `cover`, `karaoke` or `8d`. Empty for an ordinary recording.
Set<String> songVersions(Song song) => _versions[song] ??= {
      for (final entry in _versionTests.entries)
        if (entry.value.hasMatch(song.title)) entry.key
    };

final _notASong = RegExp(
    r'(full album|podcast|episode|\blive stream\b|1 hour|10 hours|\bhour loop\b|mix 20\d\d|compilation|playlist|jukebox)',
    caseSensitive: false);

/// A playable song of normal length, not a podcast, mix or loop.
bool isSongLike(Song song) {
  if (song.title.trim().isEmpty) return false;
  if (song.duration > 0 && (song.duration < 60 || song.duration > 720)) {
    return false;
  }
  final type = song.musicVideoType?.toLowerCase() ?? '';
  if (type.contains('podcast') || type.contains('episode')) return false;
  return !_notASong.hasMatch(song.title);
}
