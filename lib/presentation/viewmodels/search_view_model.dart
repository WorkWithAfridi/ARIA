part of '../../app/app.dart';

@immutable
class SearchState {
  SearchState(
      {this.query = '',
      this.category = 'All',
      List<String> history = const [],
      List<Song> results = const [],
      List<SearchHit> items = const [],
      List<String> suggestions = const [],
      List<Song> related = const [],
      this.submitted = false,
      this.nextPageToken,
      this.loadingMore = false,
      this.loading = false,
      this.error = ''})
      : history = List.unmodifiable(history),
        results = List.unmodifiable(results),
        items = List.unmodifiable(items),
        suggestions = List.unmodifiable(suggestions),
        related = List.unmodifiable(related);
  final String query, category, error;
  final String? nextPageToken;
  final List<String> history;
  final List<Song> results;
  final List<SearchHit> items;
  final List<String> suggestions;
  final List<Song> related;
  final bool loading, submitted, loadingMore;
  SearchState copyWith(
          {String? query,
          String? category,
          List<String>? history,
          List<Song>? results,
          List<SearchHit>? items,
          List<String>? suggestions,
          List<Song>? related,
          bool? loading,
          bool? submitted,
          String? nextPageToken,
          bool clearNextPageToken = false,
          bool? loadingMore,
          String? error}) =>
      SearchState(
          query: query ?? this.query,
          category: category ?? this.category,
          history: history ?? this.history,
          results: results ?? this.results,
          items: items ?? this.items,
          suggestions: suggestions ?? this.suggestions,
          related: related ?? this.related,
          loading: loading ?? this.loading,
          submitted: submitted ?? this.submitted,
          nextPageToken:
              clearNextPageToken ? null : nextPageToken ?? this.nextPageToken,
          loadingMore: loadingMore ?? this.loadingMore,
          error: error ?? this.error);
}

class SearchViewModel extends Cubit<SearchState> {
  SearchViewModel(
      {this.repository = const MockMusicRepository(),
      this.register,
      this.canSearch})
      : super(SearchState(results: repository.tracks));
  final MusicRepository repository;
  final void Function(Iterable<Song>)? register;
  final bool Function()? canSearch;
  Timer? _debounce;
  int _generation = 0;
  void query(String value) {
    _debounce?.cancel();
    final generation = ++_generation;
    emit(state.copyWith(
        query: value,
        results: [],
        items: [],
        clearNextPageToken: true,
        suggestions: [],
        related: [],
        submitted: false,
        error: '',
        loading: value.trim().length >= 2 &&
            repository is TypedMusicSearchRepository));
    if (value.trim().isEmpty) {
      emit(state.copyWith(results: repository.tracks, loading: false));
      return;
    }
    if (value.trim().length >= 2 && repository is TypedMusicSearchRepository) {
      _debounce = Timer(const Duration(milliseconds: 300),
          () => _loadSuggestions(value.trim(), generation));
    }
  }

  Future<void> _loadSuggestions(String value, int generation) async {
    try {
      final data = await (repository as TypedMusicSearchRepository)
          .searchSuggestions(value)
          .timeout(const Duration(seconds: 15));
      if (isClosed || generation != _generation || state.query.trim() != value)
        return;
      register?.call(data.tracks);
      emit(state.copyWith(
          suggestions: data.queries, related: data.tracks, loading: false));
    } catch (_) {
      if (!isClosed && generation == _generation) {
        emit(state.copyWith(loading: false));
      }
    }
  }

  Future<void> submit(String value) async {
    _debounce?.cancel();
    remember(value);
    final generation = ++_generation;
    emit(state.copyWith(
        query: value,
        submitted: true,
        suggestions: [],
        related: [],
        results: [],
        items: [],
        clearNextPageToken: true,
        loading: true,
        error: ''));
    await _run(value, generation);
  }

