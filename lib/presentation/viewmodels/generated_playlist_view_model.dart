part of '../../app/app.dart';

class GeneratedPlaylistState {
  GeneratedPlaylistState(Iterable<Song> tracks,
      {this.loading = false, this.hasMore = true, this.error = ''})
      : tracks = List.unmodifiable(tracks);
  final List<Song> tracks;
  final bool loading, hasMore;
  final String error;
}

/// Owns a browsing snapshot; fetching recommendations never starts playback.
class GeneratedPlaylistViewModel extends Cubit<GeneratedPlaylistState> {
  GeneratedPlaylistViewModel(this.repository, Iterable<Song> initial,
      {this.register, this.canLoad})
      : _pool = {for (final song in initial) song.videoId ?? song.id: song}
            .values
            .toList(),
        super(GeneratedPlaylistState(const [])) {
    _reveal();
  }
  final MusicRepository repository;
  final void Function(Iterable<Song>)? register;
  final bool Function()? canLoad;
  final List<Song> _pool;
  final Set<String> _triedSeeds = {};
  final Set<String> _tokens = {};
  Song? _seed;
  String? _nextToken;
  bool get _canFetch =>
      repository.isOnline &&
      canLoad?.call() != false &&
      (repository is PaginatedRecommendationsRepository ||
          repository is RelatedTracksRepository);
  bool _hasMore(int visible) =>
      _pool.length > visible ||
      _canFetch &&
          (_nextToken != null ||
              _pool.any(
                  (song) => !_triedSeeds.contains(song.id) && song.isStream));
  void _reveal({int? count, bool loading = false, String error = ''}) {
    final visible = count ?? min(30, _pool.length);
    emit(GeneratedPlaylistState(_pool.take(visible),
        loading: loading, error: error, hasMore: _hasMore(visible)));
  }

  Future<void> loadMore({bool fillInitial = false}) async {
    if (state.loading || !state.hasMore) return;
    final target = fillInitial ? 30 : state.tracks.length + 30;
    _reveal(count: state.tracks.length, loading: true);
    try {
      var attempts = 0;
      while (_pool.length < target && _canFetch && attempts++ < 4) {
        final seed = _nextToken != null
            ? _seed
            : _pool
                .where(
                    (song) => song.isStream && !_triedSeeds.contains(song.id))
                .firstOrNull;
        if (seed == null) break;
        final token = _nextToken;
        final page = repository is PaginatedRecommendationsRepository
            ? await (repository as PaginatedRecommendationsRepository)
                .recommendations(seed, pageToken: token)
                .timeout(const Duration(seconds: 15))
            : RecommendationPage(await (repository as RelatedTracksRepository)
                .relatedTracks(seed)
                .timeout(const Duration(seconds: 15)));
        if (isClosed) return;
        if (canLoad?.call() == false) {
          _reveal(count: state.tracks.length);
          return;
        }
        _seed = seed;
        _triedSeeds.add(seed.id);
        _nextToken =
            page.nextPageToken != null && _tokens.add(page.nextPageToken!)
                ? page.nextPageToken
                : null;
        final known = _pool.map((song) => song.videoId ?? song.id).toSet();
        final added = page.tracks
            .where((song) =>
                song.id.isNotEmpty &&
                song.title.trim().isNotEmpty &&
                known.add(song.videoId ?? song.id))
            .toList();
        _pool.addAll(added);
        register?.call(added);
      }
      if (!isClosed) _reveal(count: min(target, _pool.length));
    } catch (_) {
      if (!isClosed)
        _reveal(
            count: min(target, _pool.length),
            error: 'Could not load more songs. Try again.');
    }
  }
}
