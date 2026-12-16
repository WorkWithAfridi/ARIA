part of '../main.dart';

@immutable
class SearchState {
  final String query;
  final String category;
  final List<String> history;
  SearchState({String? query, String? category, List<String>? history})
      : query = query ?? '',
        category = category ?? 'Songs',
        history = List.unmodifiable(history ?? const []);
  SearchState copyWith(
          {String? query, String? category, List<String>? history}) =>
      SearchState(
          query: query ?? this.query,
          category: category ?? this.category,
          history: history ?? this.history);
}

class SearchCubit extends Cubit<SearchState> {
  SearchCubit() : super(SearchState());
  void query(String value) => emit(state.copyWith(query: value));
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
}
