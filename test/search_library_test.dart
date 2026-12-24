import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aria/main.dart';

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

class _TypedRepo extends _Repo implements TypedMusicSearchRepository {
  _TypedRepo(this.hits);
  final List<SearchHit> hits;
  @override
  Future<SearchItemsPage> searchItems(String query, String category) async =>
      SearchItemsPage(items: hits);
  @override
  Future<SearchItemsPage> searchMore(String pageToken) async =>
      const SearchItemsPage();
  @override
  Future<SearchSuggestionData> searchSuggestions(String query) async =>
      const SearchSuggestionData();
}

class _MoodRepo extends _Repo implements MoodsRepository {
  _MoodRepo({this.fail = false});
  final bool fail;
  final searches = <String>[];
  final searchResults = <String, List<Song>>{};
  List<MoodGroup> groups = const [
    MoodGroup('Moods',
        [MoodTile('Chill', 'FEmood', params: 'p1', color: 0xff3366aa)]),
    MoodGroup('Genres', [MoodTile('Jazz', 'FEgenre', params: 'p2')]),
  ];
  List<DiscoverySection> sections = const [];
  @override
  Future<List<Song>> search(String query) async {
    searches.add(query);
    return searchResults[query] ?? [];
  }

  @override
  Future<List<MoodGroup>> moodGroups() async {
    if (fail) throw StateError('x');
    return groups;
  }

  @override
  Future<List<DiscoverySection>> moodSections(MoodTile tile) async {
    if (fail) throw StateError('x');
    return sections;
  }
}

