import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

Song _song(String id, String artist, {int duration = 200, String? title}) =>
    Song(id, title ?? 'Song $id', artist, 'Album $id', Colors.black,
        Icons.music_note, duration,
        videoId: id);

ListeningProfile _profile([List<ListeningEvent> events = const []]) =>
    ListeningProfile(
        events: events,
        playCounts: const {},
        recentlyPlayed: const [],
        likes: const {},
        artistOf: (_) => null,
        now: DateTime(2026, 6, 1));

ExploreCandidate _c(Song song,
        {ExploreArm arm = ExploreArm.radio,
        String? seed,
        double strength = .5}) =>
    ExploreCandidate(song, arm,
        reason: 'Because you like X', seedId: seed, strength: strength);

class _Host implements ExploreHost {
  final hidden = <String>{};
  final listens = <(String, int, ListeningOutcome)>[];
  bool main = false;
  int pauses = 0;
  @override
  ListeningProfile tasteProfile() => _profile();
  @override
  Set<String> get hiddenTrackIds => hidden;
  @override
  Set<String> get hiddenArtistKeys => const {};
  @override
  Set<String> get knownTrackIds => const {};
  @override
  List<SavedCollection> get followedArtists => const [];
  @override
  List<(Song, double)> tasteSeeds() => const [];
  @override
  bool get isOffline => false;
  @override
  Future<AudioSourceCandidate?> resolvePreview(Song song) async =>
      AudioSourceCandidate(
          uri: Uri.parse('demo://${song.id}'),
          container: 'demo',
          codec: 'demo',
          bitrate: 0);
  @override
  Future<Duration?> hookFor(Song song) async => null;
  @override
  void recordExploreListen(
          Song song, int listenedMs, ListeningOutcome outcome) =>
      listens.add((song.id, listenedMs, outcome));
  @override
  bool get mainPlaying => main;
  @override
  void pauseMainPlayback() {
    pauses++;
    main = false;
  }
}

class _TasteRepo
    implements
        MusicRepository,
        RelatedTracksRepository,
        RelatedPageRepository,
        ProviderCollectionRepository,
        HomeDiscoveryRepository,
        MoodsRepository {
  int generic = 0;
  @override
  bool get isOnline => true;
  @override
  List<Song> get tracks => const [];
  @override
  Future<List<Song>> search(String query) async => const [];
  @override
  void close() {}
  @override
  Future<List<Song>> relatedTracks(Song seed) async =>
      [for (var i = 0; i < 5; i++) _song('r$i', 'Radio $i')];
  @override
  Future<RelatedPage> relatedPage(Song seed) async =>
      RelatedPage(const [], sections: [
        DiscoverySection('s', 'Similar', [
          _song('known-track', 'Ann'),
          _song('new-track', 'Newcomer'),
        ], artists: const [
          SearchHit(kind: 'artist', id: 'UC-ann', title: 'Ann'),
          SearchHit(kind: 'artist', id: 'UC-new', title: 'Fresh Face'),
        ]),
      ]);
  @override
  Future<ProviderCollectionPage?> loadProviderCollection(String kind, String id,
          {String? pageToken}) async =>
      ProviderCollectionPage(
          title: id,
          tracks: [_song('$id-1', id == 'UC-ann' ? 'Ann' : 'Fresh Face')]);
  @override
  Future<List<DiscoverySection>> homeSections(
      {String query = '', bool personalized = false}) async {
    generic++;
    return [
      DiscoverySection('t', 'Trending', [_song('chart', 'Chart')])
    ];
  }

  @override
  Future<List<MoodGroup>> moodGroups() async {
    generic++;
    return const [];
  }

  @override
  Future<List<DiscoverySection>> moodSections(MoodTile tile) async {
    generic++;
    return const [];
  }
}

