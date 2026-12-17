import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

const _old = Song('old', 'Old Song', 'Familiar Artist', 'Favorite Album',
    Colors.black, Icons.music_note, 180,
    videoId: 'old',
    providerArtistId: 'artist-old',
    providerAlbumId: 'album-old',
    providerPlaylistId: 'playlist-old',
    providerPlaylistName: 'Old Playlist');
const _new = Song('new', 'New Song', 'Fresh Artist', 'New Album', Colors.black,
    Icons.music_note, 180,
    videoId: 'new',
    providerArtistId: 'artist-new',
    providerAlbumId: 'album-new');
const _missing = Song('missing', 'Just a Track', '', 'Just a Track',
    Colors.black, Icons.music_note, 0,
    videoId: 'missing');
const _items = [
  SearchHit(kind: 'artist', id: 'artist-old', title: 'Familiar Artist'),
  SearchHit(kind: 'artist', id: 'artist-new', title: 'Fresh Artist'),
  SearchHit(kind: 'album', id: 'album-old', title: 'Favorite Album'),
  SearchHit(kind: 'album', id: 'album-new', title: 'New Album'),
  SearchHit(kind: 'playlist', id: 'playlist-old', title: 'Old Playlist'),
  SearchHit(kind: 'playlist', id: 'playlist-new', title: 'New Playlist'),
];

