part of '../../app/app.dart';

@immutable
class CatalogState {
  CatalogState(
      {List<Song> tracks = const [],
      List<DiscoverySection> sections = const [],
      this.loading = false,
      this.error = '',
      this.query = ''})
      : tracks = List.unmodifiable(tracks),
        sections = List.unmodifiable(sections);
  final List<Song> tracks;
  final List<DiscoverySection> sections;
  final bool loading;
  final String error;
  final String query;
}

class CatalogViewModel extends Cubit<CatalogState> {
  CatalogViewModel(this.repository)
      : super(CatalogState(tracks: repository.tracks));
  final MusicRepository repository;
  int _generation = 0;
  void register(Iterable<Song> tracks) {
    final all = {for (final song in state.tracks) song.id: song};
    for (final song in tracks) all[song.id] = song;
    emit(CatalogState(
        tracks: all.values.toList(),
        sections: state.sections,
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
      {String query = 'new music discoveries official audio',
      bool personalized = false}) async {
    final generation = ++_generation;
    final cleanedQuery = query.trim().isEmpty
        ? 'new music discoveries official audio'
        : query.trim();
    emit(CatalogState(
        tracks: state.tracks,
        sections: state.sections,
        loading: true,
        query: cleanedQuery));
    try {
      final sections = repository is HomeDiscoveryRepository
          ? await (repository as HomeDiscoveryRepository)
              .homeSections(query: cleanedQuery, personalized: personalized)
              .timeout(const Duration(seconds: 35))
          : <DiscoverySection>[];
      final result = sections.isNotEmpty
          ? sections.expand((section) => section.tracks).toList()
          : repository.isOnline
              ? await repository
                  .search(cleanedQuery)
                  .timeout(const Duration(seconds: 25))
              : repository.tracks;
      if (isClosed || generation != _generation) return;
      register(result);
      emit(CatalogState(
          tracks: state.tracks, sections: sections, query: cleanedQuery));
    } catch (_) {
      if (!isClosed && generation == _generation)
        emit(CatalogState(
            tracks: state.tracks,
            sections: state.sections,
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

typedef CatalogCubit = CatalogViewModel;
