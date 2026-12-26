part of '../../app/app.dart';

/// What the listener picked during onboarding.
class TasteSelection {
  const TasteSelection(
      {this.songs = const [],
      this.artists = const [],
      this.artistSongs = const {},
      this.follow = true});
  final List<Song> songs;
  final List<SearchHit> artists;

  /// Top songs already loaded for picked artists, by artist id.
  final Map<String, List<Song>> artistSongs;

  /// Follow the picked artists (they then show in Library and Explore).
  final bool follow;

  bool get isEmpty => songs.isEmpty && artists.isEmpty;
}

/// Steps of the first-run flow. Building is shown while [IntroState.seeding].
enum IntroStep { welcome, taste }

@immutable
class IntroState {
  IntroState(
      {this.loading = true,
      this.complete = false,
      this.page = 0,
      this.query = '',
      Iterable<Song> results = const [],
      Iterable<SearchHit> artistResults = const [],
      Iterable<Song> pickedSongs = const [],
      Iterable<SearchHit> pickedArtists = const [],
      Iterable<MoodTile> genres = const [],
      this.genre,
      Iterable<SearchHit> gridArtists = const [],
      this.gridLoading = false,
      this.follow = true,
      this.withoutPicks = false,
      this.buildStep = 0,
      this.whatsNew = false,
      this.searching = false,
      this.seeding = false,
      this.searched = false,
      this.error = ''})
      : results = List.unmodifiable(results),
        artistResults = List.unmodifiable(artistResults),
        pickedSongs = List.unmodifiable(pickedSongs),
        pickedArtists = List.unmodifiable(pickedArtists),
        genres = List.unmodifiable(genres),
        gridArtists = List.unmodifiable(gridArtists);
  final bool loading, complete, searching, seeding, searched;
  final bool gridLoading, follow, withoutPicks, whatsNew;

  /// 0 welcome, 1 taste (see [IntroStep]).
  final int page;

  /// Building progress: 0 artists, 1 mix, 2 Explore, 3 done.
  final int buildStep;
  final String query, error;
  final List<Song> results;
  final List<SearchHit> artistResults;
  final List<Song> pickedSongs;
  final List<SearchHit> pickedArtists;
  final List<MoodTile> genres;
  final MoodTile? genre;
  final List<SearchHit> gridArtists;

  /// The first picked song (kept for older callers).
  Song? get selected => pickedSongs.firstOrNull;
  int get pickCount => pickedSongs.length + pickedArtists.length;
  bool get canContinueTaste => pickCount > 0 || withoutPicks;
  bool isPicked(SearchHit artist) =>
      pickedArtists.any((a) => a.id == artist.id);

  IntroState copyWith(
          {bool? loading,
          bool? complete,
          int? page,
          String? query,
          Iterable<Song>? results,
          Iterable<SearchHit>? artistResults,
          Iterable<Song>? pickedSongs,
          Iterable<SearchHit>? pickedArtists,
          Iterable<MoodTile>? genres,
          MoodTile? genre,
          Iterable<SearchHit>? gridArtists,
          bool? gridLoading,
          bool? follow,
          bool? withoutPicks,
          int? buildStep,
          bool? whatsNew,
          bool? searching,
          bool? seeding,
          bool? searched,
          String? error}) =>
      IntroState(
          loading: loading ?? this.loading,
          complete: complete ?? this.complete,
          page: page ?? this.page,
          query: query ?? this.query,
          results: results ?? this.results,
          artistResults: artistResults ?? this.artistResults,
          pickedSongs: pickedSongs ?? this.pickedSongs,
          pickedArtists: pickedArtists ?? this.pickedArtists,
          genres: genres ?? this.genres,
          genre: genre ?? this.genre,
          gridArtists: gridArtists ?? this.gridArtists,
          gridLoading: gridLoading ?? this.gridLoading,
          follow: follow ?? this.follow,
          withoutPicks: withoutPicks ?? this.withoutPicks,
          buildStep: buildStep ?? this.buildStep,
          whatsNew: whatsNew ?? this.whatsNew,
          searching: searching ?? this.searching,
          seeding: seeding ?? this.seeding,
          searched: searched ?? this.searched,
          error: error ?? this.error);
}

