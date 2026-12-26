import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';

import '../../domain/domain.dart';

bool _isRegionalHomeShelf(String title) =>
    RegExp(r'\bindian\s+music\b', caseSensitive: false).hasMatch(title);

@immutable
class CatalogState {
  CatalogState(
      {List<Song> tracks = const [],
      List<DiscoverySection> sections = const [],
      List<SearchHit> discoveryItems = const [],
      this.loading = false,
      this.error = '',
      this.query = ''})
      : tracks = List.unmodifiable(tracks),
        sections = List.unmodifiable(sections),
        discoveryItems = List.unmodifiable(discoveryItems);
  final List<Song> tracks;
  final List<DiscoverySection> sections;
  final List<SearchHit> discoveryItems;
  final bool loading;
  final String error;
  final String query;
}

class CatalogViewModel extends Cubit<CatalogState> {
  CatalogViewModel(this.repository)
      : super(CatalogState(tracks: repository.tracks));
  final MusicRepository repository;
  int _generation = 0;
  int _itemsGeneration = 0;

  void resetHome() {
    _generation++;
    _itemsGeneration++;
    emit(CatalogState(tracks: state.tracks));
  }

  void restoreDiscoveryItems(Iterable<SearchHit> items) {
    final valid = items
        .where((item) =>
            const ['artist', 'album', 'playlist'].contains(item.kind) &&
            item.id.trim().isNotEmpty &&
            item.title.trim().isNotEmpty)
        .take(24)
        .toList();
    if (valid.isEmpty) return;
    emit(CatalogState(
        tracks: state.tracks,
        sections: state.sections,
        discoveryItems: valid,
        loading: state.loading,
        error: state.error,
        query: state.query));
  }

  /// Optional typed discovery stays separate from the user's search session.
  Future<void> discoverItems(String query) async {
    if (repository is! TypedMusicSearchRepository) return;
    final generation = ++_itemsGeneration;
    const categories = {
      'Artists': 'artist',
      'Albums': 'album',
      'Playlists': 'playlist'
    };
    final results = await Future.wait(categories.entries.map((category) async {
      try {
        final page = await (repository as TypedMusicSearchRepository)
            .searchItems(query, category.key)
            .timeout(const Duration(seconds: 15));
        return page.items
            .where((item) =>
                item.kind == category.value &&
                item.id.trim().isNotEmpty &&
                item.title.trim().isNotEmpty)
            .take(8)
            .toList();
      } catch (_) {
        return const <SearchHit>[];
      }
    }));
    if (isClosed || generation != _itemsGeneration) return;
    final kinds = categories.values.toList();
    final items = [
      for (var i = 0; i < results.length; i++)
        ...(results[i].isNotEmpty
            ? results[i]
            : state.discoveryItems
                .where((item) => item.kind == kinds[i])
                .take(8))
    ];
    if (items.isEmpty) return;
    emit(CatalogState(
        tracks: state.tracks,
        sections: state.sections,
        discoveryItems: items,
        loading: state.loading,
        error: state.error,
        query: state.query));
  }

  /// Re-emits the same data so projections keyed on this state (Home)
  /// recompute, for example after the taste model finishes training.
  void refreshProjections() {
    if (isClosed) return;
    emit(CatalogState(
        tracks: state.tracks,
        sections: state.sections,
        discoveryItems: state.discoveryItems,
        loading: state.loading,
        error: state.error,
        query: state.query));
  }

  void register(Iterable<Song> tracks) {
    final all = {for (final song in state.tracks) song.id: song};
    for (final song in tracks) {
      final previous = all[song.id];
      // A less detailed search/radio row must not erase known collection context.
      final preserve = song.isStream &&
          previous != null &&
          (song.providerAlbumId == null && previous.providerAlbumId != null ||
              song.providerPlaylistId == null &&
                  previous.providerPlaylistId != null ||
              song.providerArtistId == null &&
                  previous.providerArtistId != null ||
              song.providerArtists.isEmpty &&
                  previous.providerArtists.isNotEmpty ||
              song.artworkUrl == null && previous.artworkUrl != null);
      all[song.id] = !preserve
          ? song
          : Song.fromJson({
              ...song.toJson(),
              'providerAlbumId':
                  song.providerAlbumId ?? previous.providerAlbumId,
              'album': song.providerAlbumId == null &&
                      previous.providerAlbumId != null
                  ? previous.album
                  : song.album,
              'providerArtistId':
                  song.providerArtistId ?? previous.providerArtistId,
              if (song.providerArtists.isEmpty &&
                  previous.providerArtists.isNotEmpty)
                'artists': [
                  for (final credit in previous.providerArtists) credit.toJson()
                ],
              'providerPlaylistId':
                  song.providerPlaylistId ?? previous.providerPlaylistId,
              'providerPlaylistName': song.providerPlaylistName ??
                  (song.providerPlaylistId == null ||
                          song.providerPlaylistId == previous.providerPlaylistId
                      ? previous.providerPlaylistName
                      : null),
              'artworkUrl': song.artworkUrl ?? previous.artworkUrl,
            });
    }
    emit(CatalogState(
        tracks: all.values.toList(),
        sections: state.sections,
        discoveryItems: state.discoveryItems,
        loading: state.loading,
        error: state.error,
        query: state.query));
  }

