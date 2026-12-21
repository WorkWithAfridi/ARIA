import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

Future<MusicSession> _pump(
    WidgetTester tester, Size size, Widget Function(MusicSession) page,
    {Set<Feature> features = const {Feature.desktopLayouts},
    MusicRepository repository = const MockMusicRepository()}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  Features.debugUse(Features.only(features));
  final s = MusicSession(persist: false, repository: repository);
  await tester.pumpWidget(SessionScope(
      session: s,
      child:
          MaterialApp(theme: stillwaveTheme(Brightness.dark), home: page(s))));
  await tester.pump(const Duration(milliseconds: 200));
  return s;
}

Future<void> _finish(WidgetTester tester, MusicSession s) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 13));
  s.dispose();
}

class _SuggestionRepository extends MockMusicRepository
    implements TypedMusicSearchRepository {
  @override
  Future<SearchSuggestionData> searchSuggestions(String query) async =>
      const SearchSuggestionData(queries: ['Ambient music', 'Ambient piano']);

  @override
  Future<SearchItemsPage> searchItems(String query, String category) async =>
      const SearchItemsPage();

  @override
  Future<SearchItemsPage> searchMore(String pageToken) async =>
      const SearchItemsPage();
}

void main() {
  tearDown(() => Features.debugUse(null));

  testWidgets('keyboard chooses and submits a search suggestion',
      (tester) async {
    final s = await _pump(
        tester, const Size(1000, 800), (s) => Scaffold(body: SearchPage(s: s)),
        features: const {Feature.desktopInput},
        repository: _SuggestionRepository());
    await tester.enterText(find.byType(TextField), 'am');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    final tile = find.ancestor(
        of: find.text('Ambient piano'), matching: find.byType(ListTile));
    expect(tester.widget<ListTile>(tile).selected, isTrue);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(s.search.state.query, 'Ambient piano');
    expect(s.search.state.submitted, isTrue);
    await _finish(tester, s);
  });

  testWidgets('settings: a wide window shows one group at a time',
      (tester) async {
    final s =
        await _pump(tester, const Size(1300, 900), (s) => SettingsPage(s: s));
    expect(find.byKey(const ValueKey('settings-groups')), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Offline mode'), findsNothing);

    await tester.tap(
        find.byKey(const ValueKey('settings-group-Downloads & connection')));
    await tester.pumpAndSettle();
    expect(find.text('Offline mode'), findsOneWidget);
    expect(find.text('Appearance'), findsNothing);

    await tester
        .tap(find.byKey(const ValueKey('settings-group-Make it yours')));
    await tester.pumpAndSettle();
    expect(find.text('Replay introduction'), findsOneWidget);
    await _finish(tester, s);
  });

  testWidgets('settings: narrow windows and phones keep the one list',
      (tester) async {
    var s =
        await _pump(tester, const Size(700, 900), (s) => SettingsPage(s: s));
    expect(find.byKey(const ValueKey('settings-groups')), findsNothing);
    expect(find.text('Appearance'), findsOneWidget);
    await _finish(tester, s);

    s = await _pump(tester, const Size(1300, 900), (s) => SettingsPage(s: s),
        features: const {});
    expect(find.byKey(const ValueKey('settings-groups')), findsNothing);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Offline mode'), findsOneWidget);
    await _finish(tester, s);
  });

  testWidgets('song lists become a table on a wide window', (tester) async {
    final s = await _pump(
        tester,
        const Size(1300, 1200),
        (s) => CollectionPage(
            s: s,
            title: 'Mix',
            items: s.knownTracks.take(5).toList(),
            kind: 'Album'));
    expect(find.byType(TrackTableHeader), findsOneWidget);
    expect(find.text('Album'), findsWidgets);
    expect(find.text('Time'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^\d+:\d\d$')), findsWidgets);
    await _finish(tester, s);
  });

  testWidgets('narrow windows and phones keep the two-line rows',
      (tester) async {
    var s = await _pump(
        tester,
        const Size(800, 1200),
        (s) => CollectionPage(
            s: s,
            title: 'Mix',
            items: s.knownTracks.take(5).toList(),
            kind: 'Album'));
    expect(find.byType(TrackTableHeader), findsNothing);
    await _finish(tester, s);
    s = await _pump(
        tester,
        const Size(1300, 1200),
        (s) => CollectionPage(
            s: s,
            title: 'Mix',
            items: s.knownTracks.take(5).toList(),
            kind: 'Album'),
        features: const {});
    expect(find.byType(TrackTableHeader), findsNothing);
    await _finish(tester, s);
  });

  testWidgets('the rail has Settings and Equalizer on desktop only',
      (tester) async {
    var s = await _pump(tester, const Size(1300, 900),
        (s) => Scaffold(body: AppNavigation(s: s, rail: true)));
    expect(find.byKey(const ValueKey('rail-settings')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('rail-equalizer')));
    await tester.pumpAndSettle();
    expect(find.byType(EqualizerPage), findsOneWidget);
    await _finish(tester, s);

    s = await _pump(tester, const Size(1300, 900),
        (s) => Scaffold(body: AppNavigation(s: s, rail: true)));
    await tester.tap(find.byKey(const ValueKey('rail-settings')));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    await _finish(tester, s);

    s = await _pump(tester, const Size(1300, 900),
        (s) => Scaffold(body: AppNavigation(s: s, rail: true)),
        features: const {});
    expect(find.byKey(const ValueKey('rail-settings')), findsNothing);
    await _finish(tester, s);
  });

  testWidgets('the dock heart follows a like toggle', (tester) async {
    final s = await _pump(
        tester,
        const Size(1100, 700),
        (s) => Scaffold(
            body: Align(
                alignment: Alignment.bottomCenter,
                child: NowPlayingBar(s: s))),
        features: const {Feature.desktopShell});
    expect(s.hasCurrent, isTrue);
    final wasLiked = s.liked;
    expect(find.byTooltip(wasLiked ? 'Unlike (Ctrl+L)' : 'Like (Ctrl+L)'),
        findsOneWidget);
    await tester.tap(
        find.byTooltip(wasLiked ? 'Unlike (Ctrl+L)' : 'Like (Ctrl+L)'));
    await tester.pump();
    expect(s.liked, !wasLiked);
    expect(find.byTooltip(wasLiked ? 'Like (Ctrl+L)' : 'Unlike (Ctrl+L)'),
        findsOneWidget);
    await _finish(tester, s);
  });

  testWidgets('the backdrop cover runs the full height on desktop only',
      (tester) async {
    Future<double> coverHeight(Set<Feature> features) async {
      final s = await _pump(
          tester,
          const Size(1200, 800),
          (s) => SizedBox(
              width: 1200,
              height: 800,
              child: TrackBackdrop(song: s.current)),
          features: features);
      final cover = tester.widget<Positioned>(find
          .descendant(
              of: find.byType(TrackBackdrop), matching: find.byType(Positioned))
          .first);
      await _finish(tester, s);
      return cover.height!;
    }

    expect(await coverHeight({Feature.desktopLayouts}), 800);
    expect(await coverHeight({}), closeTo(800 * .58, .01));
  });

  group('shelves on desktop', () {
    Widget shelf() => Scaffold(
        body: SingleChildScrollView(
            child: AdaptiveShelf(
                shelfHeight: 100,
                itemCount: 30,
                itemWidth: 120,
                heightFor: (w) => 60,
                rows: 2,
                itemBuilder: (_, i) => Text('cell $i'))));

    testWidgets('a wide window wraps the items into rows with Show more',
        (tester) async {
      final s = await _pump(tester, const Size(1000, 900), (_) => shelf());
      expect(find.text('cell 0'), findsOneWidget);
      // 1000 px fits 7 columns of 120 px with 12 px gaps: two rows are 14.
      expect(find.text('cell 13'), findsOneWidget);
      expect(find.text('cell 14'), findsNothing);
      expect(find.byType(ListView), findsNothing);
      await tester.tap(find.byKey(const ValueKey('shelf-more')));
      await tester.pump();
      expect(find.text('cell 29'), findsOneWidget);
      expect(find.text('Show less'), findsOneWidget);
      await _finish(tester, s);
    });

    testWidgets('a short tail never leaves a lone item on the last row',
        (tester) async {
      Widget of(int count) => Scaffold(
          body: SingleChildScrollView(
              child: AdaptiveShelf(
                  shelfHeight: 100,
                  itemCount: count,
                  itemWidth: 120,
                  heightFor: (w) => 60,
                  itemBuilder: (_, i) => Text('cell $i'))));
      // 7 columns: 8 items would put one on a second row. Show the full row.
      var s = await _pump(tester, const Size(1000, 900), (_) => of(8));
      expect(find.text('cell 6'), findsOneWidget);
      expect(find.text('cell 7'), findsNothing);
      expect(find.byKey(const ValueKey('shelf-more')), findsNothing);
      await _finish(tester, s);
      // 11 items: one full row, and four more behind the button.
      s = await _pump(tester, const Size(1000, 900), (_) => of(11));
      expect(find.text('cell 6'), findsOneWidget);
      expect(find.text('cell 7'), findsNothing);
      expect(find.text('Show 4 more'), findsOneWidget);
      await _finish(tester, s);
    });

    testWidgets('phones keep the sideways shelf', (tester) async {
      final s = await _pump(tester, const Size(1000, 900), (_) => shelf(),
          features: const {});
      expect(find.byType(ListView), findsOneWidget);
      expect(find.byKey(const ValueKey('shelf-more')), findsNothing);
      await _finish(tester, s);
    });

    testWidgets('chips wrap on desktop and scroll sideways on phones',
        (tester) async {
      Widget chips() => Scaffold(
          body: ChipWrap(children: [
            for (var i = 0; i < 40; i++) Chip(label: Text('chip $i'))
          ]));
      var s = await _pump(tester, const Size(700, 900), (_) => chips());
      expect(find.byType(Wrap), findsOneWidget);
      await _finish(tester, s);
      s = await _pump(tester, const Size(700, 900), (_) => chips(),
          features: const {});
      expect(find.byType(Wrap), findsNothing);
      expect(find.byType(SingleChildScrollView), findsOneWidget);
      await _finish(tester, s);
    });
  });
}