/// The first-run flow: welcome, then a taste picker (artists and songs),
/// then building Home. Also decides when existing listeners see "What's new".
class IntroViewModel extends Cubit<IntroState> {
  IntroViewModel(
      {this.repository = const MockMusicRepository(),
      this.seedTaste,
      this.onFinished,
      String? country})
      : _country = country,
        super(IntroState());
  final MusicRepository repository;

  /// The device's country (ISO code), for the "Top in …" chip. Read from the
  /// locale unless given.
  final String? _country;
  String get country =>
      (_country ?? ui.PlatformDispatcher.instance.locale.countryCode ?? '')
          .toUpperCase();

  /// Seeds Home and Explore; reports progress through the callback (0–2).
  final Future<void> Function(
      TasteSelection selection, void Function(int step) progress)? seedTaste;

  /// Runs once onboarding completes (the session arms the Explore hint).
  final void Function()? onFinished;

  static const version = 5;

  /// Bump when there is something new to tell existing listeners.
  static const whatsNewVersion = 2;
  static const pages = 2;

  /// The chip that shows the blended worldwide chart.
  static const trendingChip = MoodTile('Trending worldwide', 'chart:trending');

  /// Markets blended into "Trending worldwide", Global first. The global
  /// chart is ranked by views and leans on a few regions, so a handful of
  /// large markets on other continents balance it.
  static const chartMarkets = ['ZZ', 'US', 'GB', 'BR', 'KR', 'NG'];
  static const chartCacheKey = 'aria.chartArtists';
  static const chartCacheAge = Duration(days: 1);
  static const trendingCount = 36;
  static const minimumPicks = 1;
  static const recommendedPicks = 3;

  static bool wasCompleted(SharedPreferences prefs) =>
      (prefs.getInt('intro_version') ?? 0) >= 2 ||
      prefs.getBool('welcomed') == true;
  Timer? _debounce;
  int _generation = 0;
  int _gridGeneration = 0;
  final _artistPages = <String, List<Song>>{};
  bool _genresLoaded = false;
  ChartArtists? _chart;

  Future<void> initialize(Future<void> ready) async {
    await Future.wait(
        [ready, Future<void>.delayed(const Duration(milliseconds: 450))]);
    final prefs = await SharedPreferences.getInstance();
    final complete = wasCompleted(prefs);
    if (!isClosed) {
      emit(IntroState(
          loading: false,
          complete: complete,
          whatsNew: complete &&
              (prefs.getInt('whats_new_version') ?? 0) < whatsNewVersion));
    }
  }

  void selectPage(int page) {
    if (state.seeding) return;
    final next = page.clamp(0, pages - 1);
    emit(state.copyWith(page: next, error: ''));
    if (next == IntroStep.taste.index) unawaited(loadGenres());
  }

  /// The picker's chips and its first grid: "Trending worldwide" (the
  /// blended chart), "Top in ‹country›" when the chart lists the device's
  /// country, then the provider's genres, which load only when tapped.
  /// Safe to call early (the welcome step prefetches it) and more than once.
  Future<void> loadGenres() async {
    if (_genresLoaded) return;
    _genresLoaded = true;
    final repo = repository;
    if (!repo.isOnline) {
      // Demo: the local catalogue's artists.
      emit(state.copyWith(gridArtists: _artistsFromSongs(repo.tracks)));
      return;
    }
    final generation = ++_gridGeneration;
    emit(state.copyWith(gridLoading: true));
    final genresFuture = _loadGenreTiles();
    var chart = await _loadChart();
    if (isClosed) return;
    var chips = <MoodTile>[];
    var trending = const <SearchHit>[];
    if (chart != null) {
      trending = blendChartArtists(chart, markets: _markets);
      if (trending.isNotEmpty) {
        chips = [trendingChip, ...countryChip(chart, country)];
      }
    }
    if (trending.isEmpty) {
      chart = null;
      trending = await _searchArtists('popular artists worldwide');
      if (isClosed) return;
      if (trending.isNotEmpty) chips = [trendingChip];
    }
    _chart = chart;
    if (generation == _gridGeneration) {
      emit(state.copyWith(
          genres: chips,
          genre: chips.firstOrNull,
          gridLoading: false,
          gridArtists: _merge(state.pickedArtists, trending)));
    } else {
      emit(state.copyWith(genres: [...chips, ...state.genres]));
    }
    final genres = await genresFuture;
    if (isClosed) return;
    emit(state.copyWith(genres: [
      ...state.genres.where(_isChartChip),
      ...genres,
    ]));
    if (state.genres.isEmpty && state.gridArtists.isEmpty) {
      _genresLoaded = false;
    }
  }

