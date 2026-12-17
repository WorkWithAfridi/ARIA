import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

const _seed = Song('seed', 'My Vibe', 'Favorite Artist', 'My Album',
    Colors.black, Icons.music_note, 180,
    videoId: 'seed',
    providerArtistId: 'artist-seed',
    providerAlbumId: 'album-seed');
const _related = Song('related', 'Nearby Sound', 'Related Artist', 'New Album',
    Colors.black, Icons.music_note, 200,
    videoId: 'related',
    providerArtistId: 'artist-related',
    providerAlbumId: 'album-related');
const _random = Song('random', 'Unrelated Chart Song', 'Random Artist', '',
    Colors.black, Icons.music_note, 180,
    videoId: 'random');

class _SeedRepository
    implements
        MusicRepository,
        HomeDiscoveryRepository,
        RelatedTracksRepository,
        TypedMusicSearchRepository {
  final queries = <String>[];
  final typedQueries = <String>[];
  int homeCalls = 0;
  bool fail = false;
  @override
  bool get isOnline => true;
  @override
  List<Song> get tracks => [_random];
  @override
  Future<List<Song>> search(String query) async {
    queries.add(query);
    if (fail) throw StateError('No network');
    if (query == 'no match') return [];
    return query.contains('similar songs') ? [_related] : [_seed];
  }

  @override
  Future<List<DiscoverySection>> homeSections(
      {String query = '', bool personalized = false}) async {
    homeCalls++;
    return [
      DiscoverySection('charts', 'Charts', [_random])
    ];
  }

  @override
  Future<List<Song>> relatedTracks(Song seed) async => fail ? [] : [_related];
  @override
  Future<SearchItemsPage> searchItems(String query, String category) async {
    typedQueries.add(query);
    if (fail) throw StateError('No network');
    return SearchItemsPage(items: [
      SearchHit(
          kind: category.toLowerCase().replaceFirst(RegExp(r's$'), ''),
          id: '$category-id',
          title: 'Seed $category')
    ]);
  }

  @override
  Future<SearchItemsPage> searchMore(String token) async =>
      const SearchItemsPage();
  @override
  Future<SearchSuggestionData> searchSuggestions(String query) async =>
      const SearchSuggestionData();
  @override
  void close() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('fresh installs defer generic discovery until a taste song is chosen',
      () async {
    final repository = _SeedRepository();
    final s = MusicSession(repository: repository);
    await s.ready;
    expect(repository.homeCalls, 0);
    expect(repository.queries, isEmpty);
    expect(repository.typedQueries, isEmpty);
    await s.seedHomeFromSong(_seed);
    expect(repository.homeCalls, 1);
    expect(repository.queries.single,
        contains('Favorite Artist My Vibe similar songs'));
    expect(repository.typedQueries.every((query) => query == 'Favorite Artist'),
        true);
    expect(s.homeFeed.quickPicks, containsAll([_seed, _related]));
    expect(s.homeFeed.mix, contains(_related));
    expect(s.homeFeed.mix, isNot(contains(_random)));
    expect(s.homeFeed.artists.map((item) => item.title),
        isNot(contains('Random Artist')));
    expect(s.playCounts, isEmpty);
    expect(s.recentTracks, isEmpty);
    expect(s.likes, isEmpty);
    expect(s.playing, false);
    expect(s.current, _seed);
    await s.close();
  });

  test('seed and feed survive restart without inventing listening history',
      () async {
    final s = MusicSession(repository: _SeedRepository());
    await s.ready;
    await s.seedHomeFromSong(_seed);
    await s.close();
    final restored = MusicSession(repository: _SeedRepository());
    await restored.ready;
    expect(restored.tasteSeed, _seed);
    expect(restored.homeFeed.mix, contains(_seed));
    expect(restored.homeFeed.mix, contains(_related));
    expect(restored.playCounts, isEmpty);
    expect(restored.likes, isEmpty);
    expect(restored.recentTracks, isEmpty);
    await restored.close();
  });

  test(
      'failed personal discovery keeps the selected mix separate from provider charts',
      () async {
    final repository = _SeedRepository()..fail = true;
    final s = MusicSession(repository: repository);
    await s.ready;
    await s.seedHomeFromSong(_seed);
    expect(s.homeFeed.mix, [_seed]);
    expect(s.catalog.state.error, isNotEmpty);
    expect(repository.homeCalls, 1);
    await s.close();
  });

  test('changing an unfinished taste selection removes old seed candidates',
      () async {
    final s = MusicSession(repository: _SeedRepository());
    await s.ready;
    await s.seedHomeFromSong(_seed);
    await s.seedHomeFromSong(_random);
    expect(s.homeFeed.quickPicks.first, _random);
    expect(s.homeFeed.quickPicks, isNot(contains(_seed)));
    expect(s.homeFeed.mix, isNot(contains(_seed)));
    await s.close();
  });

  test(
      'completion requires a song and saves the profile before the completion flag',
      () async {
    final repository = _SeedRepository();
    final s = MusicSession(repository: repository);
    await s.ready;
    await s.intro.finish();
    expect(s.intro.state.complete, false);
    expect((await SharedPreferences.getInstance()).getInt('intro_version'),
        isNull);
    s.intro.searchSongs('My Vibe', immediately: true);
    await Future<void>.delayed(Duration.zero);
    s.intro.selectSong(s.intro.state.results.single);
    await s.intro.finish();
    expect(s.intro.state.complete, true);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('intro_version'), IntroViewModel.version);
    expect(prefs.getString('stillwave'), contains('tasteSeed'));
    expect(s.playing, false);
    await s.close();
  });

  for (final previous in [
    <String, Object>{},
    {'intro_version': 2},
    {'welcomed': true}
  ]) {
    test('completion compatibility for $previous', () async {
      SharedPreferences.setMockInitialValues(previous);
      final vm = IntroViewModel();
      await vm.initialize(Future.value());
      expect(vm.state.complete, previous.isNotEmpty);
      await vm.close();
    });
  }

  test('late search responses cannot replace newer matches or a selection',
      () async {
    final repository = _DelayedRepository();
    final vm = IntroViewModel(repository: repository);
    vm.searchSongs('old', immediately: true);
    vm.searchSongs('new', immediately: true);
    repository.newSearch.complete([_seed]);
    await Future<void>.delayed(Duration.zero);
    vm.selectSong(_seed);
    repository.oldSearch.complete([_random]);
    await Future<void>.delayed(Duration.zero);
    expect(vm.state.results, [_seed]);
    expect(vm.state.selected, _seed);
    await vm.close();
  });

  testWidgets(
      'fresh entry requires song selection before opening a seeded home',
      (tester) async {
    final repository = _SeedRepository();
    final s = MusicSession(persist: false, repository: repository);
    await tester.pumpWidget(MaterialApp(home: EntryPage(s: s)));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('A home that gets you.'), findsOneWidget);
    await tester.tap(find.text('Skip intro'));
    await tester.pumpAndSettle();
    expect(find.text('What’s your recent listening vibe?'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Build my home'))
            .onPressed,
        isNull);
    await tester.enterText(find.byType(TextFormField), 'My Vibe');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'My Vibe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Build my home'));
    await tester.pumpAndSettle();
    expect(find.byType(Shell), findsOneWidget);
    expect(s.homeFeed.mix, contains(_seed));
    expect(s.homeFeed.mix, isNot(contains(_random)));
    expect(s.playing, false);
    expect(s.playCounts, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets('search failures and empty matches have a recovery path',
      (tester) async {
    final repository = _SeedRepository()..fail = true;
    final s = MusicSession(persist: false, repository: repository);
    await tester.pumpWidget(MaterialApp(home: IntroFlow(s: s)));
    await tester.tap(find.text('Skip intro'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'missing');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Retry search'), findsOneWidget);
    repository.fail = false;
    await tester.enterText(find.byType(TextFormField), 'no match');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('No songs found. Try another title or artist.'),
        findsOneWidget);
    expect(s.intro.state.complete, false);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  for (final size in [const Size(320, 568), const Size(1200, 800)]) {
    testWidgets('song picker fits $size with large text and keyboard',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final s = MusicSession(persist: false, repository: _SeedRepository());
      s.intro.selectPage(3);
      await tester.pumpWidget(MaterialApp(
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(1.6),
                  viewInsets: const EdgeInsets.only(bottom: 220)),
              child: child!),
          home: IntroFlow(s: s)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });
  }
}

class _DelayedRepository extends _SeedRepository {
  final oldSearch = Completer<List<Song>>(),
      newSearch = Completer<List<Song>>();
  @override
  Future<List<Song>> search(String query) =>
      query == 'old' ? oldSearch.future : newSearch.future;
}
