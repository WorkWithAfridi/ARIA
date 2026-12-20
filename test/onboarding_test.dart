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
    if (query == 'no match') return const SearchItemsPage();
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

/// The intro's album wall drifts forever; tests run with reduced motion.
Widget _still(BuildContext context, Widget? child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: true),
    child: child!);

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

  test('the taste step loads genres and picking an artist adds related ones',
      () async {
    final vm = IntroViewModel(repository: _ArtistRepository());
    vm.selectPage(2);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(vm.state.genres.map((g) => g.title), ['Pop', 'Rock']);
    expect(vm.state.genre?.title, 'Pop');
    expect(vm.state.gridArtists.map((a) => a.title), ['Pop One', 'Pop Two']);
    await vm.toggleArtist(vm.state.gridArtists.first);
    expect(vm.state.pickCount, 1);
    expect(vm.state.gridArtists.map((a) => a.title),
        ['Pop One', 'Friend of pop-1', 'Pop Two']);
    await vm.selectGenre(const MoodTile('Rock', 'rock'));
    expect(vm.state.gridArtists.first.title, 'Pop One',
        reason: 'picks stay when the genre changes');
    await vm.toggleArtist(vm.state.gridArtists.first);
    expect(vm.state.pickCount, 0);
    await vm.close();
  });

  test('the setup step is out of reach until something is picked', () async {
    final vm = IntroViewModel(repository: _SeedRepository());
    vm.selectPage(3);
    expect(vm.state.page, 2);
    expect(vm.state.error, isNotEmpty);
    vm.continueWithoutPicks();
    expect(vm.state.page, 3);
    await vm.close();
  });

  test('artists and songs seed Home, follow the artists and survive restart',
      () async {
    final repository = _ArtistRepository();
    final s = MusicSession(repository: repository);
    await s.ready;
    final steps = <int>[];
    await s.seedTaste(
        TasteSelection(songs: const [
          _seed
        ], artists: const [
          SearchHit(kind: 'artist', id: 'a1', title: 'Name a1'),
          SearchHit(kind: 'artist', id: 'a2', title: 'Name a2'),
        ]),
        steps.add);
    expect(steps, [1, 2]);
    expect(s.tasteSeed, _seed);
    expect(s.extraTasteSeeds.map((song) => song.id), ['a1-top', 'a2-top']);
    expect(s.library.hasSavedCollection('Artist', 'a1'), isTrue);
    expect(s.homeFeed.mix.map((song) => song.id), contains('a1-top'));
    await s.close();
    final restored = MusicSession(repository: _ArtistRepository());
    await restored.ready;
    expect(restored.tasteSeeds.map((song) => song.id),
        ['seed', 'a1-top', 'a2-top']);
    await restored.close();
  });

  test('without following, picked artists are not saved', () async {
    final s = MusicSession(persist: false, repository: _ArtistRepository());
    await s.ready;
    await s.seedTaste(
        const TasteSelection(artists: [
          SearchHit(kind: 'artist', id: 'a1', title: 'Name a1'),
        ], follow: false),
        (_) {});
    expect(s.library.hasSavedCollection('Artist', 'a1'), isFalse);
    expect(s.tasteSeed?.id, 'a1-top');
    await s.close();
  });

  test('going on without picks finishes without a seed', () async {
    final s = MusicSession(persist: false, repository: _SeedRepository());
    await s.ready;
    s.intro.continueWithoutPicks();
    await s.intro.finish();
    expect(s.intro.state.complete, isTrue);
    expect(s.tasteSeed, isNull);
    await s.close();
  });

  for (final (prefs, expected) in [
    (<String, Object>{}, false),
    ({'intro_version': 3}, true),
    ({'intro_version': 3, 'whats_new_version': 1}, false),
  ]) {
    test('What\'s new for $prefs', () async {
      SharedPreferences.setMockInitialValues(prefs);
      final vm = IntroViewModel();
      await vm.initialize(Future.value());
      expect(vm.state.whatsNew, expected);
      if (expected) {
        await vm.dismissWhatsNew();
        expect(vm.state.whatsNew, isFalse);
        expect(
            (await SharedPreferences.getInstance()).getInt('whats_new_version'),
            IntroViewModel.whatsNewVersion);
      }
      await vm.close();
    });
  }

  test('finishing onboarding marks What\'s new as seen', () async {
    final s = MusicSession(repository: _SeedRepository());
    await s.ready;
    s.intro.continueWithoutPicks();
    await s.intro.finish();
    expect((await SharedPreferences.getInstance()).getInt('whats_new_version'),
        IntroViewModel.whatsNewVersion);
    expect(s.showExploreHint, isTrue);
    s.dismissExploreHint();
    expect(s.showExploreHint, isFalse);
    await s.close();
  });

  testWidgets('fresh entry walks the steps and needs a pick before building',
      (tester) async {
    final repository = _SeedRepository();
    final s = MusicSession(persist: false, repository: repository);
    await tester
        .pumpWidget(MaterialApp(builder: _still, home: EntryPage(s: s)));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('All your music.\nTuned to you.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('intro-start')));
    await tester.pumpAndSettle();
    expect(find.text('What’s inside'), findsOneWidget);
    expect(find.bySemanticsLabel('Step 2 of 4'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('intro-tour-continue')));
    await tester.pumpAndSettle();
    expect(find.text('Pick a few artists you love'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(
                find.byKey(const ValueKey('intro-taste-continue')))
            .onPressed,
        isNull);
    await tester.enterText(
        find.byKey(const ValueKey('intro-search')), 'My Vibe');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('intro-song-seed')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('intro-song-seed')));
    await tester.pumpAndSettle();
    expect(find.text('1 picked'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('intro-taste-continue')));
    await tester.pumpAndSettle();
    expect(find.text('Make it yours'), findsOneWidget);
    // System back steps back through the flow instead of leaving it.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Pick a few artists you love'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('intro-taste-continue')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('intro-build')));
    await tester.pumpAndSettle();
    expect(find.byType(Shell), findsOneWidget);
    expect(s.homeFeed.mix, contains(_seed));
    expect(s.homeFeed.mix, isNot(contains(_random)));
    expect(s.playing, false);
    expect(s.playCounts, isEmpty);
    expect(s.showExploreHint, isTrue);
    expect(find.byKey(const ValueKey('explore-hint')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets('search failures and empty matches have a recovery path',
      (tester) async {
    final repository = _SeedRepository()..fail = true;
    final s = MusicSession(persist: false, repository: repository);
    s.intro.selectPage(2);
    await tester
        .pumpWidget(MaterialApp(builder: _still, home: IntroFlow(s: s)));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('intro-search')), 'missing');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Retry search'), findsOneWidget);
    repository.fail = false;
    await tester.enterText(
        find.byKey(const ValueKey('intro-search')), 'no match');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Nothing found. Try another name.'), findsOneWidget);
    expect(s.intro.state.complete, false);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  for (final size in [const Size(320, 568), const Size(1200, 800)]) {
    testWidgets('every step fits $size with large text and keyboard',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final s = MusicSession(persist: false, repository: _SeedRepository());
      await tester.pumpWidget(MaterialApp(
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(1.6),
                  disableAnimations: true,
                  viewInsets: const EdgeInsets.only(bottom: 220)),
              child: child!),
          home: IntroFlow(s: s)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'welcome');
      for (final step in [1, 2]) {
        s.intro.selectPage(step);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'step $step');
      }
      s.intro.continueWithoutPicks();
      await tester.pumpAndSettle();
      expect(find.text('Make it yours'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'setup');
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });
  }
}

class _ArtistRepository extends _SeedRepository
    implements ProviderCollectionRepository, MoodsRepository {
  final collections = <String>[];
  @override
  Future<ProviderCollectionPage?> loadProviderCollection(String kind, String id,
      {String? pageToken}) async {
    collections.add(id);
    final song = Song('$id-top', '$id hit', 'Name $id', '', Colors.black,
        Icons.music_note, 200,
        videoId: '$id-top', providerArtistId: id);
    return ProviderCollectionPage(title: id, tracks: [
      song
    ], sections: [
      ProviderArtistSection('Fans might also like', [
        SearchHit(kind: 'artist', id: '$id-friend', title: 'Friend of $id'),
      ]),
    ]);
  }

  @override
  Future<List<MoodGroup>> moodGroups() async => const [
        MoodGroup('Moods & moments', [MoodTile('Chill', 'chill')]),
        MoodGroup('Genres', [MoodTile('Pop', 'pop'), MoodTile('Rock', 'rock')]),
      ];

  @override
  Future<List<DiscoverySection>> moodSections(MoodTile tile) async => [
        DiscoverySection('a', tile.title, const [], artists: [
          SearchHit(
              kind: 'artist',
              id: '${tile.browseId}-1',
              title: '${tile.title} One'),
          SearchHit(
              kind: 'artist',
              id: '${tile.browseId}-2',
              title: '${tile.title} Two'),
        ]),
      ];
}

class _DelayedRepository extends _SeedRepository {
  final oldSearch = Completer<List<Song>>(),
      newSearch = Completer<List<Song>>();
  @override
  Future<List<Song>> search(String query) =>
      query == 'old' ? oldSearch.future : newSearch.future;
}
