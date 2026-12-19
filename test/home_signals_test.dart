import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

Song _t(String id, String artist) =>
    Song('yt:$id', id, artist, '$id album', Colors.black, Icons.music_note, 180,
        videoId: id);

class _Repo
    implements MusicRepository, PlaybackResolver, RelatedTracksRepository {
  final related = <String, List<Song>>{};
  bool failRelated = false;
  int relatedCalls = 0;
  @override
  bool get isOnline => true;
  @override
  List<Song> get tracks => [];
  @override
  Future<List<Song>> search(String query) async => [];
  @override
  Future<List<Song>> relatedTracks(Song seed) async {
    relatedCalls++;
    if (failRelated) throw StateError('offline');
    return related[seed.id] ?? [];
  }

  @override
  Future<List<AudioSourceCandidate>> resolve(Song song) async => [
        AudioSourceCandidate(
            uri: Uri.https('example.com', '/audio'),
            container: 'mp4',
            codec: 'aac',
            bitrate: 128000)
      ];
  @override
  void close() {}
}

class _Engine implements AudioEngine {
  final _events = StreamController<PlaybackSnapshot>.broadcast();
  int generation = 0;
  @override
  Stream<PlaybackSnapshot> get snapshots => _events.stream;
  void emit(PlaybackStatus status, int seconds) => _events.add(PlaybackSnapshot(
      generation: generation,
      status: status,
      position: Duration(seconds: seconds),
      duration: const Duration(seconds: 180)));
  @override
  Future<void> play(List<AudioSourceCandidate> sources,
      {required int generation}) async {
    this.generation = generation;
    emit(PlaybackStatus.playing, 0);
  }

  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async => _events.close();
}

Future<void> _flush() => Future<void>.delayed(const Duration(milliseconds: 5));

/// Plays [seconds] of real, continuous playback, one snapshot per second.
Future<void> _listen(_Engine engine, int from, int to) async {
  for (var second = from; second <= to; second++) {
    engine.emit(PlaybackStatus.playing, second);
    await _flush();
  }
}

Map<String, Object?> _event(Song song, DateTime at, int outcome) => {
      'id': song.id,
      'artist': homeArtistKey(song),
      'at': at.millisecondsSinceEpoch,
      'ms': 60000,
      'dur': 180000,
      'o': outcome,
    };

