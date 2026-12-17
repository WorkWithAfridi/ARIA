import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

const _nora = Song('remote-a', 'Soft Light', 'Nora Vale', 'Soft Light',
    Colors.black, Icons.music_note, 180,
    videoId: 'remote-a');
const _noraB = Song('remote-b', 'Blue Hour', 'Nora Vale', 'Blue Hour',
    Colors.black, Icons.music_note, 180,
    videoId: 'remote-b');
const _mira = Song('remote-c', 'Open Window', 'Mira Sol', 'Open Window',
    Colors.black, Icons.music_note, 180,
    videoId: 'remote-c');

class _HomeRepository implements MusicRepository {
  final queries = <String>[];
  @override
  List<Song> get tracks => const [_nora, _noraB, _mira];
  @override
  bool get isOnline => true;
  @override
  Future<List<Song>> search(String query) async {
    queries.add(query);
    return tracks;
  }

  @override
  void close() {}
}

const _discovery = Song('remote-d', 'New Direction', 'New Artist',
    'New Direction', Colors.black, Icons.music_note, 180,
    videoId: 'remote-d');
const _discoveryAlias = Song('alias-d', 'New Direction', 'New Artist',
    'New Direction', Colors.black, Icons.music_note, 180,
    videoId: 'remote-d');
const _unknown = Song('remote-e', 'Unknown Artist Track', '', '', Colors.black,
    Icons.music_note, 0,
    videoId: 'remote-e');

