import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

Song _song(String id, String artist) =>
    Song(id, id, artist, '$id album', Colors.black, Icons.music_note, 180,
        videoId: id);
final _seed = _song('seed', 'My Artist');
final _context = _song('context', 'Related Artist');
final _familiarTrend = _song('familiar-trend', 'My Artist');
final _relatedTrend = _song('related-trend', 'Related Artist');
final _globalTrend = _song('global-trend', 'Another Artist');
final _newRelease = _song('new-release', 'My Artist');

class _SectionRepository
    implements
        MusicRepository,
        HomeDiscoveryRepository,
        RelatedTracksRepository {
  bool failHome = false, failSearch = false, overlap = false;
  int homeCalls = 0;
  @override
  List<Song> get tracks => [_seed];
  @override
  bool get isOnline => true;
  @override
  Future<List<Song>> search(String query) async {
    if (failSearch) throw StateError('Search unavailable');
    return [_context];
  }

  @override
  Future<List<Song>> relatedTracks(Song seed) async => [_context];
  @override
  Future<List<DiscoverySection>> homeSections(
      {String query = '', bool personalized = false}) async {
    homeCalls++;
    if (failHome) throw StateError('Home unavailable');
    return [
      DiscoverySection('trending', 'Trending worldwide',
          overlap ? [_seed] : [_globalTrend, _relatedTrend, _familiarTrend]),
      DiscoverySection('new-music', 'New music', [_newRelease]),
      DiscoverySection(
          'explore', 'Deep cuts', [_song('deep-cut', 'Related Artist')]),
    ];
  }

  @override
  void close() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'seeded home retains trending and new music ranked by listening affinity',
      () async {
    final repository = _SectionRepository();
    final s = MusicSession(persist: false, repository: repository);
    await s.ready;
    await s.seedHomeFromSong(_seed);
    final shelves = s.homeFeed.shelves;
    final trending =
        shelves.singleWhere((shelf) => shelf.title == 'Trending worldwide');
    expect(trending.tracks, [_familiarTrend, _relatedTrend, _globalTrend]);
    expect(shelves.any((shelf) => shelf.title == 'New music'), true);
    expect(shelves.any((shelf) => shelf.title == 'Deep cuts'), true);
    expect(shelves.any((shelf) => shelf.title == 'More like seed'), true);
    expect(s.homeFeed.mix, isNot(contains(_globalTrend)));
    expect(s.homeFeed.mix, contains(_context));
    expect(repository.homeCalls, greaterThanOrEqualTo(1));
    expect(s.playCounts, isEmpty);
    await s.close();
  });

  test('provider shelves remain present after real listening as well as a seed',
      () async {
    final s = MusicSession(persist: false, repository: _SectionRepository());
    await s.ready;
    s.play(_seed);
    await s.refreshHome();
    expect(s.homeFeed.shelves.map((shelf) => shelf.title),
        containsAll(['Trending worldwide', 'New music', 'Deep cuts']));
    expect(
        s.homeFeed.shelves
            .singleWhere((shelf) => shelf.title == 'Trending worldwide')
            .tracks
            .first,
        _familiarTrend);
    await s.close();
  });

  test('small genuine shelves survive overlap with personal quick picks',
      () async {
    final s = MusicSession(
        persist: false, repository: _SectionRepository()..overlap = true);
    await s.ready;
    await s.seedHomeFromSong(_seed);
    expect(s.homeFeed.quickPicks, contains(_seed));
    expect(
        s.homeFeed.shelves
            .singleWhere((shelf) => shelf.title == 'Trending worldwide')
            .tracks,
        [_seed]);
    await s.close();
  });

  test('provider failures preserve cached shelves and fresh personal results',
      () async {
    final repository = _SectionRepository();
    final s = MusicSession(persist: false, repository: repository);
    await s.ready;
    await s.seedHomeFromSong(_seed);
    repository.failHome = true;
    await s.refreshHome();
    expect(s.homeFeed.shelves.map((shelf) => shelf.title),
        contains('Trending worldwide'));
    expect(s.homeFeed.mix, contains(_context));
    expect(s.catalog.state.error, isNotEmpty);
    repository.failHome = false;
    repository.failSearch = true;
    await s.refreshHome();
    expect(
        s.homeFeed.shelves.map((shelf) => shelf.title), contains('New music'));
    expect(s.catalog.state.error, isNotEmpty);
    await s.close();
  });

  test('offline home excludes online shelves', () async {
    final s = MusicSession(persist: false, repository: _SectionRepository());
    await s.ready;
    await s.seedHomeFromSong(_seed);
    s.setOffline(true);
    expect(s.homeFeed.shelves, isEmpty);
    await s.close();
  });
}
