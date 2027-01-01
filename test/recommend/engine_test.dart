import 'dart:convert';
import 'dart:math';

import 'package:aria/app/recommend/recommend.dart';
import 'package:aria/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

Song _song(String id, String artist, {String? title, int duration = 180}) =>
    Song('yt:$id', title ?? 'Song $id', artist, 'Album', duration, videoId: id);

List<double> _x({double tasteFit = 0, double skip = 0, double provider = 0}) {
  final x = List<double>.filled(RecFeature.count, 0);
  x[RecFeature.bias] = 1;
  x[RecFeature.tasteFit] = tasteFit;
  x[RecFeature.skipPressure] = skip;
  x[RecFeature.provider] = provider;
  return x;
}

ListeningEvent _event(String id, int at,
        {ListeningOutcome outcome = ListeningOutcome.completed,
        int listened = 180000,
        bool auto = false,
        bool explore = false,
        ListenEnd? end}) =>
    ListeningEvent(
        songId: id,
        artistKey: 'artist-$id',
        startedAt: at,
        listenedMs: listened,
        durationMs: 180000,
        outcome: outcome,
        autoplay: auto,
        explore: explore,
        end: end);

ListeningEvent _skip(String id, int at,
        {int after = 4000, bool auto = true, ListenEnd? end}) =>
    _event(id, at,
        outcome: ListeningOutcome.skipped,
        listened: after,
        auto: auto,
        end: end);

