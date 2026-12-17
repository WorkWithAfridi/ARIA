part of '../../app/app.dart';

@immutable
class IntroState {
  IntroState(
      {this.loading = true,
      this.complete = false,
      this.page = 0,
      this.query = '',
      Iterable<Song> results = const [],
      this.selected,
      this.searching = false,
      this.seeding = false,
      this.searched = false,
      this.error = ''})
      : results = List.unmodifiable(results);
  final bool loading, complete, searching, seeding, searched;
  final int page;
  final String query, error;
  final List<Song> results;
  final Song? selected;
  IntroState copyWith(
          {bool? loading,
          bool? complete,
          int? page,
          String? query,
          Iterable<Song>? results,
          Song? selected,
          bool clearSelected = false,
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
          selected: clearSelected ? null : selected ?? this.selected,
          searching: searching ?? this.searching,
          seeding: seeding ?? this.seeding,
          searched: searched ?? this.searched,
          error: error ?? this.error);
}

class IntroViewModel extends Cubit<IntroState> {
  IntroViewModel({this.repository = const MockMusicRepository(), this.seedHome})
      : super(IntroState());
  final MusicRepository repository;
  final Future<void> Function(Song)? seedHome;
  static const version = 3;
  static bool wasCompleted(SharedPreferences prefs) =>
      (prefs.getInt('intro_version') ?? 0) >= 2 ||
      prefs.getBool('welcomed') == true;
  Timer? _debounce;
  int _generation = 0;

  Future<void> initialize(Future<void> ready) async {
    await Future.wait(
        [ready, Future<void>.delayed(const Duration(milliseconds: 450))]);
    final prefs = await SharedPreferences.getInstance();
    if (!isClosed)
      emit(IntroState(loading: false, complete: wasCompleted(prefs)));
  }

  void selectPage(int page) {
    if (!state.seeding) emit(state.copyWith(page: page.clamp(0, 3)));
  }

  void searchSongs(String value, {bool immediately = false}) {
    if (state.seeding) return;
    _debounce?.cancel();
    final generation = ++_generation;
    final query = value.trim();
    emit(state.copyWith(
        query: value,
        clearSelected: true,
        results: [],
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
    try {
      final results = await (repository is CategorizedMusicSearchRepository
              ? (repository as CategorizedMusicSearchRepository)
                  .searchCategory(query, 'Songs')
              : repository.search(query))
          .timeout(const Duration(seconds: 20));
      if (isClosed || generation != _generation) return;
      final songs = <String, Song>{};
      for (final song in results) {
        if (song.id.trim().isEmpty ||
            song.title.trim().isEmpty ||
            repository.isOnline && !song.isStream) continue;
        songs.putIfAbsent(song.videoId ?? song.id, () => song);
      }
      emit(state.copyWith(
          results: songs.values.take(12), searching: false, searched: true));
    } catch (_) {
      if (!isClosed && generation == _generation)
        emit(state.copyWith(
            searching: false,
            searched: true,
            error:
                'Could not search for songs. Check your connection and try again.'));
    }
  }

  void selectSong(Song song) {
    if (state.seeding || !state.results.contains(song)) return;
    _debounce?.cancel();
    _generation++;
    emit(state.copyWith(selected: song, searching: false, error: ''));
  }

  Future<void> finish() async {
    if (state.seeding) return;
    final song = state.selected;
    if (song == null) {
      emit(state.copyWith(
          page: 3, error: 'Choose a song to shape your first home.'));
      return;
    }
    emit(state.copyWith(seeding: true, error: ''));
    try {
      await seedHome?.call(song);
      if (isClosed) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('intro_version', version);
      await prefs.setBool('welcomed', true);
      if (!isClosed) emit(state.copyWith(seeding: false, complete: true));
    } catch (_) {
      if (!isClosed)
        emit(state.copyWith(
            seeding: false,
            error: 'Could not finish setting up your home. Please try again.'));
    }
  }

  void replay() {
    if (state.seeding) return;
    _debounce?.cancel();
    _generation++;
    emit(IntroState(loading: false));
  }

  @override
  Future<void> close() {
    _debounce?.cancel();
    _generation++;
    return super.close();
  }
}

typedef IntroCubit = IntroViewModel;
