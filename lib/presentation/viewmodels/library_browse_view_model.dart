part of '../../app/app.dart';

enum LibraryFilter { all, playlists, albums, artists }

@immutable
class LibraryBrowseState {
  const LibraryBrowseState(
      {this.filter = LibraryFilter.all,
      this.query = '',
      this.sortByTitle = false});
  final LibraryFilter filter;
  final String query;
  final bool sortByTitle;
}

class LibraryBrowseViewModel extends Cubit<LibraryBrowseState> {
  LibraryBrowseViewModel() : super(const LibraryBrowseState());
  void filter(LibraryFilter value) => emit(LibraryBrowseState(
      filter: value, query: state.query, sortByTitle: state.sortByTitle));
  void query(String value) => emit(LibraryBrowseState(
      filter: state.filter, query: value, sortByTitle: state.sortByTitle));
  void toggleSort() => emit(LibraryBrowseState(
      filter: state.filter,
      query: state.query,
      sortByTitle: !state.sortByTitle));
  List<CollectionPreview> visible(Iterable<CollectionPreview> items) {
    final query = state.query.trim().toLowerCase();
    final kind = switch (state.filter) {
      LibraryFilter.all => null,
      LibraryFilter.playlists => 'Playlist',
      LibraryFilter.albums => 'Album',
      LibraryFilter.artists => 'Artist',
    };
    final result = items
        .where((item) =>
            (kind == null || item.kind == kind) &&
            (query.isEmpty ||
                '${item.title} ${item.hint}'.toLowerCase().contains(query)))
        .toList();
    if (state.sortByTitle)
      result.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return result;
  }
}
