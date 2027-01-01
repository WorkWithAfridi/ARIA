import 'dart:convert';

import 'package:aria/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Song _t(String id, String artist) =>
    Song('yt:$id', 'Song $id', artist, '$id album', 180, videoId: id);

/// Songs named `<mood>-<n>`; the radio of a song plays 80% its own mood and
/// some of the other, in an order that depends on the seed.
class _MoodRepo implements MusicRepository, PaginatedRecommendationsRepository {
  final requests = <String>[];

  /// Artists who record in both moods would blur the test.
  static Song song(String mood, int n) =>
      _t('$mood-$n', '$mood artist ${n % 25}');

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
    requests.add(seed.id);
    final parts = seed.videoId!.split('-');
    final mood = parts.first, n = int.parse(parts.last);
    final other = mood == 'calm' ? 'loud' : 'calm';
    final page = int.parse(pageToken ?? '0');
    return RecommendationPage([
      for (var i = page * 25; i < page * 25 + 25; i++)
        i % 5 == 4
            ? song(other, (n * 3 + i) % 120)
            : song(mood, (n * 7 + i * 3 + 1) % 120)
    ], nextPageToken: page < 3 ? '${page + 1}' : null);
  }
}

class _Listener {
  _Listener(this.s, this.at, this.advance);
  final DateTime Function() at;
  final MusicSession s;
  final void Function(Duration) advance;

  /// The demo transport measures no listening, so say what was heard.
  void _heard(int seconds, ListeningOutcome outcome, ListenEnd end) {
    final song = s.current;
    final auto = s.playback.state.autoplayIds.contains(song.id);
    s.playback.recordListening(ListeningEvent(
        songId: song.id,
        artistKey: homeArtistKey(song),
        startedAt: at().millisecondsSinceEpoch - seconds * 1000,
        listenedMs: seconds * 1000,
        durationMs: 180000,
        outcome: outcome,
        end: end,
        picker: auto ? s.autoplay.sourceFor(song.id) : null,
        autoplay: auto));
  }

  /// Lets the current song play to its end.
  Future<void> finish() async {
    advance(const Duration(seconds: 180));
    _heard(180, ListeningOutcome.completed, ListenEnd.finished);
    for (var i = 0; i < 181; i++) {
      final before = s.current.id;
      s.playback.tick();
      if (s.current.id != before) break;
    }
    await settle();
  }

  Future<void> skip({int after = 4}) async {
    advance(Duration(seconds: after));
    _heard(after, ListeningOutcome.skipped, ListenEnd.next);
    s.next();
    await settle();
  }

  static Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DateTime now;

  Future<(MusicSession, _MoodRepo, _Listener)> start(
      {Map<String, Object?> learned = const {},
      Map<String, Object?> data = const {},
      bool persist = false}) async {
    SharedPreferences.setMockInitialValues({
      'aria': jsonEncode({'playlists': <String>[], ...data}),
      if (learned.isNotEmpty) 'aria.learning': jsonEncode(learned),
    });
    now = DateTime(2026, 12, 19, 9);
    final repo = _MoodRepo();
    final s =
        MusicSession(persist: persist, repository: repo, clock: () => now);
    await s.ready;
    if (!persist) await s.restore();
    return (s, repo, _Listener(s, () => now, (by) => now = now.add(by)));
  }

  List<Song> upcoming(MusicSession s) {
    final at = s.queue.indexWhere((x) => x.id == s.current.id);
    return s.queue.sublist(at + 1);
  }

  String mood(Song song) => song.videoId!.split('-').first;

  test('fifty songs on autoplay: no recording twice, artists apart', () async {
    final (s, _, listener) = await start();
    final seed = _MoodRepo.song('calm', 1);
    s.playFromCollection(seed, [seed]);
    await _Listener.settle();
    final played = <Song>[s.current];
    while (played.length < 50) {
      await listener.finish();
      played.add(s.current);
    }
    expect({for (final song in played) songIdentity(song)}.length, 50);
    for (var i = 1; i < played.length; i++) {
      expect(played[i].artist, isNot(played[i - 1].artist), reason: 'at $i');
    }
    // Nothing was skipped, so the direction must hold.
    final calm = played.where((x) => mood(x) == 'calm').length;
    // ignore: avoid_print
    print('kept the mood for $calm of 50');
    // Varies with when the taste model finishes training; was 20 before.
    expect(calm, greaterThan(25));
    await s.close();
  });

