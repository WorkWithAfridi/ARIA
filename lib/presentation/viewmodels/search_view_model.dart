part of '../../app/app.dart';

@immutable
class SearchState {
  SearchState(
      {this.query = '',
      this.category = 'Songs',
      List<String> history = const [],
      List<Song> results = const [],
      this.loading = false,
      this.error = ''})
      : history = List.unmodifiable(history),
        results = List.unmodifiable(results);
  final String query, category, error;
  final List<String> history;
  final List<Song> results;
  final bool loading;
  SearchState copyWith(
          {String? query,
          String? category,
          List<String>? history,
          List<Song>? results,
          bool? loading,
          String? error}) =>
      SearchState(
          query: query ?? this.query,
          category: category ?? this.category,
          history: history ?? this.history,
          results: results ?? this.results,
          loading: loading ?? this.loading,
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
        error: '',
        loading: value.trim().isNotEmpty && repository.isOnline));
    if (value.trim().isEmpty) {
      emit(state.copyWith(results: repository.tracks, loading: false));
      return;
    }
    if (repository.isOnline) {
      _debounce = Timer(
          const Duration(milliseconds: 350), () => _run(value, generation));
    } else {
      unawaited(_run(value, generation));
    }
  }

  Future<void> submit(String value) async {
    _debounce?.cancel();
    remember(value);
    final generation = ++_generation;
    emit(state.copyWith(query: value, loading: true, error: ''));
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
      final result = canSearch?.call() == false
          ? repository.tracks
              .where((s) => '${s.title} ${s.artist}'
                  .toLowerCase()
                  .contains(value.toLowerCase()))
              .toList()
          : await repository
              .search(value.trim())
              .timeout(const Duration(seconds: 25));
      if (isClosed || generation != _generation) return;
      register?.call(result);
      emit(state.copyWith(results: result, loading: false, error: ''));
    } catch (_) {
      if (!isClosed && generation == _generation)
        emit(state.copyWith(
            results: [],
            loading: false,
            error:
                'Search is unavailable. Check your connection and try again.'));
    }
  }

  void category(String value) => emit(state.copyWith(category: value));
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