  /// Global, then the listener's own country, then the other markets.
  List<String> get _markets {
    final own = RegExp(r'^[A-Z]{2}$').hasMatch(country) ? country : 'ZZ';
    return {chartMarkets.first, own, ...chartMarkets.skip(1)}.toList();
  }

  static bool _isChartChip(MoodTile tile) => tile.browseId.startsWith('chart:');

  /// "Top in ‹country›", when the chart lists [country] and has its own
  /// list for it (an unlisted country silently gets the Global one).
  static List<MoodTile> countryChip(ChartArtists chart, String country) {
    final name = chart.countries[country];
    final own = chart.markets[country];
    final global = chart.markets['ZZ'];
    if (country == 'ZZ' || name == null || name.isEmpty) return const [];
    if (own == null || own.isEmpty) return const [];
    if (global != null &&
        own.length == global.length &&
        Iterable.generate(own.length).every((i) => own[i].id == global[i].id)) {
      return const [];
    }
    return [MoodTile('Top in $name', 'chart:$country')];
  }

  /// Takes one artist from each market in turn, first market first, and
  /// drops repeats by id and by name.
  static List<SearchHit> blendChartArtists(ChartArtists chart,
      {List<String> markets = chartMarkets, int limit = trendingCount}) {
    final lists = [
      for (final code in markets)
        if (chart.markets[code]?.isNotEmpty == true) chart.markets[code]!,
    ];
    final ids = <String>{}, names = <String>{};
    final blended = <SearchHit>[];
    for (var i = 0; blended.length < limit; i++) {
      var any = false;
      for (final list in lists) {
        if (i >= list.length) continue;
        any = true;
        final hit = list[i];
        final name = hit.title.trim().toLowerCase();
        if (hit.id.isEmpty || name.isEmpty) continue;
        if (!ids.add(hit.id) || !names.add(name)) continue;
        blended.add(hit);
        if (blended.length >= limit) break;
      }
      if (!any) break;
    }
    return blended;
  }

  Future<ChartArtists?> _loadChart() async {
    final repo = repository;
    if (repo is! ChartArtistsRepository) return null;
    final prefs = await SharedPreferences.getInstance();
    final cached = _readChart(prefs.getString(chartCacheKey));
    if (cached != null) return cached;
    try {
      final chart = await (repo as ChartArtistsRepository)
          .chartArtists(_markets)
          .timeout(const Duration(seconds: 15));
      if (!chart.isEmpty) {
        await prefs.setString(chartCacheKey, jsonEncode(_chartJson(chart)));
      }
      return chart;
    } catch (_) {
      return null;
    }
  }