  test('two skips turn the queue to what the listener lets play', () async {
    final (s, _, listener) = await start();
    // Starts in one mood, but everything of it is skipped and the other is
    // played through.
    final list = [_MoodRepo.song('calm', 1), _MoodRepo.song('loud', 2)];
    s.playFromCollection(list.last, list);
    await _Listener.settle();
    await listener.finish();
    var skips = 0;
    for (var i = 0; i < 12 && skips < 2; i++) {
      if (mood(s.current) == 'calm') {
        await listener.skip();
        skips++;
      } else {
        await listener.finish();
      }
    }
    // The taste model trains in an isolate.
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    final next = upcoming(s).take(10).map(mood).toList();
    expect(next.where((m) => m == 'loud').length, greaterThanOrEqualTo(7),
        reason: next.join(','));
    await s.close();
  });

  test('one stray song does not change the direction', () async {
    final (s, _, listener) = await start();
    final list = [for (var i = 0; i < 4; i++) _MoodRepo.song('calm', i * 9)];
    s.playFromCollection(list.first, list);
    await _Listener.settle();
    for (var i = 0; i < 4; i++) {
      await listener.finish();
    }
    s.addToQueue(_MoodRepo.song('loud', 50), next: true);
    await listener.finish();
    expect(mood(s.current), 'loud');
    await listener.finish();
    final next = upcoming(s).take(10).map(mood).toList();
    expect(next.where((m) => m == 'calm').length, greaterThanOrEqualTo(6),
        reason: next.join(','));
    await s.close();
  });

  test('queued songs never move or vanish when the queue re-ranks', () async {
    final (s, _, listener) = await start();
    final seed = _MoodRepo.song('calm', 1);
    s.playFromCollection(seed, [seed]);
    await _Listener.settle();
    final mine = [_t('mine-1', 'Me'), _t('mine-2', 'Me too')];
    mine.forEach(s.addToQueue);
    s.like(_MoodRepo.song('calm', 30));
    s.autoplay.setMix(QueueMix.discover);
    await _Listener.settle();
    expect(upcoming(s).take(2), mine);
    await listener.skip();
    expect(s.current, mine.first);
    expect(upcoming(s).first, mine.last);
    await s.close();
  });

  test('not now drops the artist from this run only', () async {
    final (s, _, _) = await start();
    final seed = _MoodRepo.song('calm', 1);
    s.playFromCollection(seed, [seed]);
    await _Listener.settle();
    final song = upcoming(s)[3];
    s.notNow(song);
    await _Listener.settle();
    expect(upcoming(s).map((x) => x.artist), isNot(contains(song.artist)));
    expect(upcoming(s).length, greaterThan(10));
    expect(s.library.state.hiddenArtists, isEmpty);
    // For the song playing it also moves on.
    final playing = s.current;
    s.notNow(playing);
    expect(s.current, isNot(playing));
    await s.close();
  });

  test('more like this brings in the song’s radio', () async {
    final (s, repo, _) = await start();
    final seed = _MoodRepo.song('calm', 1);
    s.playFromCollection(seed, [seed]);
    await _Listener.settle();
    final before = upcoming(s).where((x) => mood(x) == 'loud').length;
    final loud = _MoodRepo.song('loud', 40);
    await s.autoplay.moreLike(loud);
    expect(repo.requests, contains(loud.id));
    expect(upcoming(s).where((x) => mood(x) == 'loud').length,
        greaterThan(before));
    await s.close();
  });

