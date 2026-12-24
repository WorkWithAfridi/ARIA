import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

Song _song(String id, {String title = 'Song', String artist = 'Artist'}) =>
    Song('yt:$id', '$title $id', artist, 'Album', Colors.black,
        Icons.music_note, 180,
        videoId: id);

class _Repository implements MusicRepository, ProviderCollectionRepository {
  _Repository(this.pages);

  /// Pages by token; the first page has the key ''.
  final Map<String, ProviderCollectionPage?> pages;
  final calls = <(String, String, String?)>[];
  Object? failOn;

  @override
  Future<ProviderCollectionPage?> loadProviderCollection(String kind, String id,
      {String? pageToken}) async {
    calls.add((kind, id, pageToken));
    if (failOn == (pageToken ?? '')) throw StateError('network');
    return pages[pageToken ?? ''];
  }

  @override
  List<Song> get tracks => const [];
  @override
  bool get isOnline => false;
  @override
  Future<List<Song>> search(String query) async => [
        for (final song in searchable)
          if (query.toLowerCase().contains(song.title.toLowerCase())) song
      ];

  /// Songs [search] can find, by title.
  List<Song> searchable = const [];
  @override
  void close() {}
}

/// Pumps through dialog transitions without waiting for repeating timers
/// or indeterminate progress animations to stop.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