void main() {
  group('ExploreSources', () {
    test('every arm starts from your taste, never charts or mood pages',
        () async {
      final repo = _TasteRepo();
      final sources = ExploreSources(repo, register: (_) {});
      final seeds = ExploreSeeds(
          longTerm: [(_song('fav', 'Ann'), 1.0)],
          isKnownArtist: (artist) => artist == 'ann');
      for (final arm in sources.available(seeds)) {
        final out = await sources.fetch(arm, seeds, Random(1));
        expect(out.map((c) => c.song.artist), isNot(contains('Chart')),
            reason: arm.name);
      }
      expect(repo.generic, 0);
      expect(sources.available(const ExploreSeeds()), isEmpty,
          reason: 'no taste, no generic fallback');
      final fresh = await sources.fetch(ExploreArm.fresh, seeds, Random(1));
      expect(fresh, isNotEmpty);
      expect(
          fresh.map((c) => c.song.artist).toSet(), {'Fresh Face', 'Newcomer'});
    });
  });

  group('ExploreEngine', () {
    test('filter drops hidden, seen, non-songs and merges duplicates', () {
      final now = DateTime(2026, 6, 1).millisecondsSinceEpoch;
      final a = _song('a', 'Ann');
      final context = ExploreContext(
          profile: _profile(),
          nowMs: now,
          hiddenTracks: {'h'},
          seen: {ExploreEngine.identity(_song('s', 'Sam')): now - 1000});
      final out = ExploreEngine.filter([
        _c(a, strength: .4),
        _c(_song('a2', 'Ann', title: 'Song a (Sped Up)'), strength: .4),
        _c(_song('h', 'Hal')),
        _c(_song('s', 'Sam')),
        _c(_song('short', 'Ben', duration: 30)),
        _c(_song('mix', 'Cat', title: '1 hour lofi mix')),
      ], context);
      expect(out.map((c) => c.song.id), ['a']);
      expect(out.single.strength, greaterThan(.4));
    });

    test('a seen song comes back after the cooldown', () {
      final now = DateTime(2026, 6, 1).millisecondsSinceEpoch;
      final song = _song('s', 'Sam');
      final context = ExploreContext(profile: _profile(), nowMs: now, seen: {
        ExploreEngine.identity(song):
            now - const Duration(days: 31).inMilliseconds
      });
      expect(ExploreEngine.filter([_c(song)], context), hasLength(1));
    });

    test('rank spaces out artists and caps seed runs', () {
      final candidates = [
        for (var i = 0; i < 6; i++)
          _c(_song('a$i', 'Ann'), strength: .9, seed: 'x'),
        for (var i = 0; i < 6; i++)
          _c(_song('b$i', 'Artist $i'), strength: .5, seed: 'x'),
        for (var i = 0; i < 6; i++)
          _c(_song('c$i', 'Other $i'), strength: .4, seed: 'y'),
      ];
      final cards = ExploreEngine.rank(
          candidates,
          ExploreContext(
              profile: _profile(),
              nowMs: DateTime(2026, 6, 1).millisecondsSinceEpoch),
          take: 12);
      expect(cards, hasLength(12));
      for (var i = 0; i < cards.length; i++) {
        final artist = homeArtistKey(cards[i].song);
        for (var j = max(0, i - 4); j < i; j++) {
          expect(homeArtistKey(cards[j].song), isNot(artist),
              reason: 'artist repeated within 5 cards at $i');
        }
        if (i >= 3) {
          final run = cards.sublist(i - 3, i + 1).map((c) => c.seedId).toSet();
          expect(run.length, greaterThan(1), reason: 'seed run at $i');
        }
      }
    });

    test('known songs stay under a third of the feed', () {
      final candidates = [
        for (var i = 0; i < 10; i++) _c(_song('k$i', 'Known $i'), strength: 1),
        for (var i = 0; i < 10; i++) _c(_song('n$i', 'New $i'), strength: .1),
      ];
      final cards = ExploreEngine.rank(
          candidates,
          ExploreContext(
              profile: _profile(),
              nowMs: 0,
              known: {for (var i = 0; i < 10; i++) 'k$i'}),
          take: 10);
      final known = cards.where((c) => c.song.id.startsWith('k')).length;
      expect(known / cards.length, lessThanOrEqualTo(.3));
    });

    test('rewards follow dwell time and explicit reactions', () {
      expect(ExploreEngine.reward(listened: const Duration(seconds: 2)), 0);
      expect(ExploreEngine.reward(listened: const Duration(seconds: 6)), .25);
      expect(ExploreEngine.reward(listened: const Duration(seconds: 15)), .5);
      expect(ExploreEngine.reward(listened: const Duration(seconds: 25)), .75);
      expect(ExploreEngine.reward(listened: Duration.zero, liked: true), 1);
      expect(
          ExploreEngine.reward(
              listened: const Duration(seconds: 30), rejected: true),
          0);
    });

    test('arm stats learn, decay and survive JSON', () {
      final stats = ExploreArmStats();
      const day = Duration.millisecondsPerDay;
      for (var i = 0; i < 10; i++) {
        stats.reward(1, i * 1000);
      }
      expect(stats.alpha, greaterThan(stats.beta));
      final copy = ExploreArmStats.tryParse(stats.toJson())!;
      expect(copy.alpha, closeTo(stats.alpha, 1e-9));
      copy.decayTo(14 * day + 9000);
      expect(copy.alpha, lessThan(stats.alpha));
      expect(ExploreArmStats.tryParse('nonsense'), isNull);
    });

    test('Thompson sampling favours the arm that lands', () {
      final random = Random(7);
      final stats = {
        ExploreArm.radio: ExploreArmStats(alpha: 30, beta: 2),
        ExploreArm.fresh: ExploreArmStats(alpha: 2, beta: 30),
      };
      var radio = 0;
      for (var i = 0; i < 200; i++) {
        if (ExploreEngine.pickArm(
                stats, [ExploreArm.radio, ExploreArm.fresh], random) ==
            ExploreArm.radio) {
          radio++;
        }
      }
      expect(radio, greaterThan(180));
    });

    test('chorus start is the first repeat of the most sung line', () {
      Duration s(int v) => Duration(seconds: v);
      final lines = [
        (at: s(2), text: 'Hello hello hello there'),
        (at: s(20), text: 'Verse line number one'),
        (at: s(30), text: 'Verse line number two'),
        (at: s(40), text: 'Before the chorus line'),
        (at: s(48), text: 'We are the shining tide'),
        (at: s(55), text: 'Verse again for a while'),
        (at: s(90), text: 'We are the shining tide'),
        (at: s(120), text: 'We are the shining tide'),
      ];
      expect(ExploreEngine.chorusStart(lines, durationSeconds: 200), s(40));
      expect(ExploreEngine.chorusStart(lines.take(3).toList()), isNull);
    });

    test('clip starts stay inside the song', () {
      expect(ExploreEngine.fallbackStart(200), const Duration(seconds: 60));
      expect(ExploreEngine.fallbackStart(70).inSeconds, lessThanOrEqualTo(35));
      expect(ExploreEngine.clampStart(const Duration(seconds: 190), 200),
          const Duration(seconds: 168));
    });
  });

  group('ExploreViewModel', () {
    late _Host host;
    late DemoPreviewEngine engine;
    late ExploreViewModel vm;

    setUp(() {
      host = _Host();
      engine = DemoPreviewEngine();
      vm = ExploreViewModel(
          host: host,
          sources: ExploreSources(MockMusicRepository(), register: (_) {}),
          engine: () => engine,
          clock: () => DateTime(2026, 6, 1),
          random: Random(1));
    });

    tearDown(() => vm.close());

    test('opening the feed fills it and plays the first clip', () async {
      host.main = true;
      await vm.activate();
      expect(host.pauses, greaterThan(0));
      expect(vm.state.cards, isNotEmpty);
      expect(engine.played, [vm.state.cards.first.song.id]);
      final ids = vm.state.cards.map((c) => c.song.id).toList();
      expect(ids.toSet().length, ids.length, reason: 'no duplicates');
    });

    test('returning while a song plays waits for a tap', () async {
      host.main = true;
      await vm.activate(autoplay: false);
      expect(engine.played, isEmpty);
      expect(vm.state.status, PreviewStatus.paused);
      await vm.togglePlay();
      expect(engine.played, hasLength(1));
      expect(host.main, isFalse);
    });

    test('swiping plays the next card and records seen songs', () async {
      await vm.activate();
      final second = vm.state.cards[1].song.id;
      await vm.show(1);
      expect(engine.played.last, second);
      expect((vm.persisted['exploreSeen'] as Map), hasLength(2));
    });

    test('Not interested moves on and teaches the arm', () async {
      await vm.activate();
      final first = vm.state.cards.first;
      await vm.reject(first);
      expect(vm.state.index, 1);
      expect(vm.arms[first.arm]!.beta, greaterThan(1));
    });

    test('state survives a save and restore', () async {
      await vm.activate();
      await vm.setMode(ExploreMode.fresh);
      vm.setLoop(true);
      await vm.show(1);
      final saved = vm.persisted;
      final other = ExploreViewModel(
          host: host,
          sources: ExploreSources(MockMusicRepository(), register: (_) {}),
          engine: DemoPreviewEngine.new);
      other.restore(Map<String, dynamic>.from(saved));
      expect(other.state.mode, ExploreMode.fresh);
      expect(other.state.loop, isTrue);
      expect(other.persisted['exploreSeen'], saved['exploreSeen']);
      await other.close();
    });
  });
}
