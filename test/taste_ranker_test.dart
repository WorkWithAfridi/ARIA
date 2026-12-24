import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

List<double> _x({double tasteFit = 0, double skip = 0, double provider = 0}) {
  final x = List<double>.filled(RankFeature.count, 0);
  x[RankFeature.bias] = 1;
  x[RankFeature.tasteFit] = tasteFit;
  x[RankFeature.skipPressure] = skip;
  x[RankFeature.provider] = provider;
  return x;
}

ListeningEvent _event(String id, int at, ListeningOutcome outcome,
        {bool explore = false}) =>
    ListeningEvent(
        songId: id,
        artistKey: 'artist',
        startedAt: at,
        listenedMs: 60000,
        durationMs: 180000,
        outcome: outcome,
        explore: explore);

Song _t(String id, String artist) => Song('yt:$id', 'Song $id', artist,
    '$id album', Colors.black, Icons.music_note, 180,
    videoId: id);

class _RadioRepo
    implements MusicRepository, PaginatedRecommendationsRepository {
  _RadioRepo(this.artistOf);
  final String Function(int i) artistOf;
  @override
  bool get isOnline => true;
  @override
  List<Song> get tracks => [];
  @override
  Future<List<Song>> search(String query) async => [];
  @override
  void close() {}
  @override
  Future<RecommendationPage> recommendations(Song seed,
          {String? pageToken}) async =>
      RecommendationPage(
          [for (var i = 0; i < 8; i++) _t('${seed.videoId}-r$i', artistOf(i))]);
}

class _OfflineRepository implements MusicRepository {
  _OfflineRepository(this.tracks);
  @override
  final List<Song> tracks;
  @override
  bool get isOnline => false;
  @override
  Future<List<Song>> search(String query) async => const [];
  @override
  void close() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ranker', () {
    test('a new ranker changes nothing', () {
      final ranker = TasteRanker();
      expect(ranker.adjustment(_x(tasteFit: 1)), 0);
      expect(ranker.predict(_x()), .5);
    });

    test('learns which suggestions this listener plays through', () {
      final ranker = TasteRanker();
      for (var i = 0; i < 60; i++) {
        // Close to taste: played through. Provider filler: skipped.
        ranker.learn(_x(tasteFit: .9), TasteRanker.completedLabel);
        ranker.learn(_x(provider: 1), TasteRanker.skippedLabel);
      }
      expect(ranker.adjustment(_x(tasteFit: .9)), greaterThan(4));
      expect(ranker.adjustment(_x(provider: 1)), lessThan(-4));
      expect(ranker.adjustment(_x(tasteFit: .9)).abs(),
          lessThanOrEqualTo(TasteRanker.maxAdjustment));
      expect(ranker.updates, 120);
    });

