part of '../main.dart';

@immutable
class CatalogState {
  CatalogState(
      {List<Song> tracks = const [],
      this.loading = false,
      this.error = '',
      this.query = ''})
      : tracks = List.unmodifiable(tracks);
  final List<Song> tracks;
  final bool loading;
  final String error;
  final String query;
}

class CatalogCubit extends Cubit<CatalogState> {
  CatalogCubit(this.repository)
      : super(CatalogState(tracks: repository.tracks));
  final MusicRepository repository;
  int _generation = 0;
  void register(Iterable<Song> tracks) {
    final all = {for (final song in state.tracks) song.id: song};
    for (final song in tracks) all[song.id] = song;
    emit(CatalogState(
        tracks: all.values.toList(),
        loading: state.loading,
        error: state.error,
        query: state.query));
  }

  Song? lookup(String id) {
    for (final song in state.tracks) {
      if (song.id == id) return song;
    }
    for (final song in songs) {
      if (song.id == id) return song;
    }
    return null;
  }

  Future<void> discover(
      {String query = 'new music discoveries official audio'}) async {
    final generation = ++_generation;
    final cleanedQuery = query.trim().isEmpty
        ? 'new music discoveries official audio'
        : query.trim();
    emit(
        CatalogState(tracks: state.tracks, loading: true, query: cleanedQuery));
    try {
      final result = repository.isOnline
          ? await repository
              .search(cleanedQuery)
              .timeout(const Duration(seconds: 25))
          : repository.tracks;
      if (isClosed || generation != _generation) return;
      register(result);
      emit(CatalogState(tracks: state.tracks, query: cleanedQuery));
    } catch (_) {
      if (!isClosed && generation == _generation)
        emit(CatalogState(
            tracks: state.tracks,
            query: cleanedQuery,
            error:
                'Could not load music. Check your connection and try again.'));
    }
  }

  @override
  Future<void> close() {
    _generation++;
    return super.close();
  }
}