  test('learning is saved under its own key and comes back', () async {
    final (s, repo, listener) = await start(persist: true);
    final seed = _MoodRepo.song('calm', 1);
    s.playFromCollection(seed, [seed]);
    await _Listener.settle();
    await listener.finish();
    await listener.finish();
    s.autoplay.setMix(QueueMix.discover);
    final updates = s.learning.ranker.updates;
    expect(updates, greaterThan(0));
    await s.save();
    final prefs = await SharedPreferences.getInstance();
    final main = jsonDecode(prefs.getString('aria')!) as Map;
    expect(main.keys, isNot(contains('radioLists')));
    final saved = prefs.getString('aria.learning')!;
    // Browser storage is small: two songs must not cost much.
    expect(saved.length, lessThan(120000));
    await s.close();

    final (again, other, _) = await start(
        learned: (jsonDecode(saved) as Map).cast<String, Object?>());
    expect(again.learning.ranker.updates, updates);
    expect(again.autoplay.state.mix, QueueMix.discover);
    expect(other.requests, isEmpty);
    expect(repo.requests, isNotEmpty);
    await again.close();
  });

  test('radios saved by older versions are still read', () async {
    final (s, _, _) = await start(data: {
      'radioLists': {
        'yt:old': ['yt:x', 'yt:y', 'yt:z']
      }
    });
    await s.save();
    final prefs = await SharedPreferences.getInstance();
    final learned = jsonDecode(prefs.getString('aria.learning')!) as Map;
    expect((learned['radios'] as Map).keys, contains('yt:old'));
    await s.close();
  });

  test('reset forgets what was learned and keeps the library', () async {
    final (s, _, listener) = await start();
    final seed = _MoodRepo.song('calm', 1);
    s.like(seed);
    s.playFromCollection(seed, [seed]);
    await _Listener.settle();
    await listener.finish();
    await listener.finish();
    s.resetTaste();
    expect(s.learning.ranker.updates, 0);
    expect(s.likes, contains(seed.id));
    expect(s.playback.state.events, isNotEmpty);
    await s.close();
  });

  testWidgets('Your taste: mix, tastes, figures and reset', (tester) async {
    tester.view.physicalSize = const Size(420, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    late MusicSession s;
    await tester.runAsync(() async {
      final (session, _, listener) = await start();
      s = session;
      final list = [for (var i = 0; i < 5; i++) _MoodRepo.song('calm', i)];
      list.forEach(s.like);
      s.playFromCollection(list.last, list);
      await _Listener.settle();
      await listener.finish();
      await listener.skip();
    });
    await tester.pumpWidget(
        MaterialApp(theme: ariaTheme(Brightness.dark), home: TastePage(s: s)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('queue-mix-familiar')));
    await tester.pumpAndSettle();
    expect(s.autoplay.state.mix, QueueMix.familiar);
    expect(s.tastes, isNotEmpty);
    final taste = s.tastes.first;
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(s.tastes.firstWhere((t) => t.id == taste.id).muted, isTrue);
    expect(find.textContaining('Not used for picks'), findsOneWidget);
    await tester.tap(find.text('Rename').first);
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('taste-name')), 'Evenings');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Evenings'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('taste-reset')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(find.text('Evenings'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
    await tester.pump(const Duration(seconds: 5));
  });

  for (final size in const [Size(320, 700), Size(1200, 800)]) {
    testWidgets('Your taste and the queue fit large text at $size',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late MusicSession s;
      await tester.runAsync(() async {
        final (session, _, _) = await start();
        s = session;
        final list = [for (var i = 0; i < 5; i++) _MoodRepo.song('calm', i)];
        list.forEach(s.like);
        s.playFromCollection(list.last, list);
        await _Listener.settle();
      });
      for (final page in [TastePage(s: s), QueuePage(s: s)]) {
        await tester.pumpWidget(MaterialApp(
            theme: ariaTheme(Brightness.dark),
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(2)),
                child: child!),
            home: page));
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull, reason: '$page');
      }
      await tester.pumpWidget(const SizedBox());
      s.dispose();
      await tester.pump(const Duration(seconds: 20));
    });
  }
}
