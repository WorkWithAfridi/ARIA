import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

Song _track(String id, String artist) =>
    Song(id, id, artist, id, Colors.black, Icons.music_note, 180, videoId: id);
final _history = [
  _track('One', 'Artist One'),
  _track('Two', 'Artist Two'),
  _track('Three', 'Artist Three')
];
final _fresh = [
  for (var i = 0; i < 8; i++) _track('fresh-$i', 'New Artist ${i % 4}')
];
final _next = [
  for (var i = 0; i < 8; i++) _track('next-$i', 'Next Artist ${i % 4}')
];

class _QuickRepository implements MusicRepository, RelatedTracksRepository {
  bool emptyRadio = false, narrowTaste = false, changingTaste = false;
  int radioCalls = 0;
  final queries = <String>[];
  @override
  bool get isOnline => true;
  @override
  List<Song> get tracks => _history;
  List<Song> recommendations(Song seed) => narrowTaste
      ? [for (var i = 0; i < 8; i++) _track('same-artist-$i', seed.artist)]
      : changingTaste && seed.id == _history[1].id
          ? _next
          : _fresh;
  @override
  Future<List<Song>> relatedTracks(Song seed) async {
    radioCalls++;
    return emptyRadio ? [] : recommendations(seed);
  }

  @override
  Future<List<Song>> search(String query) async {
    queries.add(query);
    return query.contains('similar songs') ? _fresh : _history;
  }

  @override
  void close() {}
}

Future<void> _playAndWait(MusicSession s, Song seed, String expected) async {
  final update = s.catalog.stream
      .firstWhere((state) => state.tracks.any((song) => song.id == expected));
  s.play(seed);
  await update;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'short listening history fills six quick picks with familiar and new songs',
      () async {
    final s = MusicSession(persist: false, repository: _QuickRepository());
    await s.ready;
    await _playAndWait(s, _history.first, _fresh.first.id);
    s.play(_history[1]);
    s.play(_history[2]);
    await Future<void>.delayed(Duration.zero);
    final picks = s.quickPicks;
    expect(picks.length, 6);
    expect(picks.where((song) => _fresh.contains(song)).length,
        greaterThanOrEqualTo(3));
    expect(picks.any((song) => _history.contains(song)), true);
    expect(picks.map((song) => song.videoId).toSet().length, 6);
    final unrelated = _track('unrelated', 'Unrelated Artist');
    s.catalog.register([unrelated]);
    expect(s.quickPicks, isNot(contains(unrelated)));
    await s.close();
  });

  test(
      'narrow artist taste still fills six distinct songs instead of enforcing an empty quota',
      () async {
    final s = MusicSession(
        persist: false, repository: _QuickRepository()..narrowTaste = true);
    await s.ready;
    await _playAndWait(s, _history.first, 'same-artist-0');
    expect(s.quickPicks.length, 6);
    expect(
        s.quickPicks.where((song) => song.id.startsWith('same-artist')).length,
        5);
    expect(s.quickPicks.map((song) => song.videoId).toSet().length, 6);
    await s.close();
  });

  test(
      'empty related radio automatically falls back to a contextual song search',
      () async {
    final repository = _QuickRepository()..emptyRadio = true;
    final s = MusicSession(persist: false, repository: repository);
    await s.ready;
    await _playAndWait(s, _history.first, _fresh.first.id);
    expect(repository.queries, contains('Artist One One similar songs'));
    expect(s.quickPicks.length, 6);
    expect(s.quickPicks, contains(_fresh.first));
    await s.close();
  });

  test(
      'a new listening seed updates picks automatically while progress never refetches',
      () async {
    final repository = _QuickRepository()..changingTaste = true;
    final s = MusicSession(persist: false, repository: repository);
    await s.ready;
    await _playAndWait(s, _history.first, _fresh.first.id);
    await _playAndWait(s, _history[1], _next.first.id);
    expect(s.quickPicks.first, _history[1]);
    // Equal-scored discoveries rotate daily, so assert the new seed's
    // recommendations appear rather than one specific song.
    expect(s.quickPicks.any(_next.contains), true);
    final calls = repository.radioCalls;
    for (var i = 0; i < 20; i++) s.playback.tick();
    s.play(_history[1]);
    await Future<void>.delayed(Duration.zero);
    expect(repository.radioCalls, calls);
    expect(s.quickPicks.length, 6);
    await s.close();
  });

  testWidgets(
      'three real results use both visible columns instead of a blank half',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = MusicSession(persist: false);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Align(
                alignment: Alignment.topCenter,
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: QuickPickGrid(s: s, tracks: _history))))));
    await tester.pumpAndSettle();
    final first = tester.getTopLeft(find.text('One'));
    final third = tester.getTopLeft(find.text('Three'));
    expect(third.dx, greaterThan(first.dx));
    expect(third.dy, closeTo(first.dy, .1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });
}
