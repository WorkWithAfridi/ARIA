import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

Song _t(String id, String artist) =>
    Song('yt:$id', id, artist, '$id album', Colors.black, Icons.music_note, 180,
        videoId: id);
SearchHit _artist(String id, String name) =>
    SearchHit(kind: 'artist', id: id, title: name);
SearchHit _album(String id, String name, {String by = ''}) =>
    SearchHit(kind: 'album', id: id, title: name, subtitle: by);
SearchHit _playlist(String id, String name) =>
    SearchHit(kind: 'playlist', id: id, title: name);

class _Provider
    implements
        MusicRepository,
        HomeDiscoveryRepository,
        HomeChipsRepository,
        RelatedPageRepository {
  _Provider({this.chips = const []});
  List<HomeChip> chips;
  @override
  List<HomeChip> get homeChips => chips;
  final chipSections = <String, List<DiscoverySection>>{};
  final chipGates = <String, Completer<void>>{};
  final chipFailures = <String>{};
  final chipCalls = <String>[];
  RelatedPage Function(Song seed)? related;
  int relatedCalls = 0;
  bool failRelatedPage = false;
  List<DiscoverySection> home = [];

  @override
  bool get isOnline => true;
  @override
  List<Song> get tracks => [];
  final searches = <String>[];
  final searchResults = <String, List<Song>>{};
  @override
  Future<List<Song>> search(String query) async {
    searches.add(query);
    return searchResults[query] ?? [];
  }

  @override
  Future<List<DiscoverySection>> homeSections(
          {String query = '', bool personalized = false}) async =>
      home;
  @override
  Future<List<DiscoverySection>> homeChipSections(HomeChip chip) async {
    chipCalls.add(chip.params);
    await chipGates[chip.params]?.future;
    if (chipFailures.contains(chip.params)) throw StateError('unavailable');
    return chipSections[chip.params] ?? const [];
  }

  @override
  Future<RelatedPage> relatedPage(Song seed) async {
    relatedCalls++;
    if (failRelatedPage) throw StateError('unavailable');
    return related?.call(seed) ?? RelatedPage(const []);
  }

  @override
  void close() {}
}

