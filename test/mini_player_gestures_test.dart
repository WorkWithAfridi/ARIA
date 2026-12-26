import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aria/main.dart';

class _ArtistLookupRepository extends MockMusicRepository
    implements TypedMusicSearchRepository, ProviderCollectionRepository {
  String? loadedArtistId;

  @override
  Future<SearchItemsPage> searchItems(String query, String category) async =>
      const SearchItemsPage(items: [
        SearchHit(kind: 'artist', id: 'unrelated', title: 'Other Artist'),
        SearchHit(kind: 'artist', id: 'artist-profile', title: 'Nora Vale'),
      ]);

  @override
  Future<SearchItemsPage> searchMore(String pageToken) async =>
      const SearchItemsPage();

  @override
  Future<SearchSuggestionData> searchSuggestions(String query) async =>
      const SearchSuggestionData();

  @override
  Future<ProviderCollectionPage?> loadProviderCollection(String kind, String id,
      {String? pageToken}) async {
    loadedArtistId = id;
    return ProviderCollectionPage(title: 'Nora Vale', tracks: [songs.first]);
  }
}

void main() {
  for (final (label, size, bottomInset) in [
    ('compact phone', const Size(320, 568), 0.0),
    ('gesture navigation', const Size(390, 844), 34.0),
    ('three-button navigation', const Size(360, 800), 48.0),
    ('landscape phone', const Size(700, 360), 24.0),
  ]) {
    testWidgets('mini player clears the tab bar on a $label', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.view.padding = FakeViewPadding(bottom: bottomInset);
      tester.view.viewPadding = FakeViewPadding(bottom: bottomInset);
      addTearDown(tester.view.reset);

      final session = MusicSession(persist: false)..play(songs.first);
      await tester.pumpWidget(MaterialApp(home: Shell(state: session)));
      await tester.pump();

      final player = tester.getRect(find.byType(MiniPlayer));
      final nav = tester.getRect(find.byType(NavigationBar));
      final content = tester.getRect(find.byType(AnimatedTabStack));
      // The player floats over the page, just above the bar.
      expect(content.bottom, closeTo(nav.top, .01));
      expect(player.height, closeTo(MiniPlayer.height, .01));
      expect(nav.top - player.bottom, closeTo(8, .01));
      expect(find.byKey(const ValueKey('mini-record')), findsOneWidget);
      expect(nav.bottom, closeTo(size.height - bottomInset, .01));

      await tester.tap(find.descendant(
          of: find.byType(NavigationBar), matching: find.byTooltip('Library')));
      await tester.pump();
      expect(session.tab, NavigationViewModel.library);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      session.dispose();
      // Home's artwork colour lookups time out after 12 s.
      await tester.pump(const Duration(seconds: 13));
    });
  }

  testWidgets('player metadata aligns beside artwork and opens the artist',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);
    final track = Song.fromJson({...songs.first.toJson(), 'videoId': 'stream'});
    final repository = _ArtistLookupRepository();
    final session = MusicSession(persist: false, repository: repository)
      ..play(track);
    await tester.pumpWidget(MaterialApp(home: NowPlaying(s: session)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final title = find.text(track.title);
    final metadata =
        find.ancestor(of: title, matching: find.byType(Column)).first;
    final artist =
        find.descendant(of: metadata, matching: find.text(track.artist));
    final cover = find.byTooltip('View album');
    expect(tester.getTopLeft(title).dx, tester.getTopLeft(artist).dx);
    expect(tester.getTopLeft(title).dx - tester.getTopRight(cover).dx,
        closeTo(10, .01));
    expect(tester.getTopLeft(title).dy, lessThan(tester.getTopLeft(artist).dy));

    await tester.tap(artist);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final profile = tester.widget<CollectionPage>(find.byType(CollectionPage));
    expect(profile.kind, 'Artist');
    expect(profile.title, track.artist);
    expect(repository.loadedArtistId, 'artist-profile');

    await tester.pumpWidget(const SizedBox.shrink());
    session.dispose();
    await tester.pump();
  });

  testWidgets('mini player opens and closes without an artwork hero',
      (tester) async {
    final session = MusicSession(persist: false);
    session.play(songs.first);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Align(
                alignment: Alignment.bottomCenter,
                child: SizedBox(width: 360, child: MiniPlayer(s: session))))));
    await tester.pump();
    expect(find.byType(Hero), findsNothing);

    await tester.drag(find.byType(MiniPlayer), const Offset(0, -90));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.byType(Hero), findsNothing);
    expect(find.byType(NowPlaying), findsOneWidget);

    await tester.drag(find.byTooltip('View album'), const Offset(0, 200));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 380));
    expect(find.byType(NowPlaying), findsNothing);
    expect(find.byType(Hero), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    session.dispose();
    await tester.pump();
  });

  testWidgets('mini player swipes navigate once and open the player',
      (tester) async {
    final session = MusicSession(persist: false);

    session.playCollection(songs.take(3).toList());
    session.play(songs[1]);
    var opened = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Align(
      alignment: Alignment.bottomCenter,
      child: SizedBox(
          width: 360, child: MiniPlayer(s: session, onTap: () => opened++)),
    ))));
    await tester.pump(const Duration(milliseconds: 600));
    final mini = find.byType(MiniPlayer);
    expect(tester.getSize(mini).height, MiniPlayer.height);

    await tester.drag(mini, const Offset(-110, 0));
    await tester.pump();
    expect(session.current.id, songs[0].id);
    await tester.drag(mini, const Offset(110, 0));
    await tester.pump();
    expect(session.current.id, songs[1].id);
    await tester.drag(mini, const Offset(0, -90));
    await tester.pump();
    expect(opened, 1);
    expect(session.current.id, songs[1].id);

    await tester.drag(mini, const Offset(0, 60));
    await tester.pump();
    expect(opened, 1);
    await tester.tap(mini);
    await tester.pump();
    expect(opened, 2);
    final playing = session.playing;
    await tester.tap(find.byTooltip(playing ? 'Pause' : 'Play'));
    await tester.pump();
    expect(session.playing, !playing);
    expect(opened, 2);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    session.dispose();
    await tester.pump();
  });

  group('swiping down on the player', () {
    Future<MusicSession> open(WidgetTester tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final session = MusicSession(persist: false)..play(songs.first);
      await tester.pumpWidget(MaterialApp(home: Shell(state: session)));
      await tester.pump();
      await tester.tap(find.byType(MiniPlayer));
      await tester.pumpAndSettle();
      expect(find.byType(NowPlaying), findsOneWidget);
      return session;
    }

    Future<void> close(WidgetTester tester, MusicSession session) async {
      await tester.pumpWidget(const SizedBox.shrink());
      session.dispose();
      // Home's artwork colour lookups time out after 12 s.
      await tester.pump(const Duration(seconds: 13));
    }

    double top(WidgetTester tester) =>
        tester.getTopLeft(find.byType(Scaffold).last).dy;

    testWidgets('follows the finger and springs back when short',
        (tester) async {
      final session = await open(tester);
      final rest = top(tester);
      final gesture = await tester.startGesture(const Offset(195, 500));
      await gesture.moveBy(const Offset(0, 20));
      await gesture.moveBy(const Offset(0, 60));
      await tester.pump();
      expect(top(tester), greaterThan(rest + 40),
          reason: 'the player moves with the finger');
      expect(find.byType(MiniPlayer), findsOneWidget,
          reason: 'the page underneath stays built to show through');
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.byType(NowPlaying), findsOneWidget);
      expect(top(tester), closeTo(rest, .01));
      await close(tester, session);
    });

    testWidgets('closes past the threshold, anywhere on the screen',
        (tester) async {
      final session = await open(tester);
      await tester.timedDrag(find.byType(NowPlaying), const Offset(0, 240),
          const Duration(milliseconds: 800));
      // The record under the player spins again, so wait out the slide.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(NowPlaying), findsNothing);
      await close(tester, session);
    });

    testWidgets('closes on a quick flick', (tester) async {
      final session = await open(tester);
      await tester.fling(find.byType(NowPlaying), const Offset(0, 60), 1500);
      // The record under the player spins again, so wait out the slide.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(NowPlaying), findsNothing);
      await close(tester, session);
    });

    testWidgets('scrolls the player back up before closing it', (tester) async {
      final session = await open(tester);
      final scroll = find.byType(Scrollable).first;
      await tester.drag(find.byType(NowPlaying), const Offset(0, -150));
      await tester.pumpAndSettle();
      final position = tester.state<ScrollableState>(scroll).position;
      if (position.pixels > 0) {
        // Content taller than the screen: a pull down scrolls it first.
        await tester.drag(
            find.byType(NowPlaying), Offset(0, position.pixels / 2));
        await tester.pumpAndSettle();
        expect(find.byType(NowPlaying), findsOneWidget);
        expect(position.pixels, greaterThan(0));
      }
      await close(tester, session);
    });
  });
}