void main() {
  group('identity', () {
    String key(String title, String artist) =>
        songIdentity(_song('x', artist, title: title));

    test('uploads of one recording share a key', () {
      final plain = key('Blinding Lights', 'The Weeknd');
      expect(key('Blinding Lights (Official Video)', 'The Weeknd'), plain);
      expect(key('Blinding Lights [Lyrics]', 'The Weeknd'), plain);
      expect(key('Blinding Lights - Slowed + Reverb', 'The Weeknd'), plain);
    });

    test('different songs and meaningful brackets stay apart', () {
      expect(key('Hello', 'Adele'), isNot(key('Hello', 'Lionel Richie')));
      expect(key("(I Can't Get No) Satisfaction", 'The Rolling Stones'),
          isNot(key('Satisfaction', 'The Rolling Stones')));
    });

    test('other scripts have a key of their own', () {
      expect(key('তুমি', 'শিল্পী'), isNot(key('আমি', 'শিল্পী')));
      expect(key('夜に駆ける', 'YOASOBI'), isNot(key('群青', 'YOASOBI')));
    });

    test('versions are recognised, ordinary words are not', () {
      expect(songVersions(_song('a', 'A', title: 'Home (Live at Wembley)')),
          {'live'});
      expect(songVersions(_song('a', 'A', title: 'Live Forever')), isEmpty);
    });
  });

  group('signals', () {
    test('quicker and clearer reactions weigh more', () {
      final quick = Signals.value(_skip('a', 0));
      final late = Signals.value(_skip('a', 0, after: 20000));
      expect(quick, lessThan(late));
      expect(late, lessThan(0));
      expect(Signals.value(_skip('a', 0, end: ListenEnd.replaced)), quick / 2);
      expect(Signals.value(_event('a', 0, auto: true)),
          lessThan(Signals.value(_event('a', 0))));
    });

    test('a run of quick skips is browsing', () {
      final graded = Signals.grade([
        _event('ok', 0),
        for (var i = 0; i < 4; i++) _skip('s$i', 200000 + i * 5000),
      ]);
      expect(graded.first.browsing, isFalse);
      expect(graded.skip(1).every((l) => l.browsing), isTrue);
      expect(graded.last.tasteValue, closeTo(graded.last.value / 3, 1e-9));
    });

    test('a session ends after half an hour of silence', () {
      const minute = 60000;
      final graded = Signals.grade([
        _event('old', 0),
        _event('a', 60 * minute),
        _event('b', 64 * minute),
      ]);
      expect(Signals.session(graded, 70 * minute).map((l) => l.event.songId),
          ['a', 'b']);
      expect(Signals.session(graded, 200 * minute), isEmpty);
    });
  });

  test('memory: known songs come back, but not right away', () {
    const day = Duration.millisecondsPerDay;
    const now = 100 * day;
    final memory = ListeningMemory(
        listens: Signals.grade([
          for (var i = 2; i < 8; i++) _event('often', now - i * day),
          _event('once', now - 40 * day),
          for (var i = 2; i < 8; i++) _event('just', now - i * day),
          _event('just', now - 10 * 60000),
          for (var i = 2; i < 8; i++) _event('tired', now - i * day),
          _skip('tired', now - day ~/ 2),
        ]),
        playCounts: const {},
        likes: const {},
        nowMs: now);
    expect(memory.replay('often'), greaterThan(memory.replay('once')));
    expect(memory.replay('just'), lessThan(memory.replay('often') / 4));
    expect(memory.replay('tired'), lessThan(memory.replay('often') / 2));
    expect(memory.replay('never'), 0);
  });

  group('ranker', () {
    test('a new ranker learns nothing it was not told', () {
      expect(RecRanker().learned(_x(tasteFit: 1), RecSurface.home), 0);
    });

    test('learns what this listener plays through, within a limit', () {
      final ranker = RecRanker();
      for (var i = 0; i < 60; i++) {
        ranker.learn(_x(tasteFit: .9), 1, RecSurface.home);
        ranker.learn(_x(provider: 1), -1, RecSurface.home);
      }
      final liked = ranker.learned(_x(tasteFit: .9), RecSurface.home);
      final filler = ranker.learned(_x(provider: 1), RecSurface.home);
      expect(liked, greaterThan(.5));
      expect(filler, lessThan(-.3));
      expect(liked, lessThanOrEqualTo(ranker.limit));
      // The queue shares the lesson.
      expect(
          ranker.learned(_x(tasteFit: .9), RecSurface.queue), greaterThan(0));
    });

    test('a few odd reactions cannot move the ranking far', () {
      final ranker = RecRanker();
      for (var i = 0; i < 3; i++) {
        ranker.learn(_x(tasteFit: 1), -1, RecSurface.queue);
      }
      expect(ranker.learned(_x(tasteFit: 1), RecSurface.queue).abs(),
          lessThan(.25));
    });

    test('weights survive a snapshot; unknown versions start over', () {
      final ranker = RecRanker()..learn(_x(tasteFit: 1), 1, RecSurface.queue);
      final back = RecRanker.fromJson(jsonDecode(jsonEncode(ranker.toJson())));
      expect(back.updates, 1);
      expect(back.learned(_x(tasteFit: 1), RecSurface.queue),
          closeTo(ranker.learned(_x(tasteFit: 1), RecSurface.queue), 1e-3));
      expect(RecRanker.fromJson({'v': 0}).updates, 0);
      expect(RecRanker.fromJson('junk').updates, 0);
    });
  });

  group('learning from listening', () {
    test('a suggestion is learned from once, on the surface it came from', () {
      final learning = RecLearning()
        ..show({'a': _x(tasteFit: 1), 'b': _x(provider: 1)}, 1000)
        ..plan({'q': _x(tasteFit: .5)}, 1000);
      expect(
          learning.learn([
            _event('a', 500), // before it was shown
            _event('a', 2000),
            _event('b', 3000, explore: true),
            _event('q', 4000, auto: true),
          ], 5000, Signals.value),
          isTrue);
      expect(learning.ranker.updates, 2);
      expect(learning.impressions.keys, ['b']);
      expect(learning.queued, isEmpty);
      learning.learn([_event('a', 2000)], 5000, Signals.value);
      expect(learning.ranker.updates, 2);
    });

    test('left on Home for two days is a weak no; in the queue it is not', () {
      final learning = RecLearning()
        ..show({'a': _x(provider: 1)}, 0)
        ..plan({'q': _x(provider: 1)}, 0);
      expect(learning.learn(const [], 1000, Signals.value), isFalse);
      final later = RecLearning.ignoredAfter.inMilliseconds + 1;
      expect(learning.learn(const [], later, Signals.value), isTrue);
      expect(learning.impressions, isEmpty);
      expect(learning.queued.keys, ['q']);
      expect(learning.ranker.updates, 1);
    });

    test('waiting suggestions are bounded and round-trip', () {
      final learning = RecLearning()
        ..show({
          for (var i = 0; i < RecLearning.maxImpressions + 10; i++) 's$i': _x()
        }, 5);
      expect(learning.impressions.length, RecLearning.maxImpressions);
      learning.learn([_event('x', 9)], 10, Signals.value);
      final back = RecLearning()
        ..restore(jsonDecode(jsonEncode(learning.toJson())));
      expect(back.impressions.keys, learning.impressions.keys);
      expect(back.learnedUpTo, 9);
    });
  });

  test('shuffle keeps one artist apart and every song once', () {
    final songs = [
      for (var i = 0; i < 12; i++) _song('a$i', 'Ann'),
      for (var i = 0; i < 18; i++) _song('b$i', 'Other ${i % 6}'),
    ];
    for (var seed = 0; seed < 20; seed++) {
      final order = SmartShuffle.order(songs, Random(seed));
      expect(order.toSet(), songs.toSet());
      for (var i = 1; i < order.length; i++) {
        expect(
            order[i].artist == 'Ann' && order[i - 1].artist == 'Ann', isFalse,
            reason: 'seed $seed, place $i');
      }
    }
  });

  group('queue plan', () {
    List<PlannedSong> plan(List<Song> songs,
            {double familiarShare = .6,
            bool Function(Song)? knows,
            int count = 20}) =>
        QueuePlanner.plan(QueueRequest(
            lists: [CandidateList('r', songs)],
            listener:
                ListenerView(ranker: RecRanker(), knows: knows ?? (_) => false),
            count: count,
            familiarShare: familiarShare));

    test('one recording once, non-songs never', () {
      final out = plan([
        _song('1', 'Ann', title: 'Glow'),
        _song('2', 'Ann', title: 'Glow (Official Video)'),
        _song('3', 'Bob', title: 'Full Album 2020'),
        _song('4', 'Cat', title: 'Hours', duration: 4000),
        _song('5', 'Dan', title: 'Rain'),
      ]);
      expect(out.map((p) => p.song.id), ['yt:1', 'yt:5']);
    });

    test('the familiar share moves the mix', () {
      final songs = [for (var i = 0; i < 80; i++) _song('$i', 'Artist $i')];
      bool knows(Song song) => int.parse(song.videoId!).isEven;
      int familiar(double share) =>
          plan(songs, familiarShare: share, knows: knows)
              .where((p) => p.familiar)
              .length;
      expect(familiar(.85), greaterThan(familiar(.2) + 5));
    });
  });

  test('sound profiles average, stay bounded and round-trip', () {
    final quiet = SoundProfile.fromSpectrum(List.filled(64, -70))!;
    final loud = SoundProfile.fromSpectrum(List.filled(64, -20))!;
    expect(loud.energy, greaterThan(quiet.energy));
    expect(SoundProfile.fromSpectrum(List.filled(64, -120)), isNull);
    final library = SoundLibrary();
    for (var i = 0; i < SoundLibrary.maxSongs + 5; i++) {
      library.add('s$i', i.isEven ? quiet : loud);
    }
    expect(library.length, SoundLibrary.maxSongs);
    final back = SoundLibrary()
      ..restore(jsonDecode(jsonEncode(library.toJson())));
    expect(back.of('s9')!.energy, closeTo(loud.energy, .01));
  });
}
