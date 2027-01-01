import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aria/main.dart';

Song _t(String id, String artist) =>
    Song('yt:$id', 'Song $id', artist, '$id album', 180, videoId: id);

/// An online provider whose radio pages through numbered songs.
class _RadioRepo
    implements MusicRepository, PaginatedRecommendationsRepository {
  _RadioRepo({this.pageSize = 6, this.pages = 4, this.artistOf});
  final int pageSize, pages;
  final String Function(int i)? artistOf;
  final requests = <(String, String?)>[];
  bool fail = false;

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
      {String? pageToken}) async {
    requests.add((seed.id, pageToken));
    if (fail) throw StateError('offline');
    final page = pageToken == null ? 0 : int.parse(pageToken);
    final songs = [
      for (var i = 0; i < pageSize; i++)
        _t(
            '${seed.videoId}-r${page * pageSize + i}',
            artistOf?.call(page * pageSize + i) ??
                'Artist ${page * pageSize + i}')
    ];
    return RecommendationPage(songs,
        nextPageToken: page + 1 < pages ? '${page + 1}' : null);
  }
}

Future<MusicSession> _session(MusicRepository repo,
    {Map<String, Object?> data = const {}}) async {
  SharedPreferences.setMockInitialValues({
    'aria': jsonEncode({'playlists': <String>[], ...data})
  });
  final s = MusicSession(
      persist: false, repository: repo, clock: () => DateTime(2026, 12, 19, 9));
  await s.ready;
  await s.restore();
  return s;
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final a = _t('a', 'Alpha'), b = _t('b', 'Beta'), c = _t('c', 'Gamma');

  group('autoplay keeps the queue going', () {
    test('a short list is extended with the seed radio, page by page',
        () async {
      final repo = _RadioRepo();
      final s = await _session(repo);
      s.playFromCollection(a, [a, b, c],
          source: const QueueSource('Search', '"alpha"'));
      await _settle();
      // Two songs left after `a` is under the threshold: the radios of the
      // songs the listener chose, the last one first, blended together.
      expect(repo.requests.first, ('yt:c', null));
      expect(repo.requests.map((r) => r.$1).toSet(), {a.id, b.id, c.id});
      expect(s.queue.length, 3 + 18);
      expect(s.playback.state.autoplayIds.length, 18);
      expect(s.queueSource?.label, 'Search · "alpha"');
      // Scrolling the queue asks for more: the continuation is used.
      await s.autoplay.loadMore();
      expect(repo.requests.where((r) => r.$2 == '1'), isNotEmpty);
      expect(s.queue.length, greaterThan(3 + 18));
      await s.close();
    });

    test('playing on through the queue keeps topping it up', () async {
      final repo = _RadioRepo(pages: 50);
      final s = await _session(repo);
      s.playFromCollection(a, [a]);
      await _settle();
      for (var i = 0; i < 30; i++) {
        s.next();
        await _settle();
        expect(s.playback.upcomingCount, greaterThanOrEqualTo(1),
            reason: 'step $i');
      }
      // History before the current song is capped.
      final index = s.queue.indexWhere((x) => x.id == s.current.id);
      expect(index, lessThanOrEqualTo(PlaybackViewModel.maxHistory));
      await s.close();
    });

    test('hidden, recent and duplicate songs are skipped; artists spaced',
        () async {
      final repo = _RadioRepo(
          pageSize: 8, artistOf: (i) => i < 5 ? 'Same Artist' : 'Other $i');
      final s = await _session(repo);
      s.library.hideArtist(_t('x', 'Hidden Artist'));
      s.playFromCollection(a, [a]);
      await _settle();
      final added = s.queue
          .where((x) => s.playback.state.autoplayIds.contains(x.id))
          .toList();
      // Never three in a row by one artist.
      for (var i = 2; i < added.length; i++) {
        final run = added.sublist(i - 2, i + 1).map((x) => x.artist).toSet();
        expect(run.length, greaterThan(1),
            reason: added.map((x) => x.artist).join(','));
      }
      expect(added.map((x) => x.id).toSet().length, added.length);
      await s.close();
    });

    test('a failing radio falls back, then shows a retry; off means off',
        () async {
      final repo = _RadioRepo()..fail = true;
      final s = await _session(repo);
      s.setAutoplay(false);
      s.playFromCollection(a, [a]);
      await _settle();
      expect(repo.requests, isEmpty);
      s.setAutoplay(true);
      await _settle();
      expect(repo.requests, isNotEmpty);
      expect(s.autoplay.state.failed, isTrue);
      repo.fail = false;
      await s.autoplay.retry();
      expect(s.autoplay.state.failed, isFalse);
      expect(s.playback.upcomingCount, 6);
      await s.close();
    });

    test('repeat suspends autoplay; demo mode never autoplays', () async {
      final repo = _RadioRepo();
      final s = await _session(repo);
      s.playback.setRepeatMode(QueueRepeat.all);
      s.playFromCollection(a, [a, b]);
      await _settle();
      expect(repo.requests, isEmpty);
      await s.close();
      final demo = MusicSession(persist: false);
      await demo.ready;
      demo.playCollection([songs.first]);
      await _settle();
      expect(demo.queue.length, 1);
      demo.dispose();
    });

    test('two skipped autoplay songs reseed from the last finished song',
        () async {
      final repo = _RadioRepo();
      final s = await _session(repo);
      s.playFromCollection(a, [a, b]);
      await _settle();
      final firstSeed = repo.requests.first.$1;
      final now = DateTime(2026, 12, 19, 9).millisecondsSinceEpoch;
      ListeningEvent event(String id, ListeningOutcome outcome, int at,
              {bool auto = false}) =>
          ListeningEvent(
              songId: id,
              artistKey: 'x',
              startedAt: now + at,
              listenedMs: 1000,
              durationMs: 180000,
              outcome: outcome,
              autoplay: auto);
      final auto = s.queue
          .where((x) => s.playback.state.autoplayIds.contains(x.id))
          .toList();
      s.playback.restore({
        'playbackCurrent': s.current.toJson(),
        'playbackQueue': s.queue.map((x) => x.toJson()).toList(),
        'autoplayQueued': s.playback.state.autoplayIds.toList(),
        'listeningEvents': [
          event(a.id, ListeningOutcome.completed, 1).toJson(),
          event(auto[0].id, ListeningOutcome.skipped, 2, auto: true).toJson(),
          event(auto[1].id, ListeningOutcome.skipped, 3, auto: true).toJson(),
        ],
      });
      await s.autoplay.loadMore();
      expect(repo.requests.last.$1, a.id);
      expect(firstSeed, isNot(a.id));
      await s.close();
    });
  });

  group('queue order', () {
    test('Add to queue goes after earlier queued songs, before the list',
        () async {
      final s = await _session(_RadioRepo()..fail = true);
      s.setAutoplay(false);
      final d = _t('d', 'Delta'), e = _t('e', 'Echo');
      s.playFromCollection(a, [a, b, c]);
      s.addToQueue(d);
      s.addToQueue(e);
      expect(s.queue.map((x) => x.id), [a.id, d.id, e.id, b.id, c.id]);
      s.addToQueue(c, next: true);
      expect(s.queue.map((x) => x.id), [a.id, c.id, d.id, e.id, b.id]);
      // A new list keeps songs you queued and have not heard yet.
      final f = _t('f', 'Fox');
      s.playFromCollection(f, [f, b]);
      expect(s.queue.map((x) => x.id), [f.id, c.id, d.id, e.id, b.id]);
      await s.close();
    });

    test('shuffle is a fixed order; turning it off restores it', () async {
      final s = await _session(_RadioRepo()..fail = true);
      s.setAutoplay(false);
      final list = [for (var i = 0; i < 12; i++) _t('s$i', 'A$i')];
      s.playFromCollection(list.first, list);
      s.setShuffle(true);
      final shuffled = s.queue.map((x) => x.id).toList();
      expect(shuffled.first, list.first.id);
      expect(shuffled.toSet().length, 12);
      final heard = <String>{s.current.id};
      for (var i = 0; i < 11; i++) {
        s.next();
        expect(heard.add(s.current.id), isTrue, reason: 'no repeats');
      }
      s.setShuffle(false);
      s.playFromCollection(list.first, list);
      expect(s.queue.map((x) => x.id), list.map((x) => x.id));
      await s.close();
    });

    test('Previous returns to what actually played', () async {
      final s = await _session(_RadioRepo()..fail = true);
      s.setAutoplay(false);
      s.playFromCollection(a, [a, b, c]);
      s.play(c); // jump ahead
      s.playback.seek(0);
      s.next(-1);
      expect(s.current.id, a.id);
      await s.close();
    });

    test('repeat cycles off, queue, track; old snapshots still restore',
        () async {
      final s = await _session(_RadioRepo(), data: {'repeat': true});
      expect(s.repeatMode, QueueRepeat.one);
      s.cycleRepeat();
      expect(s.repeatMode, QueueRepeat.off);
      s.cycleRepeat();
      expect(s.repeatMode, QueueRepeat.all);
      expect(s.playback.persistedQueue['repeatMode'], 'all');
      await s.close();
    });

    test('queue, sections and resume point round-trip', () async {
      final repo = _RadioRepo();
      final s = await _session(repo);
      s.playFromCollection(a, [a, b],
          source: const QueueSource('Album', 'Alpha', id: 'MPRE1'));
      await _settle();
      s.addToQueue(c);
      s.playback.seek(95);
      final saved = {
        'playbackCurrent': s.current.toJson(),
        'playbackQueue': s.queue.map((x) => x.toJson()).toList(),
        ...s.playback.persistedQueue,
      };
      await s.close();
      final again = await _session(repo, data: saved);
      expect(
          again.queueSource, const QueueSource('Album', 'Alpha', id: 'MPRE1'));
      expect(again.playback.state.userQueued, {c.id});
      expect(again.playback.state.autoplayIds, isNotEmpty);
      expect(again.position, 95);
      await again.close();
    });
  });

  group('sleep timer', () {
    test('end of track pauses instead of moving on', () async {
      final s = await _session(_RadioRepo()..fail = true);
      s.setAutoplay(false);
      s.playFromCollection(a, [a, b]);
      s.sleepTimer.endOfTrack();
      expect(s.sleepTimer.state.endOfTrack, isTrue);
      for (var i = 0; i < 200; i++) {
        s.playback.tick();
      }
      expect(s.current.id, a.id);
      expect(s.playing, isFalse);
      expect(s.sleepTimer.state.active, isFalse);
      await s.close();
    });

    testWidgets('a timed sleep pauses playback', (tester) async {
      final s = MusicSession(persist: false);
      await tester.runAsync(() => s.ready);
      s.playCollection(songs.take(3).toList());
      expect(s.playing, isTrue);
      s.sleepTimer.start(const Duration(minutes: 15));
      expect(s.sleepTimer.state.endsAt, isNotNull);
      await tester.pump(const Duration(minutes: 15, seconds: 1));
      expect(s.playing, isFalse);
      expect(s.sleepTimer.state.active, isFalse);
      s.dispose();
    });
  });

  group('queue screen', () {
    testWidgets('sections, playing from and autoplay', (tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = _RadioRepo();
      late MusicSession s;
      await tester.runAsync(() async {
        s = await _session(repo);
        s.playFromCollection(a, [a, b],
            source: const QueueSource('Album', 'Alpha'));
        await _settle();
        s.addToQueue(c);
      });
      await tester.pumpWidget(MaterialApp(
          theme: ariaTheme(Brightness.dark), home: QueuePage(s: s)));
      await tester.pump();
      expect(find.text('Next in queue'), findsOneWidget);
      expect(find.text('Next from Album · Alpha'), findsOneWidget);
      expect(find.textContaining('Autoplay · similar to'), findsOneWidget);
      expect(find.text('Song c'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('autoplay rows from a liked seed say why', (tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = _RadioRepo();
      late MusicSession s;
      await tester.runAsync(() async {
        s = await _session(repo);
        if (!s.likes.contains(b.id)) s.like(b);
        s.playFromCollection(a, [a, b]);
        await _settle();
      });
      await tester.pumpWidget(MaterialApp(
          theme: ariaTheme(Brightness.dark), home: QueuePage(s: s)));
      await tester.pump();
      expect(
          s.queue.map((song) => s.autoplay.seedFor(song.id)?.id),
          contains(b.id));
      expect(find.textContaining('Because you liked Song b'), findsWidgets);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });
  });
}
