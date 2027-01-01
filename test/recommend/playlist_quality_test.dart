import 'package:aria/app/recommend/recommend.dart';
import 'package:aria/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

import 'corpus.dart';

String _pc(double v) => (100 * v).toStringAsFixed(1).padLeft(5);

/// Does the engine find songs that belong together? Scored on public
/// playlists with the app's real code (docs/RECOMMENDER.md §6).
void main() {
  final corpus = loadCorpus();
  final view = ListenerView(ranker: RecRanker());

  List<Song> plan(List<CandidateList> lists, Set<String> exclude,
          {int count = 20}) =>
      [
        for (final p in QueuePlanner.plan(QueueRequest(
            lists: lists, listener: view, count: count, exclude: exclude)))
          p.song
      ];

  test('blended radios beat one radio', () {
    final rows = <String, List<double>>{};
    void add(String name, double value) =>
        rows.putIfAbsent(name, () => []).add(value);
    for (final p in corpus) {
      add(
          'one radio',
          mean([
            for (final r in p.radios)
              precision(
                  r.where((s) => !p.seedKeys.contains(songIdentity(s))), p)
          ]));
      for (final n in [2, 3, 5]) {
        final blend = RankFusion.blend([for (var i = 0; i < n; i++) p.radio(i)])
            .map((b) => b.song)
            .where((s) => !p.seedKeys.contains(songIdentity(s)));
        add('$n blended', precision(blend, p));
      }
      final lists = [for (var i = 0; i < 5; i++) p.radio(i)];
      add('queue plan (5)', precision(plan(lists, p.seedKeys), p));
    }
    rows.forEach((name, v) => printOnFailure('$name ${_pc(mean(v))}%'));
    final gain = interval(rows['5 blended']!, rows['one radio']!);
    final planGain = interval(rows['queue plan (5)']!, rows['one radio']!);
    // ignore: avoid_print
    print('${corpus.length} playlists, first 20: '
        '${rows.entries.map((e) => '${e.key} ${_pc(mean(e.value))}%').join(', ')}'
        ' | blend gain ${_pc(gain.$1)}..${_pc(gain.$2)}'
        ' | plan gain ${_pc(planGain.$1)}..${_pc(planGain.$2)}');
    expect(mean(rows['5 blended']!), greaterThan(.25));
    expect(gain.$1, greaterThan(.06));
    expect(planGain.$1, greaterThan(.04));
  });

  test('one stray song does not take over', () {
    final blended = <double>[], stray = <double>[];
    for (var i = 0; i < corpus.length; i++) {
      final p = corpus[i], other = corpus[(i + 37) % corpus.length];
      final lists = [for (var k = 0; k < 4; k++) p.radio(k), other.radio(0)];
      blended
          .add(precision(plan(lists, {...p.seedKeys, ...other.seedKeys}), p));
      stray.add(precision(other.radios[0], p));
    }
    // ignore: avoid_print
    print(
        'stray: blended ${_pc(mean(blended))}%, followed ${_pc(mean(stray))}%');
    expect(mean(blended), greaterThan(.2));
  });

  test('separate tastes are found and kept apart', () {
    var covered = 0, pure = 0.0, groups = 0, covered1 = 0;
    var n = 0;
    for (var i = 0; i + 2 < corpus.length; i += 9) {
      final mix = [
        for (final k in [0, 36, 71]) corpus[(i + k) % corpus.length]
      ];
      final model = TasteModel.train(
          TasteModel.input(events: const [], playlists: const [], related: {
        for (final p in mix)
          for (var s = 0; s < 5; s++)
            p.seeds[s].id: [for (final song in p.radios[s]) song.id]
      }));
      final owner = {
        for (var m = 0; m < 3; m++)
          for (final s in mix[m].seeds) s.id: m
      };
      final artist = {
        for (final p in mix)
          for (final s in p.seeds) s.id: homeArtistKey(s)
      };
      final tastes = Tastes.group(
          weights: {for (final id in owner.keys) id: 1},
          model: model,
          artistOf: (id) => artist[id]);
      groups += tastes.length;
      final found = <int>{};
      for (final taste in tastes) {
        final counts = List.filled(3, 0);
        for (final id in taste.songs) {
          counts[owner[id]!]++;
        }
        final top = counts.reduce((a, b) => a > b ? a : b);
        pure += top / taste.songs.length;
        found.add(counts.indexOf(top));
      }
      covered += found.length;
      // What one average would reach, for comparison.
      final center = model.centroid({for (final id in owner.keys) id: 1});
      final pool = {
        for (final p in mix)
          for (final r in p.radios)
            for (final s in r) s.id: s
      };
      final near = pool.values.toList()
        ..sort((a, b) =>
            model.fit(b.id, center).compareTo(model.fit(a.id, center)));
      covered1 += {
        for (var m = 0; m < 3; m++)
          if (near
              .take(21)
              .any((s) => mix[m].answers.contains(songIdentity(s))))
            m
      }.length;
      n++;
    }
    // ignore: avoid_print
    print('tastes: ${(covered / n).toStringAsFixed(2)} of 3 found in '
        '${(groups / n).toStringAsFixed(1)} groups, purity ${_pc(pure / groups)}%;'
        ' one average reaches ${(covered1 / n).toStringAsFixed(2)}');
    expect(covered / n, greaterThanOrEqualTo(2));
    expect(pure / groups, greaterThan(.8));
  });

  test('re-ranking is fast', () {
    final lists = [for (final p in corpus.take(6)) p.radio(0)];
    plan(lists, const {}, count: 30);
    final watch = Stopwatch()..start();
    for (var i = 0; i < 20; i++) {
      plan(lists, const {}, count: 30);
    }
    final ms = watch.elapsedMicroseconds / 20000;
    // ignore: avoid_print
    print(
        'plan of ${lists.fold(0, (n, l) => n + l.songs.length)} candidates: ${ms.toStringAsFixed(2)} ms');
    expect(ms, lessThan(40));
  });
}