  /// Restores the last Home shelf ordering before the live refresh completes.
  void restoreSections(Iterable<Map<String, dynamic>> cached) {
    final byId = {for (final song in state.tracks) song.id: song};
    final sections = <DiscoverySection>[];
    for (final row in cached
        .where((row) => !_isRegionalHomeShelf(row['title'] as String? ?? ''))
        .take(12)) {
      final ids = (row['tracks'] as List? ?? const []).take(30).cast<String>();
      final tracks = ids.map((id) => byId[id]).whereType<Song>().toList();
      if (tracks.isEmpty) continue;
      sections.add(DiscoverySection(
          row['id'] as String? ?? 'cached-${sections.length}',
          row['title'] as String? ?? 'Made for you',
          tracks));
    }
    if (sections.isNotEmpty) {
      emit(CatalogState(
          tracks: state.tracks,
          sections: sections,
          discoveryItems: state.discoveryItems,
          loading: state.loading,
          query: state.query));
    }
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
      bool personalized = false,
      bool seeded = false}) async {
    final generation = ++_generation;
    final cleanedQuery = query.trim().isEmpty
        ? 'new music discoveries official audio'
        : query.trim();
    emit(CatalogState(
        tracks: state.tracks,
        sections: state.sections,
        discoveryItems: state.discoveryItems,
        loading: true,
        query: cleanedQuery));
    try {
      var providerFailed = false, personalFailed = false;
      Future<List<DiscoverySection>> loadProvider() async {
        if (repository is! HomeDiscoveryRepository) return const [];
        try {
          return await (repository as HomeDiscoveryRepository)
              .homeSections(query: cleanedQuery, personalized: personalized)
              .timeout(const Duration(seconds: 35));
        } catch (_) {
          providerFailed = true;
          return state.sections
              .where((section) => section.id != 'taste-seed')
              .toList();
        }
      }

      Future<List<Song>> loadPersonal() async {
        if (!seeded && repository is HomeDiscoveryRepository) return const [];
        try {
          return repository.isOnline
              ? await repository
                  .search(cleanedQuery)
                  .timeout(const Duration(seconds: 25))
              : repository.tracks;
        } catch (_) {
          personalFailed = true;
          return state.sections
              .where((section) => section.id == 'taste-seed')
              .expand((section) => section.tracks)
              .toList();
        }
      }

      // Load contextual picks and real provider shelves independently. A failed
      // source must not discard useful results from the other source.
      final providerTask = loadProvider();
      final personalTask = loadPersonal();
      final provider = await providerTask;
      final personal = await personalTask;
      if (isClosed || generation != _generation) return;
      final sections = [
        if (seeded)
          DiscoverySection('taste-seed', 'Inspired by your song', personal),
        ...provider.where((section) => !_isRegionalHomeShelf(section.title)),
      ];
      register([...personal, ...sections.expand((section) => section.tracks)]);
      emit(CatalogState(
          tracks: state.tracks,
          sections: sections,
          discoveryItems: state.discoveryItems,
          query: cleanedQuery,
          error: personalFailed
              ? 'Could not refresh your personal picks. Pull to refresh to try again.'
              : providerFailed
                  ? 'Some discovery sections could not load. Pull to refresh to try again.'
                  : seeded && personal.isEmpty && provider.isEmpty
                      ? 'Your song is saved. Pull to refresh to find more music around it.'
                      : repository is HomeDiscoveryRepository &&
                              provider.isEmpty
                          ? 'The music provider did not return discovery sections. Pull to refresh to try again.'
                          : ''));
    } catch (_) {
      if (!isClosed && generation == _generation)
        emit(CatalogState(
            tracks: state.tracks,
            sections: state.sections,
            discoveryItems: state.discoveryItems,
            query: cleanedQuery,
            error:
                'Could not load music. Check your connection and try again.'));
    }
  }

  @override
  Future<void> close() {
    _generation++;
    _itemsGeneration++;
    return super.close();
  }
}

typedef CatalogCubit = CatalogViewModel;