    test('weights survive a snapshot and reset on a new feature version', () {
      final ranker = TasteRanker()..learn(_x(tasteFit: 1), 1);
      final back =
          TasteRanker.fromJson(jsonDecode(jsonEncode(ranker.toJson())));
      expect(back.weights, ranker.weights);
      expect(back.updates, 1);
      expect(TasteRanker.fromJson({'v': 0, 'w': ranker.weights}).updates, 0);
      expect(TasteRanker.fromJson('junk').weights.every((w) => w == 0), isTrue);
    });
  });

  group('learning from listening', () {
    test('a played suggestion is labelled once by its outcome', () {
      final learning = HomeLearning();
      learning.show({'a': _x(tasteFit: 1), 'b': _x(provider: 1)}, 1000);
      final changed = learning.learn([
        _event('a', 500, ListeningOutcome.completed), // before it was shown
        _event('a', 2000, ListeningOutcome.completed),
        _event('b', 3000, ListeningOutcome.skipped, explore: true),
      ], 4000);
      expect(changed, isTrue);
      expect(learning.ranker.updates, 1);
      expect(learning.impressions.keys, ['b']); // Explore clips don't count.
      // The same events again teach nothing new.
      learning.learn([_event('a', 2000, ListeningOutcome.completed)], 4000);
      expect(learning.ranker.updates, 1);
    });

    test('suggestions left unplayed for two days are a weak no', () {
      final learning = HomeLearning();
      learning.show({'a': _x(provider: 1)}, 0);
      expect(learning.learn(const [], 1000), isFalse);
      final later = TasteRanker.ignoredAfter.inMilliseconds + 1;
      expect(learning.learn(const [], later), isTrue);
      expect(learning.impressions, isEmpty);
      expect(learning.ranker.adjustment(_x(provider: 1)), lessThan(0));
    });

    test('impressions are bounded and keep their first time', () {
      final learning = HomeLearning();
      learning.show({'a': _x()}, 1);
      learning.show({'a': _x()}, 99);
      expect(learning.impressions['a']!.shownAt, 1);
      learning.show({
        for (var i = 0; i < TasteRanker.maxImpressions + 10; i++) 's$i': _x()
      }, 5);
      expect(learning.impressions.length, TasteRanker.maxImpressions);
    });

    test('the learning state round-trips through the snapshot', () {
      final learning = HomeLearning()..show({'a': _x(tasteFit: .5)}, 7);
      learning.learn([_event('x', 9, ListeningOutcome.completed)], 10);
      final back = HomeLearning()
        ..restore(jsonDecode(jsonEncode(learning.toJson())));
      expect(back.impressions['a']!.features, _x(tasteFit: .5));
      expect(back.learnedUpTo, 9);
    });
  });

  test('the diversity pass spreads look-alike songs apart', () {
    final model = TasteModel.train(TasteModel.input(
      events: const [],
      playlists: [
        ['a1', 'a2', 'a3', 'a4', 'a5'],
        ['b1', 'b2', 'b3', 'b4', 'b5'],
      ],
      related: const {},
    ));
    Song song(String id) =>
        Song(id, 'Song $id', id, 'Album', Colors.black, Icons.music_note, 180);
    final ranked = [song('a1'), song('a2'), song('a3'), song('b1')];
    final scores = {'a1': 10.0, 'a2': 9.6, 'a3': 9.2, 'b1': 9.0};
    final spread =
        HomeFeedSession.spreadByTaste(model, ranked, (s) => scores[s.id]!);
    expect(spread.first.id, 'a1');
    expect(spread.indexWhere((s) => s.id == 'b1'), lessThan(3));
    expect(spread.toSet().length, 4);
  });

  test('autoplay plays songs by artists the listener loves sooner', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = _RadioRepo((i) => i == 5 ? 'Loved' : 'Other $i');
    final s = MusicSession(
        persist: false,
        repository: repo,
        clock: () => DateTime(2026, 12, 24, 9));
    await s.ready;
    s.like(_t('loved-hit', 'Loved'));
    final seed = _t('seed', 'Seed');
    s.playFromCollection(seed, [seed]);
    await Future<void>.delayed(Duration.zero);
    final added = s.queue
        .where((x) => s.playback.state.autoplayIds.contains(x.id))
        .toList();
    expect(added, isNotEmpty);
    expect(added.first.artist, 'Loved');
    await s.close();
  });

  test('vibe radio mixes the playlist with songs close to it', () async {
    final calm = [for (var i = 0; i < 10; i++) _t('calm$i', 'Calm $i')];
    final loud = [for (var i = 0; i < 6; i++) _t('loud$i', 'Loud $i')];
    final s = MusicSession(
        persist: false, repository: _OfflineRepository([...calm, ...loud]));
    await s.ready;
    s.library.createPlaylist('Night drive');
    s.library.addPlaylistTracks('Night drive', calm.take(6));
    s.library.createPlaylist('Late');
    s.library.addPlaylistTracks('Late', calm.skip(3));
    s.library.createPlaylist('Gym');
    s.library.addPlaylistTracks('Gym', loud);

    expect(s.playVibe('Night drive'), isTrue);
    expect(s.queueSource?.label, 'Vibe · Night drive');
    final ids = s.queue.map((x) => x.id).toSet();
    expect(ids.containsAll(calm.take(6).map((x) => x.id)), isTrue);
    expect(ids.intersection(calm.skip(6).map((x) => x.id).toSet()), isNotEmpty);
    expect(ids.any((id) => id.contains('loud')), isFalse);
    expect(s.playVibe('Missing'), isFalse);
    await s.close();
  });
}
