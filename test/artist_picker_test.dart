import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aria/main.dart';

/// Answers artist searches from a fixed table and records the queries.
class _ArtistSearchRepository extends MockMusicRepository
    implements TypedMusicSearchRepository, ProviderCollectionRepository {
  _ArtistSearchRepository(this.artists);
  final Map<String, String> artists; // name -> id
  final queries = <String>[];
  final loaded = <String>[];

  @override
  Future<SearchItemsPage> searchItems(String query, String category) async {
    queries.add(query);
    return SearchItemsPage(items: [
      for (final entry in artists.entries)
        if (entry.key.toLowerCase().contains(query.toLowerCase()))
          SearchHit(kind: 'artist', id: entry.value, title: entry.key),
    ]);
  }

  @override
  Future<SearchItemsPage> searchMore(String pageToken) async =>
      const SearchItemsPage();

  @override
  Future<SearchSuggestionData> searchSuggestions(String query) async =>
      const SearchSuggestionData();

  @override
  Future<ProviderCollectionPage?> loadProviderCollection(String kind, String id,
      {String? pageToken}) async {
    loaded.add(id);
    return ProviderCollectionPage(title: id, tracks: const []);
  }
}

Song _song(String artist, {String title = 'Track', List<Map>? artists}) =>
    Song.fromRow({
      'videoId': 'v-${artist.hashCode}',
      'title': title,
      'artist': artist,
      if (artists != null) 'artists': artists,
    })!;

Future<void> _pumpOpener(WidgetTester tester, MusicSession s, Song song) async {
  await tester.pumpWidget(MaterialApp(
      theme: ariaTheme(Brightness.dark),
      home: Builder(
          builder: (context) => Scaffold(
              body: Center(
                  child: TextButton(
                      onPressed: () => openArtist(context, s, song),
                      child: const Text('artist')))))));
  await tester.tap(find.text('artist'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('a single artist opens straight away', (tester) async {
    final repository = _ArtistSearchRepository({});
    final s = MusicSession(persist: false, repository: repository);
    await _pumpOpener(tester, s, _song('Coldplay'));
    expect(find.byType(ArtistPickerDialog), findsNothing);
    expect(tester.widget<CollectionPage>(find.byType(CollectionPage)).title,
        'Coldplay');
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets('several artists ask which one, with roles', (tester) async {
    final repository = _ArtistSearchRepository(
        {'Calvin Harris': 'UC-calvin', 'Dua Lipa': 'UC-dua'});
    final s = MusicSession(persist: false, repository: repository);
    await _pumpOpener(tester, s,
        _song('Calvin Harris, Dua Lipa', title: 'One Kiss (feat. Young Thug)'));
    expect(find.byType(ArtistPickerDialog), findsOneWidget);
    expect(find.text('Choose an artist'), findsOneWidget);
    expect(find.text('Calvin Harris'), findsOneWidget);
    expect(find.text('Dua Lipa'), findsOneWidget);
    expect(find.text('Young Thug'), findsOneWidget);
    expect(find.text('Featured artist'), findsOneWidget);
    expect(find.text('Artist'), findsNWidgets(2));

    await tester.tap(find.text('Dua Lipa'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final page = tester.widget<CollectionPage>(find.byType(CollectionPage));
    expect(page.title, 'Dua Lipa');
    expect(page.providerId, 'UC-dua',
        reason: 'the id found by the lookup opens the page directly');
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets('provider credits keep their ids', (tester) async {
    final repository = _ArtistSearchRepository({});
    final s = MusicSession(persist: false, repository: repository);
    await _pumpOpener(
        tester,
        s,
        _song('A, B & C', artists: [
          {'name': 'A', 'id': 'id-a'},
          {'name': 'B', 'id': 'id-b'},
          {'name': 'C', 'id': 'id-c'},
        ]));
    expect(find.byType(ListTile), findsNWidgets(3));
    await tester.tap(find.text('C'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
        tester.widget<CollectionPage>(find.byType(CollectionPage)).providerId,
        'id-c');
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets('one act whose name has "&" collapses to one row',
      (tester) async {
    final repository = _ArtistSearchRepository({'Chase & Statues': 'UC-duo'});
    final s = MusicSession(persist: false, repository: repository);
    await _pumpOpener(tester, s, _song('Chase & Statues'));
    // The whole name is checked before it is split.
    expect(repository.queries, contains('Chase & Statues'));
    expect(find.byType(ListTile), findsOneWidget);
    expect(find.text('Chase & Statues'), findsOneWidget);
    await tester.tap(find.text('Chase & Statues'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
        tester.widget<CollectionPage>(find.byType(CollectionPage)).providerId,
        'UC-duo');
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets('offline shows the names without lookups and can cancel',
      (tester) async {
    final repository = _ArtistSearchRepository({'A': 'id-a'});
    final s = MusicSession(persist: false, repository: repository)
      ..setOffline(true);
    await _pumpOpener(tester, s, _song('A & B'));
    expect(repository.queries, isNot(anyOf(contains('A'), contains('B'))));
    expect(find.byType(ListTile), findsNWidgets(2));
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ArtistPickerDialog), findsNothing);
    expect(find.byType(CollectionPage), findsNothing);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });
}
