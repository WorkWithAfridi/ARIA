import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aria/main.dart';

const _heard = Song('heard', 'Favorite Song', 'Favorite Artist',
    'Favorite Album', Colors.black, Icons.music_note, 180,
    videoId: 'heard',
    providerAlbumId: 'album-known',
    providerArtistId: 'artist-known');
const _unheard = Song('unheard', 'Another Song', 'Other Artist',
    'Unheard Album', Colors.black, Icons.music_note, 180,
    videoId: 'unheard', providerAlbumId: 'album-other');
const _bare = Song('heard', 'Favorite Song', 'Favorite Artist', 'Favorite Song',
    Colors.black, Icons.music_note, 180,
    videoId: 'heard');

class _LibraryRepository
    implements MusicRepository, ProviderCollectionRepository {
  final opened = <(String, String)>[];
  @override
  List<Song> get tracks => [_heard, _unheard];
  @override
  bool get isOnline => true;
  @override
  Future<List<Song>> search(String query) async => tracks;
  @override
  Future<ProviderCollectionPage?> loadProviderCollection(String kind, String id,
      {String? pageToken}) async {
    opened.add((kind, id));
    return ProviderCollectionPage(title: 'Favorite Album', tracks: [_heard]);
  }

  @override
  void close() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'library projects listened and saved collections, excluding anonymous catalog albums',
      () async {
    final s = MusicSession(persist: false, repository: _LibraryRepository());
    await s.ready;
    s.like(_heard);
    s.createPlaylist('Night drive');
    s.addPlaylistTrack('Night drive', _heard);
    final feed = s.libraryFeed;
    expect(feed.shortcuts.first.tracks, [_heard]);
    expect(feed.collections.map((item) => item.title),
        containsAll(['Night drive', 'Favorite Album', 'Favorite Artist']));
    expect(feed.collections.map((item) => item.title),
        isNot(contains('Unheard Album')));
    expect(
        feed.collections.singleWhere((item) => item.kind == 'Album').providerId,
        'album-known');
    s.catalog.register([_bare]);
    expect(s.libraryFeed.collections.map((item) => item.title),
        contains('Favorite Album'));
    await s.close();
  });

  test(
      'browse filters, query and sorting are independent from application search',
      () async {
    final s = MusicSession(persist: false);
    final vm = LibraryBrowseViewModel();
    final feed = s.libraryFeed;
    vm.filter(LibraryFilter.albums);
    vm.query('glass');
    expect(vm.visible(feed.collections).map((item) => item.title),
        ['Glass Tides']);
    vm.query('');
    vm.toggleSort();
    final names = vm
        .visible(feed.collections)
        .map((item) => item.title.toLowerCase())
        .toList();
    expect(names, [...names]..sort());
    expect(s.search.state.query, isEmpty);
    await vm.close();
    await s.close();
  });

  test('offline previews use only playable downloaded tracks', () async {
    final s = MusicSession(persist: false);
    s.downloads.restore({
      'downloads': [songs.first.id]
    });
    s.setOffline(true);
    final feed = s.libraryFeed;
    expect(
        [...feed.shortcuts, ...feed.collections]
            .expand((item) => item.tracks)
            .every((song) => song.id == songs.first.id),
        true);
    expect(feed.collections.every((item) => item.providerId == null), true);
    await s.close();
  });

  testWidgets(
      'album filtering and cover tap open the existing collection without playback',
      (tester) async {
    final repository = _LibraryRepository();
    final s = MusicSession(persist: false, repository: repository);
    s.like(_heard);
    await tester
        .pumpWidget(MaterialApp(home: Scaffold(body: LibraryPage(s: s))));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Albums'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Favorite');
    await tester.pumpAndSettle();
    expect(find.byType(Art), findsWidgets);
    await tester.ensureVisible(find.text('Favorite Album'));
    await tester.tap(find.text('Favorite Album'));
    await tester.pumpAndSettle();
    expect(repository.opened, [('album', 'album-known')]);
    expect(s.playing, false);
    expect(find.byType(CollectionPage), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets(
      'creating a playlist shows an editable cover collection immediately',
      (tester) async {
    final s = MusicSession(persist: false, repository: _LibraryRepository());
    await tester
        .pumpWidget(MaterialApp(home: Scaffold(body: LibraryPage(s: s))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create playlist'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Night drive');
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    expect(s.playlists, contains('Night drive'));
    await tester.ensureVisible(find.text('Night drive'));
    await tester.tap(find.text('Night drive'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Edit playlist'), findsOneWidget);
    await tester.ensureVisible(find.text('Add tracks'));
    await tester.tap(find.text('Add tracks'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Favorite Song'));
    await tester.pumpAndSettle();
    expect(s.playlistTracks['Night drive'], [_heard.id]);
    expect(s.playing, false);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets('flat settings retain toggles and appearance navigation',
      (tester) async {
    final s = MusicSession(persist: false);
    await tester
        .pumpWidget(MaterialApp(home: Scaffold(body: SettingsPage(s: s))));
    await tester.pumpAndSettle();
    expect(find.byType(Surface), findsNothing);
    expect(find.byType(Card), findsNothing);
    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();
    final previous = s.dynamicTheme;
    await tester
        .tap(find.widgetWithText(SwitchListTile, 'Artwork ambience'));
    await tester.pumpAndSettle();
    expect(s.dynamicTheme, !previous);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Offline mode'), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.widgetWithText(SwitchListTile, 'Offline mode'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SwitchListTile, 'Offline mode'));
    await tester.pumpAndSettle();
    expect(s.offline, true);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets('settings subpages retain flat controls without card surfaces',
      (tester) async {
    final s = MusicSession(persist: false);
    for (final page in [
      AppearancePage(s: s),
      PlaybackPreferences(s: s),
      EqualizerPage(s: s),
      PresetsPage(s: s),
      DevicesPage(s: s),
      StatusPage(s: s),
      SystemStatePage(s: s, type: 'No internet')
    ]) {
      await tester.pumpWidget(MaterialApp(home: page));
      await tester.pumpAndSettle();
      expect(find.byType(Surface), findsNothing);
      expect(find.byType(Card), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
    s.dispose();
  });

  for (final kind in ['album', 'playlist']) {
    test(
        '$kind context survives track rows and collection continuation with missing metadata',
        () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      const channel = MethodChannel('aria/catalog');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
              channel,
              (call) async => {
                    'title': (call.arguments as Map)['pageToken'] == null
                        ? 'Real collection'
                        : '',
                    'artworkUrl': 'https://example.com/collection.png',
                    'tracks': [
                      {
                        'videoId': (call.arguments as Map)['pageToken'] == null
                            ? 'first'
                            : 'second',
                        'title': 'Track title',
                        'artist': 'Artist'
                      }
                    ],
                  });
      addTearDown(() => TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null));
      final repository = YoutubeMusicRepository();
      final page = (await repository.loadProviderCollection(kind, 'real-id'))!;
      final next = (await repository.loadProviderCollection(kind, 'real-id',
          pageToken: 'next'))!;
      for (final song in [page.tracks.single, next.tracks.single]) {
        if (kind == 'album') {
          expect(song.providerAlbumId, 'real-id');
          expect(song.album, 'Real collection');
          expect(song.artworkUrl, contains('collection.png'));
        } else {
          expect(song.providerPlaylistId, 'real-id');
          expect(song.providerPlaylistName, 'Real collection');
        }
      }
      repository.close();
    });
  }
}