class _RelatedHomeRepository extends _HomeRepository
    implements RelatedTracksRepository {
  bool failRelated = false;
  int relatedCalls = 0;
  @override
  List<Song> get tracks => [...super.tracks, _unknown];
  @override
  Future<List<Song>> relatedTracks(Song seed) async {
    relatedCalls++;
    if (failRelated) throw StateError('Unavailable');
    return [_discovery, _discoveryAlias, _noraB];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('first launch uses discovery without fabricated listening history',
      () async {
    final repository = _HomeRepository();
    final session = MusicSession(persist: false, repository: repository);
    await session.ready;

    expect(session.recentTracks, isEmpty);
    expect(session.homeRecommendationTitle, 'Fresh discoveries');
    expect(session.homeDiscoveryQuery, contains('new music'));
    expect(session.quickPicks, isNotEmpty);
    expect(session.homeFeed.personalized, false);

    await session.close();
  });

  test('successful play history changes the home recommendation query',
      () async {
    final repository = _HomeRepository();
    final session = MusicSession(persist: false, repository: repository);
    await session.ready;
    session.play(_nora);
    session.play(_nora);
    await session.refreshHome();

    expect(session.playCounts[_nora.id], 2);
    expect(session.recentTracks.first.id, _nora.id);
    expect(
        session.homeRecommendationTitle, 'Because you listened to Nora Vale');
    expect(repository.queries.last, contains('Nora Vale Soft Light'));
    expect(session.quickPicks.first.id, _nora.id);
    expect(
        session.homeRecommendations
            .where((song) => song.artist == 'Nora Vale')
            .length,
        lessThanOrEqualTo(2));
    expect(
        session.quickPicks.where((song) => song.artist == 'Nora Vale').length,
        lessThanOrEqualTo(2));

    await session.close();
  });

  test('recent searches provide discovery context before a listener has plays',
      () async {
    final repository = _HomeRepository();
    final session = MusicSession(persist: false, repository: repository);
    await session.ready;
    session.rememberSearch('dream pop');
    await session.refreshHome();

    expect(session.homeRecommendationTitle, 'Based on your recent searches');
    expect(repository.queries.last, contains('dream pop similar music'));

    await session.close();
  });

  test('likes alone personalize home and fetch related discoveries', () async {
    final repository = _RelatedHomeRepository();
    final session = MusicSession(persist: false, repository: repository);
    await session.ready;
    session.like(_nora);
    await session.refreshHome();

    final feed = session.homeFeed;
    expect(feed.personalized, true);
    expect(feed.quickPicks.first, _nora);
    expect(feed.quickPicks, contains(_discovery));
    expect(feed.quickPicks, contains(_noraB));
    expect(feed.mix, contains(_nora));
    expect(feed.mix, contains(_discovery));
    expect(feed.shelves.first.title, 'More like Soft Light');
    expect(feed.shelves.first.hint, contains('liked'));
    expect(repository.relatedCalls, greaterThan(0));
    expect(session.recentTracks, isEmpty);
    await session.close();
  });

  test('discoveries exclude listened and liked tracks and deduplicate videos',
      () async {
    final session =
        MusicSession(persist: false, repository: _RelatedHomeRepository());
    await session.ready;
    session.play(_nora);
    session.like(_mira);
    await session.refreshHome();

    final feed = session.homeFeed;
    expect(feed.discoveries, isNot(contains(_nora)));
    expect(feed.discoveries, isNot(contains(_mira)));
    for (final tracks in [
      feed.quickPicks,
      ...feed.shelves.map((shelf) => shelf.tracks)
    ]) {
      final videos = tracks.map((song) => song.videoId ?? song.id).toList();
      expect(videos.toSet().length, videos.length);
    }
    expect(
        feed.mix.map((song) => song.videoId).toSet().length, feed.mix.length);
    expect(feed.shelves.every((shelf) => shelf.tracks.isNotEmpty), true);
    await session.close();
  });

  test('recent listening can overtake an older frequent track', () async {
    final session = MusicSession(persist: false, repository: _HomeRepository());
    await session.ready;
    session.play(_nora);
    session.play(_nora);
    session.play(_mira);
    session.play(_mira);
    expect(session.homeFeed.quickPicks.first, _mira);
    await session.close();
  });

  test('optional related failures retain familiar picks', () async {
    final repository = _RelatedHomeRepository()..failRelated = true;
    final session = MusicSession(persist: false, repository: repository);
    await session.ready;
    session.like(_nora);
    await session.refreshHome();
    expect(session.homeFeed.quickPicks, contains(_nora));
    expect(session.homeFeed.mix, isNotEmpty);
    expect(session.catalog.state.loading, false);
    await session.close();
  });

  test('offline home only includes playable saved tracks and skips refresh',
      () async {
    final session = MusicSession(persist: false);
    await session.ready;
    session.downloads.restore({
      'downloads': [songs.first.id, _nora.id]
    });
    session.setOffline(true);
    await session.refreshHome();
    final feed = session.homeFeed;
    expect(feed.mix, [songs.first]);
    expect(feed.quickPicks, [songs.first]);
    session.downloads.restore({'downloads': <String>[]});
    expect(session.homeFeed.mix, isEmpty);
    await session.close();

    final repository = _RelatedHomeRepository();
    final onlineSession = MusicSession(persist: false, repository: repository);
    await onlineSession.ready;
    await onlineSession.refreshHome();
    onlineSession.setOffline(true);
    final calls = repository.queries.length;
    await onlineSession.refreshHome();
    expect(repository.queries.length, calls);
    expect(onlineSession.homeFeed.mix, isEmpty);
    await onlineSession.close();
  });

  testWidgets(
      'home listening subscriptions ignore progress but notice repeat plays',
      (tester) async {
    final session = MusicSession(persist: false);
    var builds = 0;
    await tester.pumpWidget(SessionView(
        session: session,
        aspects: const [SessionAspect.listening],
        builder: (_) {
          builds++;
          return const SizedBox();
        }));
    session.play(songs.first);
    await tester.pumpAndSettle();
    final afterPlay = builds;
    session.playback.tick();
    await tester.pumpAndSettle();
    expect(builds, afterPlay);
    session.play(songs.first);
    await tester.pumpAndSettle();
    expect(builds, afterPlay + 1);
    await tester.pumpWidget(const SizedBox());
    session.dispose();
  });

  testWidgets('home mix opens its playlist without changing playback',
      (tester) async {
    final session = MusicSession(persist: false, repository: _HomeRepository());
    await tester.runAsync(() async {
      await session.ready;
      await session.refreshHome();
    });
    final mix = session.homeFeed.mix;
    final previousQueue = session.queue;
    final previousTrack = session.current;
    await tester.pumpWidget(MaterialApp(home: HomePage(s: session)));
    await tester.pumpAndSettle();
    expect(find.text('Find your sound'), findsOneWidget);
    await tester.tap(find.text('View playlist'));
    await tester.pumpAndSettle();
    expect(find.byType(CollectionPage), findsOneWidget);
    final playlist = tester.widget<CollectionPage>(find.byType(CollectionPage));
    expect(playlist.items, mix);
    expect(playlist.kind, 'Mix');
    expect(session.queue, previousQueue);
    expect(session.current, previousTrack);
    expect(session.playing, false);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    session.dispose();
  });
}
