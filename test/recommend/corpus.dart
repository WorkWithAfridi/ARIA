import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:aria/app/recommend/recommend.dart';
import 'package:aria/domain/domain.dart';

/// A public playlist: five of its songs are the "session", their radios are
/// what the app would have fetched, and the rest are the right answers.
class CorpusPlaylist {
  CorpusPlaylist(this.query, this.tracks, this.seeds, this.radios);
  final String query;
  final List<Song> tracks, seeds;
  final List<List<Song>> radios;

  late final Set<String> seedKeys = {for (final s in seeds) songIdentity(s)};
  late final Set<String> answers = {for (final s in tracks) songIdentity(s)}
    ..removeAll(seedKeys);

  CandidateList radio(int i, {double weight = 1}) =>
      CandidateList(seeds[i].id, radios[i], seed: seeds[i], weight: weight);
}

/// See tool/rec_eval/README.md for how the file is made.
List<CorpusPlaylist> loadCorpus() {
  final raw = jsonDecode(utf8.decode(
          gzip.decode(File('test/recommend/corpus.json.gz').readAsBytesSync())))
      as Map;
  final songs = [
    for (final row in raw['songs'] as List)
      Song(row[0] as String, row[1] as String, row[2] as String, '',
          (row[4] as num).toInt(),
          videoId: row[0] as String,
          musicVideoType:
              row[3] == 1 ? 'MUSIC_VIDEO_TYPE_ATV' : 'MUSIC_VIDEO_TYPE_OMV')
  ];
  List<Song> read(Object? ids) =>
      [for (final i in ids as List) songs[i as int]];
  return [
    for (final row in raw['playlists'] as List)
      CorpusPlaylist(row['q'] as String, read(row['tracks']),
          read(row['seeds']), [for (final r in row['radios'] as List) read(r)])
  ];
}

/// Share of the first [k] songs that belong to the playlist.
double precision(Iterable<Song> picks, CorpusPlaylist playlist, [int k = 20]) =>
    picks
        .take(k)
        .where((s) => playlist.answers.contains(songIdentity(s)))
        .length /
    k;

double mean(Iterable<double> values) =>
    values.reduce((a, b) => a + b) / values.length;

/// The 95% interval of the mean difference, by resampling playlists.
(double, double) interval(List<double> a, List<double> b) {
  final random = Random(1);
  final diff = [for (var i = 0; i < a.length; i++) a[i] - b[i]];
  final means = [
    for (var n = 0; n < 2000; n++)
      mean([for (final _ in diff) diff[random.nextInt(diff.length)]])
  ]..sort();
  return (means[50], means[1950]);
}