  Future<void> retry() => submit(state.query);
  Future<void> _run(String value, int generation) async {
    if (value.trim().isEmpty) {
      if (!isClosed && generation == _generation)
        emit(state.copyWith(results: repository.tracks, loading: false));
      return;
    }
    try {
      final page = canSearch?.call() == false
          ? SearchItemsPage(
              items: repository.tracks
                  .where((s) => '${s.title} ${s.artist}'
                      .toLowerCase()
                      .contains(value.toLowerCase()))
                  .map((song) => SearchHit(
                      kind: 'song',
                      id: song.id,
                      title: song.title,
                      subtitle: song.artist,
                      artworkUrl: song.artworkUrl,
                      song: song))
                  .toList())
          : await (repository is TypedMusicSearchRepository
                  ? (repository as TypedMusicSearchRepository)
                      .searchItems(value.trim(), state.category)
                  : repository is CategorizedMusicSearchRepository
                      ? (repository as CategorizedMusicSearchRepository)
                          .searchCategory(value.trim(), state.category)
                          .then((songs) => songs
                              .map((song) => SearchHit(
                                  kind: 'song',
                                  id: song.id,
                                  title: song.title,
                                  subtitle: song.artist,
                                  artworkUrl: song.artworkUrl,
                                  song: song))
                              .toList())
                          .then((items) => SearchItemsPage(items: items))
                      : repository
                          .search(value.trim())
                          .then((songs) => songs
                              .map((song) => SearchHit(
                                  kind: 'song',
                                  id: song.id,
                                  title: song.title,
                                  subtitle: song.artist,
                                  artworkUrl: song.artworkUrl,
                                  song: song))
                              .toList())
                          .then((items) => SearchItemsPage(items: items)))
              .timeout(const Duration(seconds: 25));
      if (isClosed || generation != _generation) return;
      final result = page.items;
      final songs = result.map((hit) => hit.song).whereType<Song>().toList();
      register?.call(songs);
      emit(state.copyWith(
          results: songs,
          items: result,
          nextPageToken: page.nextPageToken,
          loadingMore: false,
          loading: false,
          error: ''));
    } catch (_) {
      if (!isClosed && generation == _generation)
        emit(state.copyWith(
            results: [],
            loading: false,
            error:
                'Search is unavailable. Check your connection and try again.'));
    }
  }

  void category(String value) {
    if (value == state.category) return;
    _debounce?.cancel();
    emit(state.copyWith(
        category: value,
        submitted: state.query.trim().isNotEmpty,
        results: [],
        items: [],
        clearNextPageToken: true,
        loading: state.query.trim().isNotEmpty));
    if (state.query.trim().isNotEmpty) {
      final generation = ++_generation;
      unawaited(_run(state.query, generation));
    }
  }

  Future<void> loadMore() async {
    final token = state.nextPageToken;
    if (token == null ||
        state.loadingMore ||
        repository is! TypedMusicSearchRepository) return;
    final generation = _generation;
    emit(state.copyWith(loadingMore: true));
    try {
      final page = await (repository as TypedMusicSearchRepository)
          .searchMore(token)
          .timeout(const Duration(seconds: 25));
      if (isClosed || generation != _generation || state.nextPageToken != token)
        return;
      final all = <String, SearchHit>{
        for (final item in state.items) '${item.kind}:${item.id}': item,
        for (final item in page.items) '${item.kind}:${item.id}': item,
      }.values.toList();
      final songs = all.map((hit) => hit.song).whereType<Song>().toList();
      register?.call(songs);
      emit(state.copyWith(
          items: all,
          results: songs,
          nextPageToken: page.nextPageToken,
          clearNextPageToken: page.nextPageToken == null,
          loadingMore: false));
    } catch (_) {
      if (!isClosed && generation == _generation) {
        emit(state.copyWith(loadingMore: false));
      }
    }
  }

  void remember(String text) {
    final value = text.trim();
    if (value.isEmpty) return;
    emit(state.copyWith(
        history: [
      value,
      ...state.history.where((x) => x.toLowerCase() != value.toLowerCase())
    ].take(12).toList()));
  }

  void clearHistory() => emit(state.copyWith(history: []));
  void removeRecent(String value) => emit(
      state.copyWith(history: state.history.where((x) => x != value).toList()));
  void restore(Map<String, dynamic> data) => emit(state.copyWith(
      history:
          data['recent'] == null ? null : List<String>.from(data['recent'])));
  @override
  Future<void> close() {
    _generation++;
    _debounce?.cancel();
    return super.close();
  }
}

typedef SearchCubit = SearchViewModel;