Future<MusicSession> _session(
    {List<Song> catalog = const [],
    Set<String> likes = const {},
    Map<String, int> playCounts = const {},
    Map<String, Object?> extra = const {},
    MusicRepository? repository}) async {
  SharedPreferences.setMockInitialValues({
    'aria': jsonEncode({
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
      repository: repository ?? _Repo(),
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
          theme: ariaTheme(Brightness.dark),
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

  group('library state', () {
    final a = _t('a', 'Alpha', 'Artist A'), b = _t('b', 'Beta', 'Artist B');
    final c = _t('c', 'Gamma', 'Artist C');

    LibraryViewModel vm(DateTime Function() clock) =>
        LibraryViewModel(seed: false, clock: clock);

    test('likes and saved items record when they were added', () {
      var now = DateTime(2026, 1, 1);
      final library = vm(() => now);
      library.like(a);
      now = DateTime(2026, 1, 2);
      library.like(b);
      library.saveCollection(const SavedCollection(
          kind: 'Album', providerId: 'MP1', title: 'Album'));
      expect(library.state.addedAt['like:yt:a'],
          DateTime(2026, 1, 1).millisecondsSinceEpoch);
      expect(library.state.addedAt['like:yt:b'],
          DateTime(2026, 1, 2).millisecondsSinceEpoch);
      expect(library.state.addedAt.containsKey('saved:Album:MP1'), true);
      library.like(a);
      expect(library.state.addedAt.containsKey('like:yt:a'), false);
      library.unlikeMany([b.id]);
      expect(library.state.likes, isEmpty);
      library.removeSavedCollection('Album', 'MP1');
      expect(library.state.addedAt, isEmpty);
    });

    test('playlist edits: add many, reorder, undo, description, cover', () {
      var now = DateTime(2026, 1, 1);
      final library = vm(() => now);
      expect(library.createPlaylist('Drive'), isNull);
      final id = library.state.playlistIds['Drive']!;
      expect(library.state.playlistMeta[id]!.createdAt,
          DateTime(2026, 1, 1).millisecondsSinceEpoch);
      expect(library.addPlaylistTracks('Drive', [a, b, c, a]), 3);
      expect(library.addPlaylistTracks('Drive', [a]), 0);
      expect(library.state.playlistTracks['Drive'], [a.id, b.id, c.id]);
      library.reorderPlaylistTrack('Drive', 0, 3);
      expect(library.state.playlistTracks['Drive'], [b.id, c.id, a.id]);
      library.reorderPlaylistTrack('Drive', 2, 0);
      expect(library.state.playlistTracks['Drive'], [a.id, b.id, c.id]);
      library.reorderPlaylistTrack('Drive', 1, 2);
      expect(library.state.playlistTracks['Drive'], [a.id, b.id, c.id],
          reason: 'dropping on the next slot is a no-op');
      library.removePlaylistTrack('Drive', b);
      library.insertPlaylistTrack('Drive', b, 1);
      expect(library.state.playlistTracks['Drive'], [a.id, b.id, c.id]);
      library.removePlaylistTracks('Drive', [a.id, c.id]);
      expect(library.state.playlistTracks['Drive'], [b.id]);
      now = DateTime(2026, 1, 5);
      library.setPlaylistDescription('Drive', '  night roads  ');
      library.setPlaylistCover('Drive', b.id);
      final meta = library.metaFor('Drive');
      expect(meta.description, 'night roads');
      expect(meta.coverSongId, b.id);
      expect(meta.createdAt, DateTime(2026, 1, 1).millisecondsSinceEpoch);
      expect(meta.updatedAt, DateTime(2026, 1, 5).millisecondsSinceEpoch);
      library.setPlaylistCover('Drive', null);
      expect(library.metaFor('Drive').coverSongId, isNull);
      expect(library.renamePlaylist('Drive', 'Night'), isNull);
      expect(library.metaFor('Night').description, 'night roads',
          reason: 'details follow the stable id through a rename');
      library.deletePlaylist('Night');
      expect(library.state.playlistMeta, isEmpty);
    });

    test('dates, details and browse settings survive a restart', () async {
      final s = await _session(catalog: [a, b]);
      s.library.createPlaylist('Keep');
      s.library.addPlaylistTracks('Keep', [a]);
      s.library.setPlaylistDescription('Keep', 'hello');
      s.like(b);
      s.libraryBrowse
        ..filter(LibraryFilter.albums)
        ..sort(LibrarySort.mostPlayed)
        ..setListLayout(true)
        ..query('typed text');
      final payload = jsonDecode(jsonEncode({
        'playlists': s.playlists,
        'playlistIds': s.playlistIds,
        'tracks': s.playlistTracks,
        'likes': s.likes.toList(),
        ...s.library.persistedExtras,
        'libraryView': s.libraryBrowse.toJson(),
      })) as Map<String, dynamic>;
      final library = LibraryViewModel(seed: false)..restore(payload);
      expect(library.metaFor('Keep').description, 'hello');
      expect(library.state.addedAt.keys, contains('like:yt:b'));
      final browse = LibraryBrowseViewModel()..restore(payload);
      expect(browse.state.filter, LibraryFilter.albums);
      expect(browse.state.sort, LibrarySort.mostPlayed);
      expect(browse.state.listLayout, true);
      expect(browse.state.query, isEmpty, reason: 'search text is not saved');
      browse.restore({
        'libraryView': {'filter': 99, 'sort': -1}
      });
      expect(browse.state.filter, LibraryFilter.all);
      await browse.close();
      await library.close();
      await s.close();
    });
  });

  group('library sorting', () {
    final a = _t('a', 'Alpha', 'Artist A'), b = _t('b', 'Beta', 'Artist B');
    final c = _t('c', 'Gamma', 'Artist C');
    CollectionPreview preview(String id, String title, Song song) =>
        CollectionPreview(
            id: id,
            kind: 'Album',
            title: title,
            hint: song.artist,
            familiar: true,
            tracks: [song]);
    final items = () => [
          preview('1', 'Gamma', c),
          preview('2', 'Alpha', a),
          preview('3', 'Beta', b),
        ];
    final signals = const LibrarySignals(
        playCounts: {'yt:a': 2, 'yt:b': 9},
        recentlyPlayed: ['yt:c', 'yt:b'],
        addedAt: {'2': 50, '3': 90});

    test('every order is stable and uses the right signal', () {
      List<String> order(LibrarySort sort) =>
          LibraryBrowseViewModel.sortCollections(items(), sort, signals)
              .map((item) => item.title)
              .toList();
      expect(order(LibrarySort.libraryOrder), ['Gamma', 'Alpha', 'Beta']);
      expect(order(LibrarySort.title), ['Alpha', 'Beta', 'Gamma']);
      expect(order(LibrarySort.mostPlayed), ['Beta', 'Alpha', 'Gamma']);
      expect(order(LibrarySort.recentlyPlayed), ['Gamma', 'Beta', 'Alpha']);
      expect(order(LibrarySort.recentlyAdded), ['Beta', 'Alpha', 'Gamma'],
          reason: 'undated items keep their order after dated ones');
    });

    test('toggleSort still flips between library order and A-Z', () async {
      final browse = LibraryBrowseViewModel();
      browse.toggleSort();
      expect(browse.state.sortByTitle, true);
      browse.toggleSort();
      expect(browse.state.sort, LibrarySort.libraryOrder);
      await browse.close();
    });

    test('session signals date saved items and playlists', () async {
      final s = await _session(catalog: [a]);
      s.library.createPlaylist('Mine');
      s.library.saveCollection(const SavedCollection(
          kind: 'Album', providerId: 'MP', title: 'Saved'));
      final signals = s.librarySignals;
      expect(signals.addedAt['Album:MP'], greaterThan(0));
      expect(signals.addedAt['local-playlist:${s.playlistIds['Mine']}'],
          greaterThan(0));
      await s.close();
    });
  });

  group('smart collections', () {
    test('built from likes and plays, hidden until they have enough songs',
        () async {
      final songs = [for (var i = 0; i < 4; i++) _t('s$i', 'S$i', 'A$i')];
      final s = await _session(
          catalog: songs,
          likes: {for (final song in songs) song.id},
          playCounts: {for (final song in songs) song.id: 3});
      final smart = {for (final item in s.libraryFeed.smart) item.id: item};
      expect(smart['smart:recently-added']!.tracks.first.id, 'yt:s3',
          reason: 'newest like first');
      expect(smart.keys, containsAll(['smart:most-played']));
      expect(smart['smart:most-played']!.tracks.length, 4);
      expect(smart.containsKey('smart:on-repeat'), false,
          reason: 'no listening events in the last month');
      await s.close();
      final tiny = await _session(catalog: [songs[0]], likes: {songs[0].id});
      expect(tiny.libraryFeed.smart.map((item) => item.id),
          ['smart:recently-added']);
      await tiny.close();
      final none = await _session();
      expect(none.libraryFeed.smart, isEmpty);
      await none.close();
    });

    test('hidden songs never appear in smart collections', () async {
      final songs = [for (var i = 0; i < 4; i++) _t('s$i', 'S$i', 'A$i')];
      final s = await _session(catalog: songs, playCounts: {
        for (final song in songs) song.id: 3
      }, extra: {
        'hiddenTracks': {'yt:s0': 'x'}
      });
      expect(
          s.libraryFeed.smart
              .firstWhere((item) => item.id == 'smart:most-played')
              .tracks
              .map((song) => song.id),
          isNot(contains('yt:s0')));
      await s.close();
    });
  });

  group('following and backup', () {
    final a = _t('a', 'Alpha', 'Artist A'), b = _t('b', 'Beta', 'Artist B');

    test('a followed artist counts as taste and as a listener signal',
        () async {
      final s = await _session(catalog: [a]);
      expect(s.hasListeningTaste, false);
      s.library.saveCollection(const SavedCollection(
          kind: 'Artist', providerId: 'UC1', title: 'Artist A'));
      expect(s.hasListeningTaste, true);
      expect(s.topArtistSongs().map((song) => song.artist), ['Artist A'],
          reason: 'the session feeds followed artists into the taste profile');
      final profile = ListeningProfile(
          events: const [],
          playCounts: const {},
          recentlyPlayed: const [],
          likes: const {},
          artistOf: (_) => null,
          followedArtists: const ['artist a'],
          now: DateTime(2026, 12, 19));
      expect(profile.artistAffinity('artist a'), ListeningProfile.followBonus);
      await s.close();
    });

    test('export then import merges into a fresh library', () async {
      final s = await _session(catalog: [a, b], likes: {a.id});
      s.library.createPlaylist('Road');
      s.addPlaylistTracks('Road', [a, b]);
      s.setPlaylistDescription('Road', 'long drives');
      s.library.saveCollection(const SavedCollection(
          kind: 'Artist', providerId: 'UC1', title: 'Artist A'));
      s.library.hideTrack(b);
      final backup = s.exportLibrary();
      expect(jsonDecode(backup)['format'], 'aria-library');

      final fresh = await _session();
      final result = fresh.importLibrary(backup)!;
      expect(result.likes, 1);
      expect(result.playlists, 1);
      expect(result.tracks, 2);
      expect(result.saved, 1);
      expect(fresh.likes, {a.id});
      expect(fresh.playlists, ['Road']);
      expect(fresh.playlistTracks['Road'], [a.id, b.id]);
      expect(fresh.playlistMeta('Road').description, 'long drives');
      expect(fresh.savedCollections.single.title, 'Artist A');
      expect(fresh.library.state.hiddenTracks.keys, [b.id]);
      expect(fresh.resolveIds([a.id, b.id]).length, 2);

      final again = fresh.importLibrary(backup)!;
      expect(again.isEmpty, true, reason: 'importing twice adds nothing');
      expect(fresh.playlists, ['Road']);
      await fresh.close();
      await s.close();
    });

    test('import merges into an existing playlist of the same name', () async {
      final s = await _session(catalog: [a, b]);
      s.library.createPlaylist('road');
      s.addPlaylistTracks('road', [a]);
      final other = await _session(catalog: [a, b]);
      other.library.createPlaylist('Road');
      other.addPlaylistTracks('Road', [a, b]);
      final result = s.importLibrary(other.exportLibrary())!;
      expect(result.playlists, 0);
      expect(s.playlists, ['road']);
      expect(s.playlistTracks['road'], [a.id, b.id]);
      await other.close();
      await s.close();
    });

    test('reads backups written by Stillwave, before the rename', () async {
      final other = await _session(catalog: [a, b]);
      other.library.createPlaylist('road');
      other.addPlaylistTracks('road', [a, b]);
      final legacy = other
          .exportLibrary()
          .replaceFirst('"aria-library"', '"stillwave-library"');
      expect(legacy, contains('stillwave-library'));
      final s = await _session();
      expect(MusicSession.previewBackup(legacy), isNotNull);
      expect(s.importLibrary(legacy), isNotNull);
      expect(s.playlistTracks['road'], [a.id, b.id]);
      await other.close();
      await s.close();
    });

    test('rejects text that is not a backup', () async {
      final s = await _session();
      expect(s.importLibrary('not json'), isNull);
      expect(s.importLibrary('{"format":"other"}'), isNull);
      expect(s.importLibrary('{"format":"aria-library","version":9}'),
          isNull);
      await s.close();
    });

    test('copyToPlaylist makes a unique editable playlist', () async {
      final s = await _session(catalog: [a, b]);
      expect(s.copyToPlaylist('Mix', [a, b]), 'Mix');
      expect(s.copyToPlaylist('Mix', [a]), 'Mix (2)');
      expect(s.copyToPlaylist('  ', [a]), 'Playlist');
      expect(s.playlistTracks['Mix'], [a.id, b.id]);
      await s.close();
    });
  });

  test('suggestions come from related music, not what is already inside',
      () async {
    final a = _t('a', 'Alpha', 'Artist A');
    final rel1 = _t('r1', 'Rel One', 'Artist R'),
        rel2 = _t('r2', 'Rel Two', 'Hidden');
    final s = await _session(catalog: [
      a
    ], extra: {
      'playlists': ['P'],
      'playlistIds': {'P': 'pid'},
      'tracks': {
        'P': [a.id]
      },
      'relatedTracks': {
        a.id: [rel1.toJson(), rel2.toJson(), a.toJson()]
      },
      'hiddenArtists': {'hidden': 'Hidden'},
    });
    expect(s.suggestedForPlaylist('P').map((song) => song.id), [rel1.id]);
    expect(s.suggestedForPlaylist('Nope'), isEmpty);
    await s.close();
  });

  test('formatBytes and text matching', () {
    expect(formatBytes(512), '512 B');
    expect(formatBytes(1536), '1.5 KB');
    expect(formatBytes(5 * 1024 * 1024), '5.0 MB');
    expect(formatBytes(250 * 1024 * 1024), '250 MB');
    expect(searchTextMatches('Travis Scott - Sicko Mode', 'scott mode'), true);
    expect(searchTextMatches('Travis Scott', 'scott drake'), false);
    expect(searchTextMatches('anything', '  '), false);
  });

  group('library screens', () {
    Future<void> pump(WidgetTester tester, Widget child) async {
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
          theme: ariaTheme(Brightness.dark), home: Scaffold(body: child)));
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('sort menu and list layout are remembered in the session',
        (tester) async {
      final s = MusicSession(persist: false);
      await tester.runAsync(() => s.ready);
      await pump(tester, LibraryPage(s: s));
      expect(find.text('Library order'), findsOneWidget);
      await tester.tap(find.byTooltip('Sort collections'));
      await tester.pumpAndSettle();
      expect(find.text('Recently added'), findsWidgets);
      expect(find.text('Most played'), findsWidgets);
      await tester.tap(find.text('A–Z').last);
      await tester.pumpAndSettle();
      expect(s.libraryBrowse.state.sort, LibrarySort.title);
      expect(find.byTooltip('Show as list'), findsOneWidget);
      await tester.tap(find.byTooltip('Show as list'));
      await tester.pumpAndSettle();
      expect(s.libraryBrowse.state.listLayout, true);
      expect(find.byTooltip('Show as grid'), findsOneWidget);
      expect(find.byType(CollectionPreviewGrid), findsWidgets);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('Liked Songs: newest first, search, sort, select and remove',
        (tester) async {
      final s = MusicSession(persist: false);
      await tester.runAsync(() => s.ready);
      await pump(
          tester,
          CollectionPage(
              s: s, title: 'Favorites', items: const [], kind: 'Favorites'));
      expect(find.text('Play'), findsOneWidget);
      expect(find.text('Shuffle'), findsOneWidget);
      expect(find.text('Recently liked'), findsOneWidget);
      final rows = tester.widgetList<TrackRow>(find.byType(TrackRow)).toList();
      expect(rows.first.song.id, 'salt', reason: 'last liked comes first');
      await tester.enterText(find.byType(TextField), 'glass');
      await tester.pump();
      expect(find.byType(TrackRow), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'zzzz');
      await tester.pump();
      expect(find.text('No matching favorites'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      await tester.tap(find.byTooltip('Sort songs'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Title').last);
      await tester.pumpAndSettle();
      final sorted = tester
          .widgetList<TrackRow>(find.byType(TrackRow))
          .map((row) => row.song.title.toLowerCase())
          .toList();
      expect(sorted, [...sorted]..sort());
      await tester.tap(find.byTooltip('Select songs'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('select-glass')));
      await tester.pump();
      expect(find.text('1 selected'), findsOneWidget);
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(s.likes.contains('glass'), false);
      expect(s.likes.length, 9);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets(
        'a local playlist shows its description and takes searched adds',
        (tester) async {
      final s = MusicSession(persist: false);
      await tester.runAsync(() => s.ready);
      s.createPlaylist('Night drive');
      s.setPlaylistDescription('Night drive', 'for the long way home');
      await pump(
          tester,
          CollectionPage(
              s: s, title: 'Night drive', items: const [], kind: 'Playlist'));
      expect(find.text('for the long way home'), findsOneWidget);
      await tester.tap(find.text('Add tracks'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'afterimage');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('add-after')), findsOneWidget);
      expect(find.byKey(const ValueKey('add-glass')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('add-after')));
      await tester.pumpAndSettle();
      expect(s.playlistTracks['Night drive'], ['after']);
      expect(find.text('Done'), findsOneWidget, reason: 'sheet stays open');
      await tester.tap(find.byKey(const ValueKey('add-after')));
      await tester.pumpAndSettle();
      expect(s.playlistTracks['Night drive'], isEmpty,
          reason: 'tapping again takes it back');
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('swiping a playlist song removes it and Undo restores it',
        (tester) async {
      final s = MusicSession(persist: false);
      await tester.runAsync(() => s.ready);
      s.createPlaylist('P');
      s.addPlaylistTracks('P', [songs[0], songs[1], songs[2]]);
      await pump(tester,
          CollectionPage(s: s, title: 'P', items: const [], kind: 'Playlist'));
      await tester.drag(find.byKey(const ValueKey('playlist-row-after')),
          const Offset(-700, 0));
      await tester.pumpAndSettle();
      expect(s.playlistTracks['P'], ['glass', 'lunar']);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(s.playlistTracks['P'], ['glass', 'after', 'lunar']);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('backup page copies a backup and restores one', (tester) async {
      String? clipboard;
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String;
        }
        if (call.method == 'Clipboard.getData') return {'text': clipboard};
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      final s = MusicSession(persist: false);
      await tester.runAsync(() => s.ready);
      s.createPlaylist('Backed up');
      await pump(tester, LibraryBackupPage(s: s));
      expect(find.byKey(const ValueKey('backup-save-file')), findsOneWidget);
      await tester.tap(find.text('Copy and paste instead'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy backup'));
      await tester.pumpAndSettle();
      expect(clipboard, contains('aria-library'));
      s.deletePlaylist('Backed up');
      expect(s.lastBackupAt, isNotNull);
      expect(find.byKey(const ValueKey('backup-last')), findsOneWidget);
      await tester.ensureVisible(
          find.text('Paste from clipboard', skipOffstage: false));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Paste from clipboard'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restore'));
      await tester.pumpAndSettle();
      expect(find.text('Restore this backup?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('backup-confirm')));
      await tester.pumpAndSettle();
      expect(s.playlists, contains('Backed up'));
      expect(find.textContaining('Restored'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'garbage');
      await tester.ensureVisible(find.text('Restore'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restore'));
      await tester.pumpAndSettle();
      expect(find.text('That is not a ARIA backup.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('hidden music restores with undo and restores all',
        (tester) async {
      final s = MusicSession(persist: false);
      await tester.runAsync(() => s.ready);
      final glass = s.catalog.lookup('glass')!;
      final lunar = s.catalog.lookup('lunar')!;
      s.hideTrack(glass);
      s.hideArtist(lunar);
      await pump(tester, HiddenRecommendationsPage(s: s));
      expect(find.text('Hidden music'), findsOneWidget);
      expect(find.text('Songs (1)'), findsOneWidget);
      expect(find.text('Artists (1)'), findsOneWidget);
      await tester.tap(find.descendant(
          of: find.byKey(const ValueKey('hidden-track-glass')),
          matching: find.text('Restore')));
      await tester.pumpAndSettle();
      expect(s.library.state.hiddenTracks, isEmpty);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(s.library.state.hiddenTracks.keys, ['glass']);
      await tester.tap(find.byKey(const ValueKey('hidden-restore-all')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Restore all'));
      await tester.pumpAndSettle();
      expect(s.library.state.hiddenTracks, isEmpty);
      expect(s.library.state.hiddenArtists, isEmpty);
      expect(find.text('Nothing hidden'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });
  });

  group('top result', () {
    SearchHit artist(String name) =>
        SearchHit(kind: 'artist', id: 'UC-$name', title: name);
    SearchHit album(String name) =>
        SearchHit(kind: 'album', id: 'MP-$name', title: name, subtitle: 'X');
    final song = _t('s', 'Travis', 'Someone');

    test('an exactly named artist beats a same-named song', () {
      final best = bestSearchMatch('Travis Scott', [
        _songHit(_t('x', 'Travis Scott', 'Other')),
        artist('Travis Scott'),
        album('Astroworld'),
      ]);
      expect(best!.kind, 'artist');
    });

    test('the provider pick wins; videos and unrelated hits never do', () {
      final picked = SearchHit(
          kind: 'album', id: 'MPx', title: 'Whatever', topResult: true);
      expect(bestSearchMatch('anything', [artist('anything'), picked]), picked);
      expect(
          bestSearchMatch('anything',
              [_songHit(_t('v', 'anything', 'A'), section: 'Videos')]),
          isNull);
      expect(bestSearchMatch('zzz', [artist('Band'), album('Record')]), isNull);
      expect(
          bestSearchMatch('band',
              [const SearchHit(kind: 'profile', id: 'UCp', title: 'Band')]),
          isNull,
          reason: 'user channels are not best matches');
      expect(bestSearchMatch('   ', [artist('Band')]), isNull);
      expect(bestSearchMatch('travis', [_songHit(song)])!.song, song,
          reason: 'prefix match');
    });

    test('punctuation and case do not matter; collaboration songs match', () {
      final collab = _songHit(_t('c', 'Sicko Mode', 'Travis Scott, Drake'));
      expect(bestSearchMatch('SICKO-mode!', [collab]), collab);
      expect(bestSearchMatch('sicko drake', [collab]), collab);
    });

    testWidgets('the card shows above the lists and removes the duplicate',
        (tester) async {
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final s = MusicSession(persist: false);
      await tester.runAsync(() => s.ready);
      await tester.pumpWidget(MaterialApp(
          theme: ariaTheme(Brightness.dark),
          home: Scaffold(body: SearchPage(s: s))));
      await tester.runAsync(() => s.search.submit('Nora Vale'));
      await tester.pump();
      expect(s.search.state.items, isNotEmpty);
      expect(find.text('Top result'), findsOneWidget);
      expect(find.byKey(const ValueKey('top-result')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });
  });

  group('structured All results', () {
    SearchHit collection(String kind, String id, String title,
            [String section = '']) =>
        SearchHit(
            kind: kind,
            id: id,
            title: title,
            subtitle: 'sub',
            sectionTitle: section);

    testWidgets('songs, artists, albums and playlists each get a section',
        (tester) async {
      tester.view.physicalSize = const Size(900, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final owned = _t('owned', 'Owned Neon Song', 'Neon Band');
      final hits = [
        for (var i = 0; i < 7; i++)
          _songHit(_t('n$i', 'Neon Song $i', 'Neon Band'), section: 'Songs'),
        collection('album', 'alb', 'Neon Album', 'Albums'),
        collection('artist', 'art', 'Neon Band', 'Artists'),
        for (var i = 0; i < 6; i++)
          collection('playlist', 'pl$i', 'Neon Mix $i', 'Playlists'),
        _songHit(_t('vid', 'Neon Video', 'Neon Band'), section: 'Videos'),
      ];
      final s = await _session(
          catalog: [owned],
          likes: {owned.id},
          repository: _TypedRepo(hits));
      await tester.pumpWidget(MaterialApp(
          theme: ariaTheme(Brightness.dark),
          home: Scaffold(body: SearchPage(s: s))));
      await tester.runAsync(() => s.search.submit('neon'));
      await tester.pump();
      for (final heading in ['Songs', 'Artists', 'Albums', 'Playlists', 'Videos']) {
        expect(find.text(heading), findsWidgets, reason: heading);
      }
      // Songs lead: the first song row sits above the Albums heading.
      expect(tester.getTopLeft(find.text('Neon Song 3')).dy,
          lessThan(tester.getTopLeft(find.text('Albums').last).dy));
      // Library matches come after the provider results, never before.
      final library = find.text('In your library');
      if (library.evaluate().isNotEmpty) {
        expect(tester.getTopLeft(library).dy,
            greaterThan(tester.getTopLeft(find.text('Playlists').last).dy));
      }
      // Capped sections link to their category.
      expect(find.text('See all'), findsWidgets);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });
  });

  group('moods and genres', () {
    test('groups load; failures and offline give nothing', () async {
      final repo = _MoodRepo();
      final s = await _session(repository: repo);
      expect(s.supportsMoods, true);
      expect(
          (await s.loadMoodGroups()).map((g) => g.title), ['Moods', 'Genres']);
      await s.close();
      final bad = await _session(repository: _MoodRepo(fail: true));
      expect(await bad.loadMoodGroups(), isEmpty);
      await bad.close();
      final plain = await _session();
      expect(plain.supportsMoods, false);
      expect(await plain.loadMoodGroups(), isEmpty);
      await plain.close();
    });

    test('a mood page leads with taste searches and filters the provider page',
        () async {
      final fave = _t('fave', 'F', 'Loved Artist');
      final stranger = _t('stranger', 'S', 'Stranger');
      final chill = [
        for (var i = 0; i < 3; i++) _t('c$i', 'C$i', 'Loved Artist')
      ];
      final repo = _MoodRepo()
        ..searchResults['loved artist Chill'] = chill
        ..sections = [
          DiscoverySection('m1', 'Relaxing', [stranger, fave])
        ];
      final s = await _session(
          catalog: [fave],
          likes: {fave.id},
          playCounts: {fave.id: 4},
          repository: repo);
      final page =
          await s.moodPage(const MoodTile('Chill', 'FEmood', params: 'p1'));
      expect(page.shelves.first.title, 'Chill · Loved Artist');
      expect(page.shelves.last.tracks.map((song) => song.id), [fave.id],
          reason: 'strangers are filtered out');
      await s.close();
    });

    test('a failing provider with no taste shelves throws', () async {
      final s = await _session(repository: _MoodRepo(fail: true));
      expect(() => s.moodPage(const MoodTile('Chill', 'FEmood')),
          throwsStateError);
      await s.close();
    });

    test('platform bridge parses tiles and mood pages', () async {
      const channel = MethodChannel('aria/catalog');
      final previous = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() {
        debugDefaultTargetPlatformOverride = previous;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'moods') {
          return {
            'groups': [
              {
                'title': 'Moods',
                'tiles': [
                  {
                    'title': 'Chill',
                    'browseId': 'FEmood',
                    'params': 'p',
                    'color': 4281000000
                  },
                  {'title': '', 'browseId': 'FEx'},
                  {'title': 'No id', 'browseId': ''},
                ]
              },
              {'title': 'Empty', 'tiles': []},
            ]
          };
        }
        return {
          'sections': [
            {
              'id': 'mood-1',
              'title': 'Calm',
              'tracks': [
                {
                  'kind': 'song',
                  'id': 'a',
                  'videoId': 'a',
                  'title': 'a',
                  'artist': 'X',
                  'duration': 1
                }
              ],
              'artists': [],
              'collections': [],
            }
          ]
        };
      });
      final groups = await CatalogPlatform.moods();
      expect(groups.length, 1);
      expect(groups.single.tiles.single.title, 'Chill');
      expect(groups.single.tiles.single.params, 'p');
      final sections =
          await CatalogPlatform.moodPage(groups.single.tiles.single);
      expect(sections.single.title, 'Calm');
      expect(calls.last.arguments, {'browseId': 'FEmood', 'params': 'p'});
    });

    testWidgets('Browse all shows tiles that open a mood page', (tester) async {
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = _MoodRepo()
        ..sections = [
          DiscoverySection(
              'm1', 'Relaxing', [_t('x', 'Calm Song', 'Calm Artist')])
        ];
      final s = MusicSession(persist: false, repository: repo);
      await tester.runAsync(() => s.ready);
      await tester.pumpWidget(MaterialApp(
          theme: ariaTheme(Brightness.dark),
          home: Scaffold(body: SearchPage(s: s))));
      await tester.pump();
      await tester.pump();
      expect(find.text('Browse all'), findsOneWidget);
      expect(find.text('Chill'), findsOneWidget);
      await tester.tap(find.text('Chill'));
      await tester.pump();
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(MoodPage), findsOneWidget);
      expect(find.text('Relaxing'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });
  });
}
