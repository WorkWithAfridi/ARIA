import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

Song _t(String id, String title, String artist, {String? album}) => Song(
    'yt:$id',
    title,
    artist,
    album ?? '$id album',
    Colors.black,
    Icons.music_note,
    180,
    videoId: id);
SearchHit _songHit(Song song, {String section = 'Songs'}) => SearchHit(
    kind: 'song',
    id: song.id,
    title: song.title,
    subtitle: song.artist,
    sectionTitle: section,
    song: song);

class _Repo implements MusicRepository {
  @override
  bool get isOnline => true;
  @override
  List<Song> get tracks => [];
  @override
  Future<List<Song>> search(String query) async => [];
  @override
  void close() {}
}

Future<MusicSession> _session(
    {List<Song> catalog = const [],
    Set<String> likes = const {},
    Map<String, int> playCounts = const {},
    Map<String, Object?> extra = const {}}) async {
  SharedPreferences.setMockInitialValues({
    'stillwave': jsonEncode({
      'catalog': [for (final song in catalog) song.toJson()],
      'likes': likes.toList(),
      'playCounts': playCounts,
      'recentlyPlayed': playCounts.keys.toList(),
      'playlists': <String>[],
      'tracks': <String, Object?>{},
      ...extra,
    })
  });
  final s = MusicSession(
      persist: false,
      repository: _Repo(),
      clock: () => DateTime(2026, 12, 19, 9));
  await s.ready;
  await s.restore();
  return s;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('search matches your library', () {
    final liked = _t('liked', 'Midnight Rain', 'Loved Artist');
    final played = _t('played', 'Midnight Sun', 'Other Artist');
    final stranger = _t('stranger', 'Midnight City', 'Stranger');

    test('finds liked and played songs, liked first, never strangers',
        () async {
      final s = await _session(
          catalog: [liked, played, stranger],
          likes: {liked.id},
          playCounts: {played.id: 3});
      final matches = s.libraryMatches('midnight');
      expect(matches.songs.map((song) => song.id), [liked.id, played.id]);
      expect(s.libraryMatches('m').isEmpty, true, reason: 'needs 2 letters');
      expect(s.libraryMatches('zzz').isEmpty, true);
      await s.close();
    });

    test('hidden songs and artists are left out', () async {
      final s = await _session(catalog: [
        liked,
        played
      ], likes: {
        liked.id,
        played.id
      }, extra: {
        'hiddenTracks': {liked.id: 'x'},
        'hiddenArtists': {'other artist': 'Other Artist'},
      });
      expect(s.libraryMatches('midnight').songs, isEmpty);
      await s.close();
    });

    test('matches artist names and every word of the query', () async {
      final s = await _session(catalog: [liked], likes: {liked.id});
      expect(s.libraryMatches('loved rain').songs.length, 1);
      expect(s.libraryMatches('loved snow').songs, isEmpty);
      await s.close();
    });

    test('the artist behind a liked song appears as a collection', () async {
      final s = await _session(catalog: [liked], likes: {liked.id});
      final kinds =
          s.libraryMatches('loved artist').collections.map((c) => c.kind);
      expect(kinds, contains('Artist'));
      await s.close();
    });
  });

  group('provider results are personalised', () {
    final fave = _t('fave', 'F', 'Loved Artist');
    final songs = [
      for (var i = 0; i < 8; i++) _t('s$i', 'S$i', 'Artist $i'),
    ];

    test('hidden songs and artists are removed, other hits stay', () async {
      final s = await _session(catalog: [
        fave
      ], likes: {
        fave.id
      }, extra: {
        'hiddenTracks': {'yt:s1': 'x'},
        'hiddenArtists': {'artist 2': 'Artist 2'},
      });
      final hits = [
        for (final song in songs.take(4)) _songHit(song),
        const SearchHit(kind: 'artist', id: 'UC', title: 'Artist 2'),
        const SearchHit(kind: 'album', id: 'MPRE', title: 'Album'),
      ];
      final out = s.personalizeSearchHits(hits);
      expect(out.map((hit) => hit.id), ['yt:s0', 'yt:s3', 'MPRE'],
          reason: 'hidden song s1, hidden artist (s2 and its card) removed');
      await s.close();
    });

    test('songs by artists you play move up but the top three stay put',
        () async {
      final loved = _t('loved', 'L', 'Loved Artist');
      final s = await _session(
          catalog: [fave, loved], playCounts: {fave.id: 6}, likes: {fave.id});
      final hits = [for (final song in songs) _songHit(song), _songHit(loved)];
      final out = s.personalizeSearchHits(hits).map((hit) => hit.id).toList();
      expect(out.take(3), ['yt:s0', 'yt:s1', 'yt:s2']);
      expect(out.indexOf('yt:loved'), lessThan(hits.length - 1));
      expect(out.length, hits.length);
      await s.close();
    });

    test('listeners without taste get the provider order', () async {
      final s = await _session();
      final hits = [for (final song in songs) _songHit(song)];
      expect(s.personalizeSearchHits(hits).map((h) => h.id),
          hits.map((h) => h.id));
      await s.close();
    });

    test('other sections are never mixed into the songs run', () async {
      final s = await _session(
          catalog: [fave], playCounts: {fave.id: 6}, likes: {fave.id});
      final loved = _t('loved', 'L', 'Loved Artist');
      final hits = [
        for (final song in songs.take(5)) _songHit(song, section: 'Songs'),
        for (final song in songs.skip(5)) _songHit(song, section: 'Videos'),
        _songHit(loved, section: 'Videos'),
      ];
      final out = s.personalizeSearchHits(hits);
      expect(out.take(5).every((hit) => hit.sectionTitle == 'Songs'), true);
      await s.close();
    });
  });

  group('recently opened and recent searches', () {
    final song = _t('a', 'Song A', 'Artist A');

    test('items are newest first, deduplicated and capped', () async {
      final s = await _session(catalog: [song]);
      for (var i = 0; i < 15; i++) {
        s.rememberSearchHit(SearchHit(kind: 'album', id: 'MP$i', title: 'A$i'));
      }
      s.rememberSearchHit(
          const SearchHit(kind: 'album', id: 'MP3', title: 'A3'));
      final ids = s.search.state.recentItems.map((hit) => hit.id).toList();
      expect(ids.length, 12);
      expect(ids.first, 'MP3');
      expect(ids.where((id) => id == 'MP3').length, 1);
      s.search.rememberItem(const SearchHit(kind: 'album', id: '', title: 'x'));
      expect(s.search.state.recentItems.length, 12, reason: 'no id is ignored');
      await s.close();
    });

    test('items survive a restart; songs the catalog lost are dropped',
        () async {
      final s = await _session(catalog: [song]);
      s.rememberSearchSong(song);
      s.rememberSearchHit(const SearchHit(
          kind: 'artist', id: 'UC1', title: 'Band', artworkUrl: 'http://a/b'));
      final payload = jsonDecode(jsonEncode({
        'recentItems': [
          for (final hit in s.search.state.recentItems)
            SearchViewModel.hitToJson(hit),
          {'kind': 'song', 'id': 'yt:gone', 'title': 'Gone'},
        ]
      })) as Map<String, dynamic>;
      final fresh = SearchViewModel();
      fresh.restore(payload, lookup: (id) => id == song.id ? song : null);
      expect(
          fresh.state.recentItems.map((hit) => hit.title), ['Band', 'Song A']);
      expect(fresh.state.recentItems.last.song, song);
      fresh.clearHistory();
      expect(fresh.state.recentItems, isEmpty);
      await fresh.close();
      await s.close();
    });

    test('typing shows matching recent searches, not the identical one',
        () async {
      final s = await _session();
      s.rememberSearch('travis scott');
      s.rememberSearch('travis');
      s.rememberSearch('jazz');
      expect(s.matchingRecentSearches('trav'), ['travis', 'travis scott']);
      expect(s.matchingRecentSearches('travis'), ['travis scott']);
      expect(s.matchingRecentSearches(' '), isEmpty);
      await s.close();
    });
  });

  group('your artists', () {
    test('strongest artists first, hidden skipped, empty without taste',
        () async {
      final a = _t('a', 'A', 'Artist A'), b = _t('b', 'B', 'Artist B');
      final none = await _session(catalog: [a]);
      expect(none.topArtistSongs(), isEmpty);
      await none.close();
      final s = await _session(
          catalog: [a, b],
          playCounts: {a.id: 2, b.id: 9},
          likes: {a.id},
          extra: {});
      expect(s.topArtistSongs().map((song) => song.artist),
          ['Artist B', 'Artist A']);
      s.library.hideArtist(b);
      expect(s.topArtistSongs().map((song) => song.artist), ['Artist A']);
      await s.close();
    });
  });

  group('search screen', () {
    Future<void> pumpSearch(WidgetTester tester, MusicSession s) async {
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
          theme: stillwaveTheme(Brightness.dark),
          home: Scaffold(body: SearchPage(s: s))));
      await tester.pump();
    }

    testWidgets('shows five categories and a More chip that reveals the rest',
        (tester) async {
      final s = MusicSession(persist: false);
      await tester.runAsync(() => s.ready);
      await pumpSearch(tester, s);
      expect(find.text('Songs'), findsOneWidget);
      expect(find.text('Playlists'), findsOneWidget);
      expect(find.text('Videos'), findsNothing);
      await tester.tap(find.text('More'));
      await tester.pump();
      expect(find.text('Videos'), findsOneWidget);
      expect(find.text('Podcasts'), findsOneWidget);
      expect(find.text('More'), findsNothing);
      s.dispose();
    });

    testWidgets('typing offers a Search for row and matching library songs',
        (tester) async {
      final s = MusicSession(persist: false);
      await tester.runAsync(() => s.ready);
      await pumpSearch(tester, s);
      await tester.enterText(find.byType(TextField), 'glass');
      await tester.pump();
      expect(find.text('Search for "glass"'), findsOneWidget);
      expect(find.text('In your library'), findsOneWidget);
      expect(find.text('Glass Tides'), findsWidgets);
      s.dispose();
    });
  });
}
