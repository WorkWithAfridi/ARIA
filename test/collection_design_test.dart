import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

class _ProfileRepository
    implements MusicRepository, ProviderCollectionRepository {
  final calls = <(String, String)>[];
  final biography = List.filled(
          20, 'A long artist biography with more detail about the music.')
      .join(' ');
  @override
  bool get isOnline => false;
  @override
  List<Song> get tracks => songs;
  @override
  Future<List<Song>> search(String query) async => songs;
  @override
  Future<ProviderCollectionPage?> loadProviderCollection(String kind, String id,
      {String? pageToken}) async {
    calls.add((kind, id));
    return ProviderCollectionPage(
        title: 'Artist profile',
        description: biography,
        tracks: songs.take(3),
        subtitle: 'Provider artist information',
        sections: [
          ProviderArtistSection('Albums', [
            const SearchHit(
                kind: 'album', id: 'album-real', title: 'A real album')
          ]),
          ProviderArtistSection(
              'Top songs',
              songs.take(3).map((song) => SearchHit(
                  kind: 'song', id: song.id, title: song.title, song: song))),
        ]);
  }

  @override
  void close() {}
}

void main() {
  testWidgets(
      'Home View all opens a playlist snapshot without changing playback',
      (tester) async {
    final s = MusicSession(persist: false);
    s.createPlaylist('Quick picks');
    final tracks = s.homeFeed.quickPickPlaylist;
    final queue = s.queue;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: HomePage(s: s))));
    await tester.pumpAndSettle();
    expect(find.text('Play all'), findsNothing);
    final heading = find.ancestor(
        of: find.text('Quick picks'), matching: find.byType(SectionHeading));
    final action =
        find.descendant(of: heading, matching: find.text('View all'));
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    final playlist = tester.widget<CollectionPage>(find.byType(CollectionPage));
    expect(playlist.title, 'Quick picks');
    expect(playlist.kind, 'Mix');
    expect(playlist.items, tracks);
    expect(s.queue, queue);
    expect(s.playing, false);
    s.renamePlaylist('Quick picks', 'Saved playlist');
    await tester.pumpAndSettle();
    expect(find.text('Quick picks'), findsOneWidget);
    expect(find.text('Saved playlist'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets('detail app bars stay transparent at rest and after scrolling',
      (tester) async {
    final s = MusicSession(persist: false);
    await tester.pumpWidget(MaterialApp(
        theme: stillwaveTheme(Brightness.dark),
        home: CollectionPage(
            s: s, title: 'Your mix', kind: 'Mix', items: songs)));
    await tester.pumpAndSettle();
    void transparent() {
      final bar = tester.widget<AppBar>(find.byType(AppBar));
      expect(bar.backgroundColor, Colors.transparent);
      expect(bar.surfaceTintColor, Colors.transparent);
      expect(bar.forceMaterialTransparency, true);
      expect(bar.scrolledUnderElevation, 0);
    }

    transparent();
    await tester.drag(find.byType(ListView).first, const Offset(0, -400));
    await tester.pumpAndSettle();
    transparent();
    expect(stillwaveTheme(Brightness.light).appBarTheme.backgroundColor,
        Colors.transparent);
    expect(stillwaveTheme(Brightness.dark).appBarTheme.backgroundColor,
        Colors.transparent);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets(
      'artist music precedes biography and releases use the shared cover grid',
      (tester) async {
    final repository = _ProfileRepository();
    final s = MusicSession(persist: false, repository: repository);
    await tester.pumpWidget(MaterialApp(
        home: CollectionPage(
            s: s,
            title: 'Artist profile',
            kind: 'Artist',
            providerId: 'artist-real',
            items: songs.take(3).toList())));
    await tester.pumpAndSettle();
    final scroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('Top songs'), 200,
        scrollable: scroll);
    expect(find.text('About the artist'), findsNothing);
    await tester.scrollUntilVisible(find.text('A real album'), 200,
        scrollable: scroll);
    expect(find.byType(CollectionPreviewGrid), findsOneWidget);
    final grid = tester
        .widget<CollectionPreviewGrid>(find.byType(CollectionPreviewGrid));
    expect(grid.items.single.providerId, 'album-real');
    await tester.scrollUntilVisible(find.text('About the artist'), 200,
        scrollable: scroll);
    await tester.ensureVisible(find.text('Read more'));
    await tester.tap(find.text('Read more'));
    await tester.pumpAndSettle();
    expect(find.text('Show less'), findsOneWidget);
    expect(
        tester.widget<Text>(find.text(repository.biography)).maxLines, isNull);
    expect(s.playing, false);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets(
      'playlist artwork uses distinct covers and artist placeholders never use an album photo',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: CollectionArtwork(
                kind: 'Mix', tracks: songs.take(4).toList(), size: 164))));
    await tester.pumpAndSettle();
    expect(find.byType(Art), findsNWidgets(4));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: CollectionArtwork(
                kind: 'Artist', tracks: songs.take(4).toList(), size: 144))));
    await tester.pumpAndSettle();
    expect(find.byType(Art), findsNothing);
    expect(find.byIcon(Icons.person_outline), findsOneWidget);
  });
}
