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
enum IntroStep { welcome, tour, taste, setup }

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

  /// 0 welcome, 1 tour, 2 taste, 3 setup (see [IntroStep]).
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

/// The first-run flow: welcome, a feature tour, a taste picker (artists and
/// songs), setup, then building Home. Also decides when existing listeners
/// see "What's new".
class IntroViewModel extends Cubit<IntroState> {
  IntroViewModel(
      {this.repository = const MockMusicRepository(),
      this.seedTaste,
      this.onFinished})
      : super(IntroState());
  final MusicRepository repository;

  /// Seeds Home and Explore; reports progress through the callback (0–2).
  final Future<void> Function(
      TasteSelection selection, void Function(int step) progress)? seedTaste;

  /// Runs once onboarding completes (the session arms the Explore hint).
  final void Function()? onFinished;

  static const version = 4;

  /// Bump when there is something new to tell existing listeners.
  static const whatsNewVersion = 1;
  static const pages = 4;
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
    // The taste step needs a pick (or an explicit "without picks") first.
    if (next > IntroStep.taste.index &&
        state.page <= IntroStep.taste.index &&
        !state.canContinueTaste) {
      emit(state.copyWith(
          page: IntroStep.taste.index,
          error: 'Pick at least one artist or song to continue.'));
      return;
    }
    emit(state.copyWith(page: next, error: ''));
    if (next == IntroStep.taste.index) unawaited(loadGenres());
  }

  /// Genre chips and the first genre's artists for the picker grid.
  Future<void> loadGenres() async {
    if (_genresLoaded) return;
    _genresLoaded = true;
    final repo = repository;
    if (!repo.isOnline) {
      // Demo: the local catalogue's artists.
      emit(state.copyWith(gridArtists: _artistsFromSongs(repo.tracks)));
      return;
    }
    if (repo is! MoodsRepository) return;
    emit(state.copyWith(gridLoading: true));
    try {
      final groups = await (repo as MoodsRepository)
          .moodGroups()
          .timeout(const Duration(seconds: 15));
      if (isClosed) return;
      final group = groups
              .where((g) => g.title.toLowerCase().contains('genre'))
              .firstOrNull ??
          groups.firstOrNull;
      final tiles = group?.tiles ?? const <MoodTile>[];
      emit(state.copyWith(genres: tiles, gridLoading: tiles.isNotEmpty));
      if (tiles.isNotEmpty) await selectGenre(tiles.first);
    } catch (_) {
      _genresLoaded = false;
      if (!isClosed) emit(state.copyWith(gridLoading: false));
    }
  }

  Future<void> selectGenre(MoodTile tile) async {
    final repo = repository;
    if (repo is! MoodsRepository) return;
    final generation = ++_gridGeneration;
    // Picked artists stay at the front so switching genre never loses them.
    emit(state.copyWith(
        genre: tile, gridLoading: true, gridArtists: state.pickedArtists));
    try {
      final sections = await (repo as MoodsRepository)
          .moodSections(tile)
          .timeout(const Duration(seconds: 15));
      if (isClosed || generation != _gridGeneration) return;
      final artists = <SearchHit>[
        for (final section in sections)
          for (final hit in section.artists)
            if (hit.id.isNotEmpty) hit,
        ..._artistsFromSongs(sections.expand((s) => s.tracks)),
      ];
      emit(state.copyWith(
          gridLoading: false,
          gridArtists: _merge(state.pickedArtists, artists).take(24)));
    } catch (_) {
      if (!isClosed && generation == _gridGeneration) {
        emit(state.copyWith(gridLoading: false));
      }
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
  void continueWithoutPicks() {
    if (state.seeding) return;
    emit(state.copyWith(withoutPicks: true, error: ''));
    selectPage(IntroStep.setup.index);
  }

  /// A backup was restored: its likes become the starting taste.
  void useRestoredTaste(List<Song> songs) {
    if (state.seeding) return;
    emit(state.copyWith(
        pickedSongs: songs.take(5), withoutPicks: songs.isEmpty, error: ''));
    selectPage(IntroStep.setup.index);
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
            .timeout(const Duration(seconds: 20), onTimeout: () {});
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