/// Builds a saved snapshot, restores it, and returns the live session.
Future<MusicSession> _session(
  _Repo repo,
  DateTime Function() clock, {
  List<Song> catalog = const [],
  Map<String, int> playCounts = const {},
  List<Song> recent = const [],
  List<Song> likes = const [],
  List<Map<String, Object?>> events = const [],
  Map<String, Object?> extra = const {},
}) async {
  SharedPreferences.setMockInitialValues({
    'stillwave': jsonEncode({
      'catalog': [for (final song in catalog) song.toJson()],
      'playCounts': playCounts,
      'recentlyPlayed': [for (final song in recent) song.id],
      'likes': [for (final song in likes) song.id],
      'listeningEvents': events,
      'playlists': <String>[],
      ...extra,
    })
  });
  final s = MusicSession(persist: false, repository: repo, clock: clock);
  await s.ready;
  await s.restore();
  return s;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final day = DateTime(2026, 12, 19, 9);

  group('ListeningProfile', () {
    ListeningProfile profile(List<ListeningEvent> events,
            {Map<String, int> counts = const {},
            List<String> recent = const [],
            Set<String> likes = const {},
            DateTime? now}) =>
        ListeningProfile(
            events: events,
            playCounts: counts,
            recentlyPlayed: recent,
            likes: likes,
            artistOf: (id) => 'artist-of-$id',
            now: now ?? day);
    ListeningEvent event(String id, Duration ago, ListeningOutcome outcome,
            {DateTime? at}) =>
        ListeningEvent(
            songId: id,
            artistKey: 'artist-of-$id',
            startedAt: (at ?? day.subtract(ago)).millisecondsSinceEpoch,
            listenedMs: 90000,
            durationMs: 180000,
            outcome: outcome);

    test('a play loses half its weight every two weeks', () {
      final p = profile([
        event('now', Duration.zero, ListeningOutcome.completed),
        event('old', const Duration(days: 14), ListeningOutcome.completed),
      ]);
      expect(p.trackScore('old'), closeTo(p.trackScore('now') / 2, 0.001));
    });

    test('skips lower a track, mark it disliked, and likes protect it', () {
      final skipped = [
        event('a', const Duration(days: 1), ListeningOutcome.skipped),
        event('b', const Duration(days: 1), ListeningOutcome.skipped),
      ];
      final p = profile(skipped, likes: {'b'});
      expect(p.trackScore('a'), lessThan(0));
      expect(p.isDisliked('a'), true);
      expect(p.isDisliked('b'), false);
      expect(p.artistAffinity('artist-of-a'), 0);
      expect(p.skipPressure('artist-of-a'), greaterThan(0));
    });

    test('plays that predate the event log keep their weight', () {
      final p = profile(const [],
          counts: {'old-fave': 3, 'recent': 1}, recent: ['recent']);
      expect(p.trackScore('old-fave'), greaterThan(0));
      expect(p.lastPlayedAgeDays('old-fave'), 30);
      expect(p.lastPlayedAgeDays('recent'), lessThan(1));
      expect(p.trackScore('recent'), greaterThan(p.trackScore('old-fave') / 3));
    });

    test('daypart boost needs enough real listening, then favors the hour', () {
      List<ListeningEvent> plays(int morning, int night) => [
            for (var i = 0; i < morning; i++)
              event('m$i', Duration.zero, ListeningOutcome.completed,
                  at: DateTime(2026, 12, 10 + i % 5, 8)),
            for (var i = 0; i < night; i++)
              event('n$i', Duration.zero, ListeningOutcome.completed,
                  at: DateTime(2026, 12, 10 + i % 5, 23)),
          ];
      // Same artist for every event.
      ListeningProfile single(List<ListeningEvent> events) => ListeningProfile(
          events: events
              .map((e) => ListeningEvent(
                  songId: e.songId,
                  artistKey: 'x',
                  startedAt: e.startedAt,
                  listenedMs: e.listenedMs,
                  durationMs: e.durationMs,
                  outcome: e.outcome))
              .toList(),
          playCounts: const {},
          recentlyPlayed: const [],
          likes: const {},
          artistOf: (_) => 'x',
          now: day); // 09:00 is a morning
      expect(single(plays(10, 5)).daypartBoost('x'), 0,
          reason: 'fewer than 30 events');
      final p = single(plays(30, 10));
      expect(p.daypartBoost('x'), closeTo(0.15 * 30 / 40, 0.001));
      expect(single(plays(0, 40)).daypartBoost('x'), 0);
    });
  });

  group('listening events', () {
    late _Engine engine;
    late MusicSession s;
    late DateTime now;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      engine = _Engine();
      now = day;
      s = MusicSession(
          persist: false,
          repository: _Repo(),
          audioEngine: engine,
          clock: () => now);
      await s.ready;
    });
    tearDown(() => s.close());

    test('a play counts only after 30 seconds of real listening', () async {
      final a = _t('a', 'Artist A');
      s.play(a);
      await _flush();
      await _listen(engine, 1, 29);
      expect(s.playCounts, isEmpty);
      expect(s.recentlyPlayed, isEmpty);
      await _listen(engine, 30, 31);
      expect(s.playCounts[a.id], 1);
      expect(s.recentlyPlayed.first, a.id);
      // More listening never counts the same play twice.
      await _listen(engine, 32, 45);
      expect(s.playCounts[a.id], 1);
    });

    test('leaving early is a skip: no play, one skipped event', () async {
      final a = _t('a', 'Artist A');
      s.play(a);
      await _flush();
      await _listen(engine, 1, 5);
      s.play(_t('b', 'Artist B'));
      await _flush();
      expect(s.playCounts, isEmpty);
      final events = s.playback.state.events;
      expect(events.length, 1);
      expect(events.single.songId, a.id);
      expect(events.single.artistKey, 'artist a');
      expect(events.single.outcome, ListeningOutcome.skipped);
      expect(events.single.startedAt, day.millisecondsSinceEpoch);
    });

    test('seeking ahead is not listening time', () async {
      final a = _t('a', 'Artist A');
      s.play(a);
      await _flush();
      await _listen(engine, 1, 3);
      engine.emit(PlaybackStatus.playing, 120);
      await _flush();
      await _listen(engine, 121, 123);
      expect(s.playCounts, isEmpty);
    });

    test('pauses do not accumulate time', () async {
      final a = _t('a', 'Artist A');
      s.play(a);
      await _flush();
      await _listen(engine, 1, 20);
      for (var i = 0; i < 20; i++) {
        engine.emit(PlaybackStatus.paused, 20);
        await _flush();
      }
      await _listen(engine, 20, 25);
      expect(s.playCounts, isEmpty);
    });

    test('finishing a qualified play is completed; moving on is partial',
        () async {
      final a = _t('a', 'Artist A'), b = _t('b', 'Artist B');
      s.play(a);
      await _flush();
      await _listen(engine, 1, 40);
      engine.emit(PlaybackStatus.ended, 180);
      await _flush();
      expect(s.playback.state.events.last.outcome, ListeningOutcome.completed);
      s.play(b);
      await _flush();
      await _listen(engine, 1, 35);
      s.play(a);
      await _flush();
      expect(s.playback.state.events.last.songId, b.id);
      expect(s.playback.state.events.last.outcome, ListeningOutcome.partial);
      expect(s.playCounts[b.id], 1);
    });

    test('errors and app exit without a qualified play record nothing',
        () async {
      s.play(_t('a', 'Artist A'));
      await _flush();
      await _listen(engine, 1, 5);
      s.failPlayback();
      expect(s.playback.state.events, isEmpty);
    });

    test('the log keeps at most 500 recent events', () async {
      for (var i = 0; i < 510; i++) {
        s.play(_t('t$i', 'Artist $i'));
        await Future<void>.delayed(Duration.zero);
        engine.emit(PlaybackStatus.playing, 1);
        await Future<void>.delayed(Duration.zero);
        engine.emit(PlaybackStatus.playing, 2);
        await Future<void>.delayed(Duration.zero);
      }
      s.play(_t('last', 'Artist'));
      expect(s.playback.state.events.length, lessThanOrEqualTo(500));
    });

    test('position updates never rebuild Home or change the feed object',
        () async {
      final a = _t('a', 'Artist A');
      s.play(a);
      await s.refreshHome();
      await _flush();
      final feed = s.homeFeed;
      await _listen(engine, 1, 10);
      expect(identical(s.homeFeed, feed), true);
    });
  });

  group('home feed', () {
    final seed = _t('seed', 'Seed Artist');
    final related = [for (var i = 0; i < 16; i++) _t('rel$i', 'Related $i')];

    Future<MusicSession> session(_Repo repo, DateTime Function() clock,
            {List<Song> extraCatalog = const [],
            Map<String, Object?> extra = const {},
            List<Map<String, Object?>> events = const [],
            List<Song> likes = const []}) =>
        _session(repo, clock,
            catalog: [seed, ...related, ...extraCatalog],
            playCounts: {seed.id: 3},
            recent: [seed],
            likes: likes,
            events: events,
            extra: {
              'relatedTracks': {
                seed.id: [for (final song in related) song.toJson()]
              },
              'relatedFetchedAt': {seed.id: day.millisecondsSinceEpoch},
              ...extra,
            });

    test('search results alone never become recommendations', () async {
      final s = await session(_Repo(), () => day);
      final fromSearch = _t('search-only', 'Search Artist');
      s.catalog.register([fromSearch]);
      final feed = s.homeFeed;
      expect(feed.discoveries, isNot(contains(fromSearch)));
      expect(feed.quickPicks, isNot(contains(fromSearch)));
      expect(feed.shelves.expand((shelf) => shelf.tracks),
          isNot(contains(fromSearch)));
      expect(feed.discoveries, contains(related.first));
      await s.close();
    });

    test('hidden songs and artists leave Home and can be restored', () async {
      final s = await session(_Repo(), () => day);
      final hiddenSong = related[0], hiddenArtist = related[1];
      expect(s.homeFeed.discoveries, contains(hiddenSong));
      s.hideTrack(hiddenSong);
      s.hideArtist(hiddenArtist);
      var everywhere = [
        ...s.homeFeed.discoveries,
        ...s.homeFeed.quickPicks,
        ...s.homeFeed.mix,
        ...s.homeFeed.shelves.expand((shelf) => shelf.tracks),
      ];
      expect(everywhere, isNot(contains(hiddenSong)));
      expect(everywhere, isNot(contains(hiddenArtist)));
      expect(s.library.state.hiddenArtists['related 1'], 'Related 1');
      s.unhideTrack(hiddenSong.id);
      s.unhideArtist('related 1');
      everywhere = s.homeFeed.discoveries;
      expect(everywhere, containsAll([hiddenSong, hiddenArtist]));
      await s.close();
    });

    test('skipped songs and artists stop being recommended', () async {
      final skipped = related[2];
      final s = await session(_Repo(), () => day, events: [
        _event(skipped, day.subtract(const Duration(days: 1)), 2),
      ]);
      expect(s.homeFeed.discoveries, isNot(contains(skipped)));
      await s.close();
    });

    test('a skipped artist drops below untouched discoveries', () async {
      final sameArtist = [
        for (var i = 0; i < 3; i++) _t('same$i', 'Skipped Artist')
      ];
      final s =
          await session(_Repo(), () => day, extraCatalog: sameArtist, extra: {
        'relatedTracks': {
          seed.id: [
            for (final song in [...related, ...sameArtist]) song.toJson()
          ]
        },
        'relatedFetchedAt': {seed.id: day.millisecondsSinceEpoch},
      }, events: [
        for (var i = 0; i < 4; i++)
          _event(_t('gone$i', 'Skipped Artist'),
              day.subtract(Duration(hours: i + 1)), 2),
      ]);
      final order = s.homeFeed.discoveries.map((song) => song.id).toList();
      for (final song in sameArtist) {
        expect(
            order.indexOf(song.id), greaterThan(order.indexOf(related.last.id)),
            reason: 'artist skipped repeatedly sorts after fresh artists');
      }
      await s.close();
    });

    test('forgotten favorites surface loved songs quiet for a month', () async {
      final oldFave = _t('old-fave', 'Old Artist');
      final s = await _session(_Repo(), () => day, catalog: [
        seed,
        oldFave,
        ...related
      ], playCounts: {
        seed.id: 3,
        oldFave.id: 4
      }, recent: [
        seed
      ], likes: [
        oldFave
      ], events: [
        for (var i = 0; i < 4; i++)
          _event(oldFave, day.subtract(Duration(days: 45 + i)), 0),
        _event(seed, day.subtract(const Duration(hours: 2)), 0),
      ]);
      final shelf = s.homeFeed.shelves
          .where((shelf) => shelf.title == 'Forgotten favorites')
          .toList();
      expect(shelf, hasLength(1));
      expect(shelf.single.tracks.map((song) => song.id), [oldFave.id]);
      await s.close();
    });

    test('a recently played favorite is not forgotten', () async {
      final s = await session(_Repo(), () => day, likes: [
        seed
      ], events: [
        _event(seed, day.subtract(const Duration(hours: 2)), 0),
      ]);
      expect(s.homeFeed.shelves.map((shelf) => shelf.title),
          isNot(contains('Forgotten favorites')));
      await s.close();
    });

    test('the same day is stable; the next day rotates tied discoveries',
        () async {
      var now = day;
      final s = await session(_Repo(), () => now);
      final first = s.homeFeed;
      final firstPicks = first.quickPicks.map((song) => song.id).toList();
      expect(identical(s.homeFeed, first), true);
      // An unrelated catalog change recomputes but keeps the day's order.
      s.catalog.register([_t('noise', 'Noise Artist')]);
      final again = s.homeFeed;
      expect(identical(again, first), false);
      expect(again.quickPicks.map((song) => song.id), firstPicks);
      now = day.add(const Duration(days: 1));
      final next = s.homeFeed;
      final nextPicks = next.quickPicks.map((song) => song.id).toList();
      expect(nextPicks, isNot(firstPicks));
      final repeated =
          nextPicks.where(firstPicks.contains).where((id) => id != seed.id);
      expect(repeated.length, lessThan(firstPicks.length - 1),
          reason: 'yesterday\'s recommendations are penalised');
      await s.close();
    });

    test('related music refreshes after three days and survives failure',
        () async {
      var now = day;
      final repo = _Repo()..related[seed.id] = related.take(4).toList();
      final s = await _session(repo, () => now,
          catalog: [seed], playCounts: {seed.id: 3}, recent: [seed]);
      await s.refreshHome();
      expect(repo.relatedCalls, 1);
      await s.refreshHome();
      expect(repo.relatedCalls, 1, reason: 'fresh cache is reused');
      now = day.add(const Duration(days: 2));
      await s.refreshHome();
      expect(repo.relatedCalls, 1);
      now = day.add(const Duration(days: 4));
      repo.failRelated = true;
      await s.refreshHome();
      expect(repo.relatedCalls, 2, reason: 'stale cache is refetched');
      expect(s.homeFeed.discoveries, contains(related.first),
          reason: 'a failed refresh keeps the previous list');
      repo.failRelated = false;
      repo.related[seed.id] = [related[10]];
      await s.refreshHome();
      expect(s.homeFeed.discoveries, contains(related[10]));
      await s.close();
    });
  });

  group('persistence', () {
    test('events, hides, cache ages and shown history survive restart',
        () async {
      var now = DateTime(2026, 12, 19, 9);
      SharedPreferences.setMockInitialValues({});
      final repo = _Repo();
      final engine = _Engine();
      final first =
          MusicSession(repository: repo, audioEngine: engine, clock: () => now);
      await first.ready;
      final a = _t('a', 'Artist A');
      first.play(a);
      await _flush();
      await _listen(engine, 1, 40);
      first.play(_t('b', 'Artist B'));
      await _flush();
      first.hideArtist(a);
      first.hideTrack(_t('c', 'Artist C'));
      first.homeFeed;
      await first.save();
      await first.close();

      final restored = MusicSession(
          repository: _Repo(), audioEngine: _Engine(), clock: () => now);
      await restored.ready;
      expect(restored.playback.state.events.single.songId, a.id);
      expect(restored.playback.state.events.single.outcome,
          ListeningOutcome.partial);
      expect(restored.playCounts[a.id], 1);
      expect(restored.library.state.hiddenArtists.keys, ['artist a']);
      expect(restored.library.state.hiddenTracks.keys, ['yt:c']);
      await restored.close();
    });

    test('snapshots from before the event log still load', () async {
      SharedPreferences.setMockInitialValues({
        'stillwave': jsonEncode({
          'playCounts': {'glass': 3},
          'recentlyPlayed': ['glass'],
          'likes': ['glass'],
        })
      });
      final s = MusicSession(persist: false, clock: () => day);
      await s.ready;
      await s.restore();
      expect(s.playCounts['glass'], 3);
      expect(s.playback.state.events, isEmpty);
      expect(s.library.state.hiddenTracks, isEmpty);
      expect(s.homeFeed, isNotNull);
      await s.close();
    });

    test('damaged event rows are dropped without losing the rest', () async {
      final s = await _session(_Repo(), () => day, events: [
        _event(_t('ok', 'Artist'), day, 0),
        {'id': 5},
        {'id': 'x', 'artist': 'y', 'at': 1, 'o': 99},
      ]);
      expect(s.playback.state.events.map((event) => event.songId), ['yt:ok']);
      await s.close();
    });

    test('the saved catalog is capped to referenced and recent tracks',
        () async {
      final liked = _t('liked', 'Artist');
      final many = [for (var i = 0; i < 800; i++) _t('bulk$i', 'Bulk $i')];
      final s = await _session(_Repo(), () => day,
          catalog: [liked, ...many], likes: [liked]);
      await s.save();
      final prefs = await SharedPreferences.getInstance();
      final saved = (jsonDecode(prefs.getString('stillwave')!)
          as Map<String, dynamic>)['catalog'] as List;
      final ids = saved.map((row) => (row as Map)['id']).toList();
      expect(ids, contains(liked.id));
      expect(ids.length, lessThanOrEqualTo(601));
      expect(ids, contains('yt:bulk799'));
      expect(ids, isNot(contains('yt:bulk0')));
      await s.close();
    });
  });

  group('hidden recommendations page', () {
    testWidgets('lists hidden items and restores them', (tester) async {
      final s = MusicSession(persist: false, clock: () => day);
      final song = _t('x', 'Quiet Artist');
      s.hideTrack(song);
      s.hideArtist(song);
      await tester.pumpWidget(MaterialApp(
          theme: stillwaveTheme(Brightness.dark),
          home: Scaffold(body: HiddenRecommendationsPage(s: s))));
      await tester.pump();
      expect(find.text('Quiet Artist'), findsOneWidget);
      expect(find.text('x · Quiet Artist'), findsOneWidget);
      await tester.tap(find.text('Restore').first);
      await tester.pump();
      expect(s.library.state.hiddenArtists, isEmpty);
      expect(s.library.state.hiddenTracks, isNotEmpty);
      await tester.tap(find.text('Restore'));
      await tester.pump();
      expect(find.text('Nothing hidden'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });
  });
}