PlaylistImportViewModel _model(
        {Future<SourceTrackList> Function(PlaylistImportLink)? fetchSpotify,
        Future<List<Song>> Function(String)? search,
        List<(String, List<Song>)>? created}) =>
    PlaylistImportViewModel(
        load: (kind, id, {pageToken}) async => null,
        search: search ?? (_) async => const [],
        fetchSpotify: fetchSpotify,
        create: (title, songs, source) {
          created?.add((title, songs));
          return title.isEmpty ? 'Imported playlist' : title;
        });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('links', () {
    PlaylistImportLink? parse(String text) => PlaylistImportLink.parse(text);

    test('YouTube and YouTube Music playlist links', () {
      for (final text in [
        'https://music.youtube.com/playlist?list=PLabcdefghijk123',
        'https://www.youtube.com/playlist?list=PLabcdefghijk123&si=xyz',
        'youtube.com/watch?v=abc123&list=PLabcdefghijk123&index=3',
        'https://m.youtube.com/playlist?list=VLPLabcdefghijk123',
        'https://music.youtube.com/browse/VLPLabcdefghijk123',
        'PLabcdefghijk123',
        'Check this out https://music.youtube.com/playlist?list=PLabcdefghijk123',
      ]) {
        final link = parse(text);
        expect(link?.kind, PlaylistImportKind.youtubePlaylist, reason: text);
        expect(link?.id, 'PLabcdefghijk123', reason: text);
      }
    });

    test('album playlists, album pages and short links', () {
      expect(
          parse('https://music.youtube.com/playlist?list=OLAK5uy_abcdefghijk')
              ?.kind,
          PlaylistImportKind.youtubePlaylist);
      final album = parse('https://music.youtube.com/browse/MPREb_abcdef123');
      expect(album?.kind, PlaylistImportKind.youtubeAlbum);
      expect(album?.id, 'MPREb_abcdef123');
      expect(parse('https://youtu.be/abc123?list=PLabcdefghijk123')?.id,
          'PLabcdefghijk123');
    });

    test('mixes are refused and Spotify links are recognised', () {
      final mix = parse('https://www.youtube.com/watch?v=abc&list=RDabc123');
      expect(mix?.kind, PlaylistImportKind.youtubeMix);
      final withSpotify =
          _model(fetchSpotify: (_) async => const SourceTrackList('', []));
      final withoutSpotify = _model();
      expect(withSpotify.unsupportedReason(mix!), isNotNull);
      final spotify = parse(
          'https://open.spotify.com/intl-de/playlist/37i9dQZF1DXcBWIGoYBM5M?si=1');
      expect(spotify?.kind, PlaylistImportKind.spotifyPlaylist);
      expect(spotify?.id, '37i9dQZF1DXcBWIGoYBM5M');
      expect(parse('spotify:album:4aawyAB9vmqN3uQ7FjRGTy')?.kind,
          PlaylistImportKind.spotifyAlbum);
      expect(withSpotify.unsupportedReason(spotify!), isNull);
      expect(withoutSpotify.unsupportedReason(spotify), contains('list'));
    });

    test('anything else is not a link', () {
      for (final text in [
        '',
        'lofi beats',
        'https://www.youtube.com/watch?v=abc123',
        'https://example.com/playlist?list=PLabcdefghijk123',
        'https://open.spotify.com/track/4aawyAB9vmqN3uQ7FjRGTy',
      ]) {
        expect(parse(text), isNull, reason: text);
      }
    });
  });

  group('session import', () {
    test('pages through a playlist into a new local playlist', () async {
      final first = [for (var i = 0; i < 3; i++) _song('a$i')];
      final second = [_song('a2'), _song('b0'), _song('b1')];
      final repository = _Repository({
        '': ProviderCollectionPage(
            title: 'Late night', tracks: first, nextPageToken: 'p2'),
        'p2': ProviderCollectionPage(title: '', tracks: second),
      });
      final session = MusicSession(persist: false, repository: repository);
      await session.ready;
      expect(session.canImportPlaylists, isTrue);

      await session.playlistImport
          .start('https://music.youtube.com/playlist?list=PLabcdefghijk123');

      final state = session.playlistImport.state;
      expect(state.status, PlaylistImportStatus.done);
      expect(state.playlist, 'Late night');
      expect(state.found, 5);
      expect(repository.calls.map((call) => call.$3), [null, 'p2']);
      expect(repository.calls.first.$1, 'playlist');
      expect(session.tracksForPlaylist('Late night').map((song) => song.id),
          ['yt:a0', 'yt:a1', 'yt:a2', 'yt:b0', 'yt:b1']);
      final source = session.library.metaFor('Late night').source;
      expect(source?.kind, 'youtubePlaylist');
      expect(source?.id, 'PLabcdefghijk123');
      expect(source?.total, 5);
      await session.close();
    });

    test('a second import of the same title gets a free name', () async {
      final repository = _Repository({
        '': ProviderCollectionPage(title: 'Mix', tracks: [_song('a')]),
      });
      final session = MusicSession(persist: false, repository: repository);
      await session.ready;
      session.library.createPlaylist('Mix');
      await session.playlistImport.start('PLabcdefghijk123');
      expect(session.playlistImport.state.playlist, 'Mix (2)');
      await session.close();
    });

    test('a failed later page keeps what loaded and says so', () async {
      final repository = _Repository({
        '': ProviderCollectionPage(
            title: 'Long', tracks: [_song('a')], nextPageToken: 'p2'),
      })
        ..failOn = 'p2';
      final session = MusicSession(persist: false, repository: repository);
      await session.ready;
      await session.playlistImport.start('PLabcdefghijk123');
      final state = session.playlistImport.state;
      expect(state.status, PlaylistImportStatus.done);
      expect(state.partial, isTrue);
      expect(session.tracksForPlaylist('Long'), hasLength(1));
      await session.close();
    });

    test('an unavailable playlist fails without creating anything', () async {
      final repository = _Repository({'': null});
      final session = MusicSession(persist: false, repository: repository);
      await session.ready;
      final before = [...session.playlists];
      await session.playlistImport.start('PLabcdefghijk123');
      expect(session.playlistImport.state.status, PlaylistImportStatus.failed);
      expect(session.playlists, before);
      await session.close();
    });

    test('invalid links and mixes fail before any request', () async {
      final repository = _Repository({});
      final session = MusicSession(persist: false, repository: repository);
      await session.ready;
      await session.playlistImport.start('not a link');
      expect(session.playlistImport.state.status, PlaylistImportStatus.failed);
      await session.playlistImport
          .start('https://www.youtube.com/watch?v=abc&list=RDabc123');
      expect(session.playlistImport.state.error, contains('mixes'));
      expect(repository.calls, isEmpty);
      await session.close();
    });

    test('cancel drops a running import', () async {
      final gate = Completer<void>();
      final repository = _GatedRepository(gate);
      final session = MusicSession(persist: false, repository: repository);
      await session.ready;
      final before = [...session.playlists];
      final running = session.playlistImport.start('PLabcdefghijk123');
      expect(session.playlistImport.state.loading, isTrue);
      session.playlistImport.cancel();
      gate.complete();
      await running;
      expect(session.playlistImport.state.status, PlaylistImportStatus.idle);
      expect(session.playlists, before);
      await session.close();
    });

    testWidgets('the dialog imports a link and offers to open it',
        (tester) async {
      final repository = _Repository({
        '': ProviderCollectionPage(
            title: 'Road trip', tracks: [_song('a'), _song('b')]),
      });
      final session = MusicSession(persist: false, repository: repository);
      await session.ready;
      await tester.pumpWidget(MaterialApp(
          theme: stillwaveTheme(Brightness.light),
          home: Scaffold(
              body: Builder(
                  builder: (context) => TextButton(
                      onPressed: () => importPlaylist(context, session),
                      child: const Text('Start'))))));
      await tester.tap(find.text('Start'));
      await _settle(tester);
      expect(find.text('Import playlist'), findsOneWidget);
      await tester.enterText(find.byType(TextField),
          'https://music.youtube.com/playlist?list=PLabcdefghijk123');
      await tester.pump();
      expect(find.text('YouTube playlist'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Import'));
      await _settle(tester);
      expect(find.text('Import playlist'), findsNothing);
      expect(find.text('Imported 2 songs into Road trip'), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);
      expect(session.playlists, contains('Road trip'));
      await tester.pumpWidget(const SizedBox());
      session.dispose();
      await _settle(tester);
    });

    testWidgets('a pasted list goes through review before it is created',
        (tester) async {
      final repository = _Repository({})
        ..searchable = [
          Song('yt:dl', 'Digital Love', 'Daft Punk', 'Discovery', Colors.black,
              Icons.music_note, 301,
              videoId: 'dl'),
          Song('yt:he', 'Hello', 'Lionel Richie', 'Can\'t Slow Down',
              Colors.black, Icons.music_note, 250,
              videoId: 'he'),
        ];
      final session = MusicSession(persist: false, repository: repository);
      await session.ready;
      await tester.pumpWidget(MaterialApp(
          theme: stillwaveTheme(Brightness.light),
          home: Scaffold(
              body: Builder(
                  builder: (context) => TextButton(
                      onPressed: () => importPlaylist(context, session),
                      child: const Text('Start'))))));
      await tester.tap(find.text('Start'));
      await _settle(tester);
      await tester.tap(find.text('Paste a list of songs instead'));
      await _settle(tester);
      await tester.enterText(find.byType(TextField),
          'Daft Punk – Digital Love\nAdele – Hello\nNobody – Nowhere');
      await tester.tap(find.widgetWithText(FilledButton, 'Import'));
      await _settle(tester);
      expect(find.text('Check the matches'), findsOneWidget);
      expect(find.text('Nobody – Nowhere'), findsNothing);
      expect(find.text('Nowhere · Nobody'), findsOneWidget);
      final uncertain = find.byType(CheckboxListTile);
      if (uncertain.evaluate().isNotEmpty) {
        await tester.tap(uncertain.first);
        await tester.pump();
      }
      await tester
          .tap(find.widgetWithText(FilledButton, 'Create playlist (1)'));
      await _settle(tester);
      expect(find.text('Check the matches'), findsNothing);
      expect(find.textContaining('Imported 1 song into Imported playlist'),
          findsOneWidget);
      expect(
          session.tracksForPlaylist('Imported playlist').single.videoId, 'dl');
      await tester.pumpWidget(const SizedBox());
      session.dispose();
      await _settle(tester);
    });

    testWidgets('the dialog shows why a link cannot be imported',
        (tester) async {
      final session = MusicSession(persist: false, repository: _Repository({}));
      await session.ready;
      await tester.pumpWidget(MaterialApp(
          theme: stillwaveTheme(Brightness.light),
          home: Scaffold(
              body: Builder(
                  builder: (context) => TextButton(
                      onPressed: () => importPlaylist(context, session),
                      child: const Text('Start'))))));
      await tester.tap(find.text('Start'));
      await _settle(tester);
      await tester.enterText(find.byType(TextField),
          'https://www.youtube.com/watch?v=abc&list=RDabc123');
      await tester.tap(find.widgetWithText(FilledButton, 'Import'));
      await _settle(tester);
      expect(find.textContaining('mixes are made for each listener'),
          findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await _settle(tester);
      expect(find.text('Import playlist'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      session.dispose();
      await _settle(tester);
    });

    test('imported source survives a snapshot round trip', () {
      const meta = PlaylistMeta(
          source: PlaylistSource(
              kind: 'youtubePlaylist',
              id: 'PLx',
              url: 'https://music.youtube.com/playlist?list=PLx',
              importedAt: 5,
              total: 9));
      final back = PlaylistMeta.tryParse(meta.toJson())!;
      expect(back.source?.id, 'PLx');
      expect(back.source?.total, 9);
      expect(PlaylistMeta.tryParse({'description': 'old'})?.source, isNull);
    });
  });
}

class _GatedRepository extends _Repository {
  _GatedRepository(this.gate)
      : super({
          '': ProviderCollectionPage(title: 'Slow', tracks: [_song('a')])
        });
  final Completer<void> gate;
  @override
  Future<ProviderCollectionPage?> loadProviderCollection(String kind, String id,
      {String? pageToken}) async {
    await gate.future;
    return super.loadProviderCollection(kind, id, pageToken: pageToken);
  }
}
