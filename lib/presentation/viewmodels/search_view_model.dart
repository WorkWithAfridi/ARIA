import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';

import '../../domain/domain.dart';

@immutable
class SearchState {
  SearchState(
      {this.query = '',
      this.category = 'All',
      List<String> history = const [],
      List<SearchHit> recentItems = const [],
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
        recentItems = List.unmodifiable(recentItems),
        results = List.unmodifiable(results),
        items = List.unmodifiable(items),
        suggestions = List.unmodifiable(suggestions),
        related = List.unmodifiable(related);
  final String query, category, error;
  final String? nextPageToken;
  final List<String> history;

  /// Results the listener opened or played, newest first.
  final List<SearchHit> recentItems;
  final List<Song> results;
  final List<SearchHit> items;
  final List<String> suggestions;
  final List<Song> related;
  final bool loading, submitted, loadingMore;
  SearchState copyWith(
          {String? query,
          String? category,
          List<String>? history,
          List<SearchHit>? recentItems,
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
          recentItems: recentItems ?? this.recentItems,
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
      {required this.repository,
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
        loadingMore: false,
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
        loadingMore: false,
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
      var page = canSearch?.call() == false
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
      // Fill short provider pages, preserving the cursor for continued browsing.
      var attempts = 0;
      final seenTokens = <String>{};
      while (page.items.length < 30 &&
          page.nextPageToken != null &&
          repository is TypedMusicSearchRepository &&
          canSearch?.call() != false &&
          attempts++ < 3 &&
          seenTokens.add(page.nextPageToken!)) {
        try {
          final more = await (repository as TypedMusicSearchRepository)
              .searchMore(page.nextPageToken!)
              .timeout(const Duration(seconds: 15));
          if (isClosed || generation != _generation) return;
          page = SearchItemsPage(
              items: {
                for (final hit in [...page.items, ...more.items])
                  '${hit.kind}:${hit.id}': hit,
              }.values.toList(),
              nextPageToken: more.nextPageToken);
        } catch (_) {
          break;
        }
      }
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
        loadingMore: false,
        error: '',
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
    emit(state.copyWith(loadingMore: true, error: ''));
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
          clearNextPageToken:
              page.nextPageToken == null || page.nextPageToken == token,
          loadingMore: false));
    } catch (_) {
      if (!isClosed && generation == _generation) {
        emit(state.copyWith(
            loadingMore: false,
            error: 'Could not load more results. Try again.'));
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

  void clearHistory() =>
      emit(state.copyWith(history: [], recentItems: const []));

  static const maxRecentItems = 12;
  static String _hitKey(SearchHit hit) => '${hit.kind}:${hit.id}';

  /// Remembers an opened or played result. Opening a result is not a play and
  /// never feeds taste; it only makes the item one tap away next time.
  void rememberItem(SearchHit hit) {
    if (hit.id.trim().isEmpty || hit.title.trim().isEmpty) return;
    final key = _hitKey(hit);
    if (state.recentItems.isNotEmpty && _hitKey(state.recentItems.first) == key) {
      return;
    }
    emit(state.copyWith(
        recentItems: [
      hit,
      ...state.recentItems.where((item) => _hitKey(item) != key)
    ].take(maxRecentItems).toList()));
  }

  void removeRecentItem(SearchHit hit) => emit(state.copyWith(
      recentItems: state.recentItems
          .where((item) => _hitKey(item) != _hitKey(hit))
          .toList()));

  static Map<String, Object?> hitToJson(SearchHit hit) => {
        'kind': hit.kind,
        'id': hit.id,
        'title': hit.title,
        'subtitle': hit.subtitle,
        'artworkUrl': hit.artworkUrl,
      };
  void removeRecent(String value) => emit(
      state.copyWith(history: state.history.where((x) => x != value).toList()));
  void restore(Map<String, dynamic> data, {Song? Function(String id)? lookup}) {
    final items = <SearchHit>[];
    final stored = data['recentItems'];
    if (stored is List) {
      for (final row in stored.whereType<Map>()) {
        final hit = SearchHit.fromMap(Map<Object?, Object?>.from(row));
        if (hit.id.trim().isEmpty || hit.title.trim().isEmpty) continue;
        if (hit.kind == 'song') {
          final song = lookup?.call(hit.id);
          if (song == null) continue;
          items.add(SearchHit(
              kind: 'song',
              id: song.id,
              title: song.title,
              subtitle: song.artist,
              artworkUrl: song.artworkUrl,
              song: song));
        } else {
          items.add(hit);
        }
      }
    }
    emit(state.copyWith(
        history:
            data['recent'] == null ? null : List<String>.from(data['recent']),
        recentItems: items.take(maxRecentItems).toList()));
  }
  @override
  Future<void> close() {
    _generation++;
    _debounce?.cancel();
    return super.close();
  }
}

typedef SearchCubit = SearchViewModel;