  ChartArtists? _readChart(String? text) {
    if (text == null) return null;
    try {
      final json = jsonDecode(text) as Map<String, Object?>;
      final at = DateTime.tryParse(json['at'] as String? ?? '');
      if (at == null || DateTime.now().difference(at) > chartCacheAge) {
        return null;
      }
      // A cache from another country lacks that country's market.
      final markets = (json['markets'] as Map?)?.cast<String, Object?>() ?? {};
      if (!_markets.every(markets.containsKey)) return null;
      return ChartArtists(
          markets: {
            for (final entry in markets.entries)
              entry.key: [
                for (final row in (entry.value as List? ?? const [])
                    .whereType<Map<Object?, Object?>>())
                  SearchHit(
                      kind: 'artist',
                      id: row['id'] as String? ?? '',
                      title: row['title'] as String? ?? '',
                      subtitle: row['subtitle'] as String? ?? '',
                      artworkUrl: row['artworkUrl'] as String?)
              ]
          },
          countries:
              (json['countries'] as Map?)?.cast<String, String>() ?? const {});
    } catch (_) {
      return null;
    }
  }

  static Map<String, Object?> _chartJson(ChartArtists chart) => {
        'at': DateTime.now().toIso8601String(),
        'markets': {
          for (final entry in chart.markets.entries)
            entry.key: [
              for (final hit in entry.value)
                {
                  'id': hit.id,
                  'title': hit.title,
                  'subtitle': hit.subtitle,
                  'artworkUrl': hit.artworkUrl,
                }
            ]
        },
        'countries': chart.countries,
      };

  Future<List<MoodTile>> _loadGenreTiles() async {
    final repo = repository;
    if (repo is! MoodsRepository) return const [];
    try {
      final groups = await (repo as MoodsRepository)
          .moodGroups()
          .timeout(const Duration(seconds: 15));
      final group = groups
              .where((g) => g.title.toLowerCase().contains('genre'))
              .firstOrNull ??
          groups.firstOrNull;
      return group?.tiles ?? const [];
    } catch (_) {
      return const [];
    }
  }