class _BrowseRepository
    implements
        MusicRepository,
        TypedMusicSearchRepository,
        ProviderCollectionRepository {
  final queries = <(String, String)>[];
  final opened = <(String, String)>[];
  bool fail = false;
  @override
  bool get isOnline => true;
  @override
  List<Song> get tracks => [_old, _new, _missing];
  @override
  Future<List<Song>> search(String query) async => tracks;
  @override
  Future<SearchItemsPage> searchItems(String query, String category) async {
    queries.add((query, category));
    if (fail) throw StateError('Unavailable');
    return SearchItemsPage(
        items: _items
            .where((item) => '${item.kind}s' == category.toLowerCase())
            .toList());
  }

  @override
  Future<SearchItemsPage> searchMore(String token) async =>
      const SearchItemsPage();
  @override
  Future<SearchSuggestionData> searchSuggestions(String query) async =>
      const SearchSuggestionData();
  @override
  Future<ProviderCollectionPage?> loadProviderCollection(String kind, String id,
      {String? pageToken}) async {
    opened.add((kind, id));
    return ProviderCollectionPage(title: '', tracks: [_new]);
  }

  @override
  void close() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('grids mix familiar and new entities without inventing albums',
      () async {
    final repository = _BrowseRepository();
    final s = MusicSession(persist: false, repository: repository);
    await s.ready;
    s.play(_old);
    s.createPlaylist('Saved collection');
    s.addPlaylistTrack('Saved collection', _old);
    await s.refreshHome();
    final feed = s.homeFeed;
    expect(feed.artists.map((item) => item.title),
        ['Familiar Artist', 'Fresh Artist']);
    expect(feed.artists.first.familiar, true);
    expect(feed.artists.last.familiar, false);
    expect(feed.artists.first.providerId, 'artist-old');
    expect(
        feed.collections.any((item) => item.kind == 'Album' && item.familiar),
        true);
    expect(
        feed.collections.any((item) => item.kind == 'Album' && !item.familiar),
        true);
    expect(
        feed.collections
            .any((item) => item.kind == 'Playlist' && item.familiar),
        true);
    expect(
        feed.collections
            .any((item) => item.kind == 'Playlist' && !item.familiar),
        true);
    expect(feed.collections.map((item) => item.title),
        contains('Saved collection'));
    expect(feed.collections.map((item) => item.title),
        isNot(contains('Just a Track')));
    expect(feed.collections.map((item) => item.id).toSet().length,
        feed.collections.length);
    expect(repository.queries, contains(('Familiar Artist', 'Albums')));
    expect(s.search.state.query, isEmpty);
    expect(s.recent, isEmpty);
    await s.close();
  });

  test(
      'optional discovery failures retain cached cards and restore after restart',
      () async {
    SharedPreferences.setMockInitialValues({});
    final repository = _BrowseRepository();
    final s = MusicSession(persist: false, repository: repository);
    await s.ready;
    await s.refreshHome();
    repository.fail = true;
    await s.refreshHome();
    expect(s.catalog.state.discoveryItems.length, _items.length);
    s.catalog.register([_old]);
    expect(s.catalog.state.discoveryItems.length, _items.length);
    await s.save();
    final restored = MusicSession(
        persist: false, repository: _BrowseRepository()..fail = true);
    await restored.ready;
    await restored.restore();
    expect(restored.catalog.state.discoveryItems.map((item) => item.id),
        s.catalog.state.discoveryItems.map((item) => item.id));
    await s.close();
    await restored.close();
  });

  test(
      'offline grids hide remote-only discovery and include saved local collections',
      () async {
    final s = MusicSession(persist: false);
    s.downloads.restore({
      'downloads': [songs.first.id]
    });
    s.createPlaylist('Offline favorites');
    s.addPlaylistTrack('Offline favorites', songs.first);
    s.setOffline(true);
    final feed = s.homeFeed;
    expect(feed.artists.every((item) => item.providerId == null), true);
    expect(feed.collections.map((item) => item.title),
        contains('Offline favorites'));
    expect(
        feed.collections
            .expand((item) => item.tracks)
            .every((song) => s.downloaded.contains(song.id) && !song.isStream),
        true);
    await s.close();
  });

  for (final kind in ['Artist', 'Album', 'Playlist']) {
    testWidgets(
        '$kind card opens a provider collection without starting playback',
        (tester) async {
      final repository = _BrowseRepository();
      final s = MusicSession(persist: false, repository: repository);
      final item = CollectionPreview(
          id: 'new-$kind',
          kind: kind,
          title: 'New $kind',
          hint: 'To explore',
          familiar: false,
          providerId: 'provider-$kind');
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: CollectionPreviewGrid(s: s, items: [item]))));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New $kind'));
      await tester.pumpAndSettle();
      expect(find.byType(CollectionPage), findsOneWidget);
      expect(repository.opened, [(kind.toLowerCase(), 'provider-$kind')]);
      expect(s.playing, false);
      expect(s.queue, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });
  }

  testWidgets('home replaces the search button with both grids',
      (tester) async {
    final s = MusicSession(persist: false);
    await tester.pumpWidget(MaterialApp(home: HomePage(s: s)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Artists for you'), 400,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Artists for you'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Albums & playlists'), 400,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Albums & playlists'), findsOneWidget);
    expect(find.text('Find something else'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  for (final size in [const Size(320, 568), const Size(1200, 800)]) {
    for (final textScale in [1.0, 1.6]) {
      testWidgets('browse grids fit $size at text scale $textScale',
          (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final s = MusicSession(persist: false);
        final items = [
          for (final kind in ['Artist', 'Album', 'Playlist'])
            CollectionPreview(
                id: kind,
                kind: kind,
                title:
                    'A long collection or artist name that wraps across lines',
                hint: 'From your listening and likes',
                familiar: true)
        ];
        await tester.pumpWidget(MaterialApp(
            theme: stillwaveTheme(Brightness.dark),
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(textScale)),
                child: child!),
            home: Scaffold(
                body: SingleChildScrollView(
                    child: CollectionPreviewGrid(s: s, items: items)))));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        s.dispose();
      });
    }
  }

  test('newer typed discovery wins over a slower previous request', () async {
    final repository = _DelayedBrowseRepository();
    final catalog = CatalogViewModel(repository);
    final old = catalog.discoverItems('old');
    final fresh = catalog.discoverItems('new');
    repository.newRequest.complete();
    await fresh;
    repository.oldRequest.complete();
    await old;
    expect(catalog.state.discoveryItems.every((item) => item.title == 'new'),
        true);
    await catalog.close();
  });
}

class _DelayedBrowseRepository extends _BrowseRepository {
  final oldRequest = Completer<void>(), newRequest = Completer<void>();
  @override
  Future<SearchItemsPage> searchItems(String query, String category) async {
    await (query == 'old' ? oldRequest : newRequest).future;
    return SearchItemsPage(items: [
      SearchHit(
          kind: category.toLowerCase().replaceFirst(RegExp(r's$'), ''),
          id: '$query-$category',
          title: query)
    ]);
  }
}