Future<MusicSession> _session(
  _Provider repo,
  DateTime Function() clock, {
  List<Song> catalog = const [],
  Map<String, int> playCounts = const {},
  List<Song> recent = const [],
  Map<String, Object?> extra = const {},
}) async {
  SharedPreferences.setMockInitialValues({
    'stillwave': jsonEncode({
      'catalog': [for (final song in catalog) song.toJson()],
      'playCounts': playCounts,
      'recentlyPlayed': [for (final song in recent) song.id],
      'playlists': <String>[],
      ...extra,
    })
  });
  final s = MusicSession(persist: false, repository: repo, clock: clock);
  await s.ready;
  await s.restore();
  return s;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final day = DateTime(2026, 12, 19, 9);
  const relax = HomeChip('Relax', 'p-relax');
  const workout = HomeChip('Workout', 'p-workout');
  DiscoverySection shelf(String id, String title, List<Song> tracks,
          {List<SearchHit> artists = const [],
          List<SearchHit> collections = const []}) =>
      DiscoverySection(id, title, tracks,
          artists: artists, collections: collections);

  group('HomeChipViewModel', () {
    late _Provider repo;
    late DateTime now;
    late HomeChipViewModel chips;
    setUp(() {
      now = day;
      repo = _Provider(chips: [relax, workout])
        ..chipSections['p-relax'] = [
          shelf('c1', 'Calm', [_t('calm', 'A')])
        ]
        ..chipSections['p-workout'] = [
          shelf('c2', 'Pump', [_t('pump', 'B')])
        ];
      chips = HomeChipViewModel(repo, clock: () => now)..setChips(repo.chips);
    });
    tearDown(() => chips.close());

    test('selecting a chip loads its shelves; selecting it again leaves',
        () async {
      await chips.select(relax);
      expect(chips.state.selected, relax);
      expect(chips.state.sections.single.title, 'Calm');
      expect(chips.state.loading, false);
      await chips.select(relax);
      expect(chips.state.selected, isNull);
      expect(chips.state.sections, isEmpty);
      expect(chips.state.chips, [relax, workout]);
    });

    test('chip pages are cached for ten minutes; reload bypasses the cache',
        () async {
      await chips.select(relax);
      await chips.select(null);
      await chips.select(relax);
      expect(repo.chipCalls, ['p-relax']);
      now = day.add(const Duration(minutes: 11));
      await chips.select(null);
      await chips.select(relax);
      expect(repo.chipCalls, ['p-relax', 'p-relax']);
      await chips.reload();
      expect(repo.chipCalls.length, 3);
    });

    test('a slow earlier chip cannot overwrite a newer selection', () async {
      repo.chipGates['p-relax'] = Completer<void>();
      final slow = chips.select(relax);
      await chips.select(workout);
      repo.chipGates['p-relax']!.complete();
      await slow;
      expect(chips.state.selected, workout);
      expect(chips.state.sections.single.title, 'Pump');
    });

    test('failures and empty pages keep the selection and say why', () async {
      repo.chipFailures.add('p-relax');
      await chips.select(relax);
      expect(chips.state.selected, relax);
      expect(chips.state.error, contains('Relax'));
      expect(chips.state.loading, false);
      repo.chipFailures.clear();
      await chips.reload();
      expect(chips.state.error, isEmpty);
      expect(chips.state.sections, isNotEmpty);
      repo.chipSections['p-workout'] = [];
      await chips.select(workout);
      expect(chips.state.error, contains('Nothing to show'));
    });

    test('a refresh that drops the selected chip returns to the feed',
        () async {
      await chips.select(relax);
      chips.setChips([workout]);
      expect(chips.state.selected, isNull);
      expect(chips.state.sections, isEmpty);
      chips.setChips([workout, relax]);
      expect(chips.state.chips, [workout, relax]);
    });
  });

  group('session chips', () {
    test('a Home refresh publishes the provider chips and reloads the open one',
        () async {
      final repo = _Provider(chips: [relax])
        ..chipSections['p-relax'] = [
          shelf('c1', 'Calm', [_t('calm', 'A')])
        ];
      final s = await _session(repo, () => day);
      await s.refreshHome();
      expect(s.homeChips.state.chips, [relax]);
      await s.homeChips.select(relax);
      expect(repo.chipCalls.length, 1);
      await s.refreshHome();
      expect(repo.chipCalls.length, 2, reason: 'pull to refresh reloads');
      await s.close();
    });

    test('going offline leaves the chip; chips survive a restart', () async {
      final repo = _Provider(chips: [relax, workout])
        ..chipSections['p-relax'] = [
          shelf('c1', 'Calm', [_t('calm', 'A')])
        ];
      final s = await _session(repo, () => day);
      await s.refreshHome();
      await s.homeChips.select(relax);
      s.setOffline(true);
      await Future<void>.delayed(Duration.zero);
      expect(s.homeChips.state.selected, isNull);
      s.setOffline(false);
      await s.save();
      await s.close();

      final restored = MusicSession(
          persist: false, repository: _Provider(), clock: () => day);
      await restored.ready;
      await restored.restore();
      expect(restored.homeChips.state.chips, [relax, workout]);
      await restored.close();
    });

    test('chip shelves hide blocked music and put familiar artists first',
        () async {
      final fave = _t('fave', 'Loved Artist');
      final other = _t('other', 'Other Artist');
      final hiddenSong = _t('hidden', 'Other Artist');
      final blockedArtist = _t('blocked', 'Blocked Artist');
      final repo = _Provider(chips: [relax])
        ..chipSections['p-relax'] = [
          shelf('c1', 'Calm', [
            other,
            blockedArtist,
            hiddenSong,
            fave
          ], artists: [
            _artist('UC1', 'Blocked Artist'),
            _artist('UC2', 'Loved Artist'),
            _artist('UC3', 'Stranger'),
          ], collections: [
            _album('MPRE1', 'Soft Album', by: 'Loved Artist'),
            _album('MPRE2', 'Foreign Album', by: 'Somebody Else'),
            _playlist('PL1', 'Soft Playlist'),
            _playlist('PL2', 'This Is Loved Artist'),
          ])
        ];
      final s = await _session(repo, () => day, catalog: [
        fave
      ], playCounts: {
        fave.id: 4
      }, recent: [
        fave
      ], extra: {
        'hiddenArtists': {'blocked artist': 'Blocked Artist'},
        'hiddenTracks': {hiddenSong.id: 'hidden'},
      });
      await s.refreshHome();
      await s.homeChips.select(relax);
      final page = s.chipPage;
      expect(page.shelves.single.tracks.map((song) => song.id), [fave.id],
          reason: 'only the listener\'s artists; strangers, blocked and '
              'hidden songs are gone');
      expect(page.artists.map((card) => card.title), ['Loved Artist']);
      expect(page.artists.single.familiar, true);
      expect(page.collections.map((card) => card.title),
          ['Soft Album', 'This Is Loved Artist']);
      expect(page.collections.first.providerId, 'MPRE1');
      expect(identical(s.chipPage, page), true);
      await s.close();
    });
  });

  group('chips match the listener\'s taste', () {
    final fave = _t('fave', 'Loved Artist');
    final collab = _t('collab', 'Someone, Loved Artist');
    final similar = _t('similar', 'Cousin Band');
    final relatedOnly = _t('rel', 'Radio Band');
    final stranger = _t('stranger', 'Stranger');

    Future<MusicSession> listener(_Provider repo,
            {Map<String, Object?> extra = const {}}) =>
        _session(repo, () => day, catalog: [
          fave
        ], playCounts: {
          fave.id: 4
        }, recent: [
          fave
        ], extra: {
          'relatedTracks': {
            fave.id: [relatedOnly.toJson()]
          },
          'relatedFetchedAt': {fave.id: day.millisecondsSinceEpoch},
          'relatedExtras': {
            fave.id: {
              'artists': [
                {'kind': 'artist', 'id': 'UC7', 'title': 'Cousin Band'}
              ],
              'collections': [],
            }
          },
          ...extra,
        });

    test('songs by played, similar and related artists stay, strangers go',
        () async {
      final repo = _Provider(chips: [relax])
        ..chipSections['p-relax'] = [
          shelf('c1', 'Calm', [stranger, relatedOnly, similar, fave, collab])
        ];
      final s = await listener(repo);
      await s.refreshHome();
      await s.homeChips.select(relax);
      expect(s.chipPage.shelves.single.tracks.map((song) => song.id),
          [fave.id, collab.id, similar.id, relatedOnly.id],
          reason: 'played, collaboration, similar, then related');
      await s.close();
    });

    test('a mood nothing in matches says so instead of showing strangers',
        () async {
      final repo = _Provider(chips: [relax])
        ..chipSections['p-relax'] = [
          shelf('c1', 'Calm', [stranger])
        ];
      final s = await listener(repo);
      await s.refreshHome();
      await s.homeChips.select(relax);
      final page = s.chipPage;
      expect(page.shelves, isEmpty);
      expect(page.emptyMessage, contains('matches your listening'));
      await s.close();
    });

    test('a listener with no history sees the provider page unfiltered',
        () async {
      final repo = _Provider(chips: [relax])
        ..chipSections['p-relax'] = [
          shelf('c1', 'Calm', [stranger])
        ];
      final s = await _session(repo, () => day);
      await s.refreshHome();
      await s.homeChips.select(relax);
      expect(s.chipPage.shelves.single.tracks, [stranger]);
      await s.close();
    });

    test('mood searches over the top artists lead the page', () async {
      final calm = [for (var i = 0; i < 3; i++) _t('calm$i', 'Loved Artist')];
      final wrong = _t('wrong', 'Not Them');
      final repo = _Provider(chips: [relax])
        ..searchResults['loved artist Relax'] = [
          calm[0],
          wrong,
          ...calm.skip(1)
        ]
        ..chipSections['p-relax'] = [
          shelf('c1', 'Calm', [fave])
        ];
      final s = await listener(repo);
      await s.refreshHome();
      await s.homeChips.select(relax);
      expect(repo.searches, contains('loved artist Relax'));
      final shelves = s.chipPage.shelves;
      expect(shelves.first.title, 'Relax · Loved Artist');
      expect(shelves.first.tracks.map((song) => song.id),
          calm.map((song) => song.id).toList(),
          reason: 'only songs actually by the searched artist');
      expect(shelves.last.title, 'Calm');
      await s.close();
    });

    test('taste shelves still show when the provider page fails', () async {
      final calm = [for (var i = 0; i < 3; i++) _t('c$i', 'Loved Artist')];
      final repo = _Provider(chips: [relax])
        ..searchResults['loved artist Relax'] = calm
        ..chipFailures.add('p-relax');
      final s = await listener(repo);
      await s.refreshHome();
      await s.homeChips.select(relax);
      expect(s.homeChips.state.error, isEmpty);
      expect(s.chipPage.shelves.single.tracks.length, 3);
      await s.close();
    });

    test('hidden artists are never searched for', () async {
      final repo = _Provider(chips: [relax]);
      final s = await listener(repo, extra: {
        'hiddenArtists': {'loved artist': 'Loved Artist'}
      });
      await s.refreshHome();
      await s.homeChips.select(relax);
      expect(repo.searches.where((query) => query.endsWith('Relax')), isEmpty);
      await s.close();
    });

    test('homeArtistParts splits collaborations', () {
      expect(homeArtistParts('A, B & C feat. D'),
          containsAll(['a', 'b', 'c', 'd', 'a, b & c feat. d']));
    });
  });

  group('related pages', () {
    final seed = _t('seed', 'Seed Artist');
    final radio = [for (var i = 0; i < 4; i++) _t('radio$i', 'Radio $i')];
    final similarSong = _t('similar-song', 'Similar Band');
    final plain = _t('plain', 'Plain Artist');

    RelatedPage page(Song _) => RelatedPage(radio, sections: [
          shelf('r1', 'You might also like', [similarSong]),
          shelf('r2', 'Similar artists', const [],
              artists: [_artist('UCsim', 'Similar Band')]),
          shelf('r3', 'Recommended playlists', const [],
              collections: [_playlist('PLrec', 'Recommended Mix')]),
        ]);

    Future<MusicSession> session(_Provider repo,
            {List<Song> extra = const []}) =>
        _session(repo, () => day,
            catalog: [seed, ...extra],
            playCounts: {seed.id: 3},
            recent: [seed]);

    test('radio and similar songs alternate, and one request serves both',
        () async {
      final repo = _Provider()..related = page;
      final s = await session(repo);
      await s.refreshHome();
      expect(repo.relatedCalls, 1);
      final related = s.homeFeed.discoveries.map((song) => song.id).toSet();
      expect(related,
          containsAll([...radio.map((song) => song.id), similarSong.id]));
      await s.close();
    });

    test('similar artists boost songs and fill the Artists grid', () async {
      final repo = _Provider()..related = page;
      // `plain` is a discovery with no relationship to the seed.
      final s = await session(repo, extra: [plain]);
      s.catalog.register([plain]);
      repo.home = [
        shelf('h', 'More', [plain])
      ];
      await s.refreshHome();
      final order = s.homeFeed.discoveries.map((song) => song.id).toList();
      expect(order.indexOf(similarSong.id), lessThan(order.indexOf(plain.id)));
      expect(s.homeFeed.artists.map((card) => card.title),
          contains('Similar Band'));
      expect(
          s.homeFeed.artists
              .firstWhere((card) => card.title == 'Similar Band')
              .providerId,
          'UCsim');
      expect(s.homeFeed.collections.map((card) => card.title),
          contains('Recommended Mix'));
      await s.close();
    });

    test('a hidden similar artist leaves the grid and the ranking', () async {
      final repo = _Provider()..related = page;
      final s = await session(repo);
      await s.refreshHome();
      s.hideArtist(similarSong);
      expect(s.homeFeed.artists.map((card) => card.title),
          isNot(contains('Similar Band')));
      expect(s.homeFeed.discoveries, isNot(contains(similarSong)));
      await s.close();
    });

    test('provider shelf playlists and albums reach the grids', () async {
      final repo = _Provider()
        ..home = [
          shelf('h', 'Picked', [_t('x', 'X')],
              collections: [_album('MPREx', 'Shelf Album')])
        ];
      final s = await session(repo);
      await s.refreshHome();
      expect(s.homeFeed.collections.map((card) => card.title),
          contains('Shelf Album'));
      await s.close();
    });

    test('a failing related page falls back to the plain related radio',
        () async {
      final repo = _Provider()..failRelatedPage = true;
      final s = await session(repo);
      await s.refreshHome();
      expect(repo.relatedCalls, greaterThan(0));
      expect(s.homeFeed.artists.map((card) => card.title),
          isNot(contains('Similar Band')));
      await s.close();
    });

    test('similar artists and playlists survive a restart', () async {
      final repo = _Provider()..related = page;
      SharedPreferences.setMockInitialValues({});
      final first = MusicSession(repository: repo, clock: () => day);
      await first.ready;
      first.catalog.register([seed]);
      first.playback.restore({
        'playCounts': {seed.id: 3},
        'recentlyPlayed': [seed.id],
      });
      await first.refreshHome();
      await first.save();
      await first.close();

      final restored = MusicSession(repository: _Provider(), clock: () => day);
      await restored.ready;
      final titles = restored.homeFeed.artists.map((card) => card.title);
      expect(titles, contains('Similar Band'));
      expect(restored.homeFeed.collections.map((card) => card.title),
          contains('Recommended Mix'));
      await restored.close();
    });
  });

  group('platform bridge parsing', () {
    const channel = MethodChannel('stillwave/metrolist');
    late TargetPlatform? previous;
    setUp(() {
      previous = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
    });
    tearDown(() {
      debugDefaultTargetPlatformOverride = previous;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });
    void bridge(Future<Object?> Function(MethodCall call) handler) =>
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, handler);
    Map<String, Object?> song(String id) => {
          'kind': 'song',
          'id': id,
          'videoId': id,
          'title': id,
          'artist': 'Artist',
          'duration': 100,
        };

    test('home returns shelves with artists, collections and chips', () async {
      MethodCall? seen;
      bridge((call) async {
        seen = call;
        return {
          'sections': [
            {
              'id': 'charts-0',
              'title': 'Top songs',
              'tracks': [song('a')],
              'artists': [
                {'kind': 'artist', 'id': 'UC1', 'title': 'Band'},
                {'kind': 'song', 'id': 'bad', 'title': 'Not an artist'},
              ],
              'collections': [
                {'kind': 'album', 'id': 'MPRE1', 'title': 'Album'},
                {'kind': 'playlist', 'id': 'PL1', 'title': 'List'},
                {'kind': 'album', 'id': '', 'title': 'No id'},
              ],
            },
            {'id': 'empty', 'title': 'Empty', 'tracks': [], 'artists': []},
          ],
          'chips': [
            {'title': 'Relax', 'params': 'p1'},
            {'title': '', 'params': 'p2'},
            {'title': 'No params', 'params': ''},
          ],
        };
      });
      final page = await MetrolistPlatform.home();
      expect(seen!.method, 'home');
      expect(page.sections.map((section) => section.id), ['charts-0']);
      final section = page.sections.single;
      expect(section.tracks.single.videoId, 'a');
      expect(section.artists.map((hit) => hit.title), ['Band']);
      expect(section.collections.map((hit) => hit.kind), ['album', 'playlist']);
      expect(page.chips, [const HomeChip('Relax', 'p1')]);
    });

    test('a chip request passes its params; related page maps sections',
        () async {
      final calls = <MethodCall>[];
      bridge((call) async {
        calls.add(call);
        if (call.method == 'relatedPage') {
          return {
            'tracks': [song('r')],
            'sections': [
              {
                'id': 'related-x-0',
                'title': 'Similar artists',
                'tracks': [],
                'artists': [
                  {'kind': 'artist', 'id': 'UC9', 'title': 'Near'}
                ],
              }
            ],
          };
        }
        return {'sections': [], 'chips': []};
      });
      await MetrolistPlatform.home(chip: 'p9');
      expect(calls.single.arguments, {'chip': 'p9'});
      final related = await MetrolistPlatform.relatedPage('x');
      expect(related.tracks.single.videoId, 'r');
      expect(related.sections.single.artists.single.title, 'Near');
      expect(calls.last.arguments, {'videoId': 'x'});
    });

    test('an empty video id never reaches the bridge', () async {
      var called = false;
      bridge((call) async {
        called = true;
        return null;
      });
      final related = await MetrolistPlatform.relatedPage('');
      expect(related.tracks, isEmpty);
      expect(called, false);
    });
  });

  group('Home chip row', () {
    testWidgets('a chip swaps the body in place and All returns',
        (tester) async {
      tester.view.physicalSize = const Size(900, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fave = _t('fave', 'Loved Artist');
      final repo = _Provider(chips: [relax])
        ..chipSections['p-relax'] = [
          shelf('c1', 'Calm evenings', [_t('calm', 'Calm Artist')])
        ]
        ..home = [
          shelf('h1', 'Trending now', [fave, _t('hot', 'Hot Artist')])
        ];
      final s =
          MusicSession(persist: false, repository: repo, clock: () => day);
      await tester.runAsync(() async {
        await s.ready;
        await s.refreshHome();
      });
      await tester.pumpWidget(MaterialApp(
          theme: stillwaveTheme(Brightness.dark),
          home: Scaffold(body: HomePage(s: s))));
      await tester.pump();
      expect(find.text('Relax'), findsOneWidget);
      expect(find.text('All'), findsOneWidget);
      expect(find.text('Calm evenings'), findsNothing);
      await tester.runAsync(() async {
        await s.homeChips.select(relax);
      });
      await tester.pump();
      expect(find.text('Calm evenings'), findsOneWidget);
      expect(find.text('Trending now'), findsNothing,
          reason: 'the personal feed is replaced while a chip is open');
      await tester.tap(find.text('All'));
      await tester.pump();
      expect(find.text('Calm evenings'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });
  });
}