  Future<List<SearchHit>> _searchArtists(String query) async {
    final repo = repository;
    if (repo is! TypedMusicSearchRepository) return const [];
    try {
      final page = await (repo as TypedMusicSearchRepository)
          .searchItems(query, 'Artists')
          .timeout(const Duration(seconds: 15));
      return page.items
          .where((hit) => hit.kind == 'artist' && hit.id.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> selectGenre(MoodTile tile) async {
    final generation = ++_gridGeneration;
    // Picked artists stay at the front so switching genre never loses them.
    emit(state.copyWith(
        genre: tile, gridLoading: true, gridArtists: state.pickedArtists));
    final List<SearchHit> artists;
    if (tile == trendingChip) {
      artists = _chart != null
          ? blendChartArtists(_chart!, markets: _markets)
          : await _searchArtists('popular artists worldwide');
    } else if (_isChartChip(tile)) {
      artists = _chart?.markets[tile.browseId.substring(6)] ?? const [];
    } else {
      artists = await _genreArtists(tile);
    }
    if (isClosed || generation != _gridGeneration) return;
    emit(state.copyWith(
        gridLoading: false,
        gridArtists: _merge(state.pickedArtists, artists).take(24)));
  }

  /// A genre's artists with portraits: an Artists search for the genre,
  /// then the artists the genre page itself links to.
  Future<List<SearchHit>> _genreArtists(MoodTile tile) async {
    final searched = await _searchArtists('${tile.title} artists');
    if (searched.length >= 6) return searched;
    final repo = repository;
    if (repo is! MoodsRepository) return searched;
    try {
      final sections = await (repo as MoodsRepository)
          .moodSections(tile)
          .timeout(const Duration(seconds: 15));
      return _merge(searched, [
        for (final section in sections)
          for (final hit in section.artists)
            if (hit.id.isNotEmpty) hit,
      ]);
    } catch (_) {
      return searched;
    }
  }

  static List<SearchHit> _artistsFromSongs(Iterable<Song> songs) {
    final seen = <String>{};
    return [
      for (final song in songs)
        if (song.artist.trim().isNotEmpty &&
            seen.add(homeArtistKey(song)) &&
            (song.providerArtistId?.isNotEmpty == true || !song.isStream))
          SearchHit(
              kind: 'artist',
              id: song.providerArtistId?.isNotEmpty == true
                  ? song.providerArtistId!
                  : song.artistId,
              title: song.artist,
              song: song)
    ];
  }

  static List<SearchHit> _merge(
      Iterable<SearchHit> first, Iterable<SearchHit> rest) {
    final seen = <String>{};
    return [
      for (final hit in [...first, ...rest])
        if (seen.add(hit.title.trim().toLowerCase())) hit
    ];
  }

  /// Picks or unpicks an artist. Picking also brings in up to three of their
  /// related artists right after them in the grid.
  Future<void> toggleArtist(SearchHit artist) async {
    if (state.seeding) return;
    if (state.isPicked(artist)) {
      emit(state.copyWith(
          pickedArtists: state.pickedArtists.where((a) => a.id != artist.id),
          error: ''));
      return;
    }
    emit(state.copyWith(
        pickedArtists: [...state.pickedArtists, artist],
        withoutPicks: false,
        error: '',
        gridArtists: state.gridArtists.any((a) => a.id == artist.id)
            ? null
            : [artist, ...state.gridArtists]));
    final repo = repository;
    if (repo is! ProviderCollectionRepository) {
      _artistPages[artist.id] = [
        for (final song in repo.tracks)
          if (song.artist == artist.title) song
      ].take(3).toList();
      return;
    }
    try {
      final page = await (repo as ProviderCollectionRepository)
          .loadProviderCollection('artist', artist.id)
          .timeout(const Duration(seconds: 12));
      if (isClosed || page == null) return;
      _artistPages[artist.id] =
          page.tracks.where((t) => t.isStream).take(3).toList();
      final related = [
        for (final section in page.sections)
          if (RegExp('like|similar|fans', caseSensitive: false)
              .hasMatch(section.title))
            for (final hit in section.items)
              if (hit.id.isNotEmpty &&
                  (hit.kind.isEmpty || hit.kind.contains('artist')))
                hit
      ];
      final known = {
        for (final a in state.gridArtists) a.title.trim().toLowerCase()
      };
      final fresh = related
          .where((r) => !known.contains(r.title.trim().toLowerCase()))
          .take(3)
          .toList();
      if (fresh.isEmpty) return;
      final grid = [...state.gridArtists];
      final at = grid.indexWhere((a) => a.id == artist.id);
      grid.insertAll(at < 0 ? grid.length : at + 1, fresh);
      emit(state.copyWith(gridArtists: grid));
    } catch (_) {
      // Related artists are a bonus; the pick itself already counts.
    }
  }

  void searchSongs(String value, {bool immediately = false}) {
    if (state.seeding) return;
    _debounce?.cancel();
    final generation = ++_generation;
    final query = value.trim();
    emit(state.copyWith(
        query: value,
        results: [],
        artistResults: [],
        error: '',
        searching: query.length >= 2,
        searched: false));
    if (query.length < 2) return;
    if (immediately) {
      unawaited(_search(query, generation));
    } else {
      _debounce = Timer(
          const Duration(milliseconds: 350), () => _search(query, generation));
    }
  }

  Future<void> _search(String query, int generation) async {
    final repo = repository;
    final artistsFuture = repo is TypedMusicSearchRepository
        ? (repo as TypedMusicSearchRepository)
            .searchItems(query, 'Artists')
            .then((page) => page.items
                .where((hit) => hit.kind == 'artist' && hit.id.isNotEmpty)
                .take(6)
                .toList())
            .catchError((Object _) => <SearchHit>[])
        : Future.value(<SearchHit>[]);
    try {
      final results = await (repo is CategorizedMusicSearchRepository
              ? (repo as CategorizedMusicSearchRepository)
                  .searchCategory(query, 'Songs')
              : repo.search(query))
          .timeout(const Duration(seconds: 20));
      var artists = await artistsFuture.timeout(const Duration(seconds: 20),
          onTimeout: () => const <SearchHit>[]);
      if (isClosed || generation != _generation) return;
      final songs = <String, Song>{};
      for (final song in results) {
        if (song.id.trim().isEmpty ||
            song.title.trim().isEmpty ||
            repo.isOnline && !song.isStream) continue;
        songs.putIfAbsent(song.videoId ?? song.id, () => song);
      }
      if (!repo.isOnline)
        artists = _artistsFromSongs(songs.values).take(4).toList();
      emit(state.copyWith(
          results: songs.values.take(12),
          artistResults: artists,
          searching: false,
          searched: true));
    } catch (_) {
      if (!isClosed && generation == _generation) {
        emit(state.copyWith(
            searching: false,
            searched: true,
            error:
                'Could not search for songs. Check your connection and try again.'));
      }
    }
  }

  /// Picks or unpicks a song from the search results.
  void selectSong(Song song) {
    if (state.seeding) return;
    final picked = state.pickedSongs.any((s) => s.id == song.id);
    if (!picked && !state.results.contains(song)) return;
    _debounce?.cancel();
    _generation++;
    emit(state.copyWith(
        pickedSongs: picked
            ? state.pickedSongs.where((s) => s.id != song.id)
            : [...state.pickedSongs, song],
        withoutPicks: false,
        searching: false,
        error: ''));
  }

  void setFollow(bool value) => emit(state.copyWith(follow: value));

  /// Offline or failed: go on without a starting taste.
  Future<void> continueWithoutPicks() async {
    if (state.seeding) return;
    emit(state.copyWith(withoutPicks: true, error: ''));
    await finish();
  }

  /// A backup was restored, or a playlist imported: its songs become the
  /// starting taste and Home is built from them.
  Future<void> useRestoredTaste(List<Song> songs, {int limit = 5}) async {
    if (state.seeding) return;
    emit(state.copyWith(
        pickedSongs: songs.take(limit),
        withoutPicks: songs.isEmpty,
        error: ''));
    await finish();
  }

  Future<void> finish() async {
    if (state.seeding) return;
    if (!state.canContinueTaste) {
      emit(state.copyWith(
          page: IntroStep.taste.index,
          error: 'Pick at least one artist or song to continue.'));
      return;
    }
    emit(state.copyWith(seeding: true, buildStep: 0, error: ''));
    try {
      final selection = TasteSelection(
          songs: state.pickedSongs,
          artists: state.pickedArtists,
          artistSongs: Map.unmodifiable(_artistPages),
          follow: state.follow);
      if (!selection.isEmpty) {
        // Home fills in as results arrive; never hold the listener longer.
        await (seedTaste?.call(selection, (step) {
                  if (!isClosed && step > state.buildStep) {
                    emit(state.copyWith(buildStep: step));
                  }
                }) ??
                Future<void>.value())
            .timeout(const Duration(seconds: 10), onTimeout: () {});
      }
      if (isClosed) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('intro_version', version);
      await prefs.setBool('welcomed', true);
      // A first install has just seen everything "What's new" would say.
      await prefs.setInt('whats_new_version', whatsNewVersion);
      onFinished?.call();
      if (!isClosed) {
        emit(state.copyWith(
            seeding: false, complete: true, buildStep: 3, whatsNew: false));
      }
    } catch (_) {
      if (!isClosed) {
        emit(state.copyWith(
            seeding: false,
            error: 'Could not finish setting up your home. Please try again.'));
      }
    }
  }

  /// "What's new" was shown; remember it.
  Future<void> dismissWhatsNew() async {
    emit(state.copyWith(whatsNew: false));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('whats_new_version', whatsNewVersion);
  }

  /// Runs onboarding again from Settings. Existing picks are kept selected.
  void replay(
      {List<Song> songs = const [], List<SearchHit> artists = const []}) {
    if (state.seeding) return;
    _debounce?.cancel();
    _generation++;
    _genresLoaded = false;
    emit(
        IntroState(loading: false, pickedSongs: songs, pickedArtists: artists));
  }

  @override
  Future<void> close() {
    _debounce?.cancel();
    _generation++;
    _gridGeneration++;
    return super.close();
  }
}

typedef IntroCubit = IntroViewModel;
