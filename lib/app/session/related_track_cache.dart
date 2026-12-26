import 'dart:collection';
import 'dart:math';

import '../../domain/domain.dart';

/// Acquires and caches related releases and recordings through catalog contracts.
class RelatedTrackCache {
  RelatedTrackCache(
    this._repository, {
    required bool Function() canLoad,
    required DateTime Function() clock,
    required void Function(Iterable<Song>) register,
    required void Function() onChange,
    required Duration refreshAge,
    required int maxSeeds,
  })  : _canLoad = canLoad,
        _clock = clock,
        _register = register,
        _onChange = onChange,
        _refreshAge = refreshAge,
        _maxSeeds = maxSeeds;

  final MusicRepository _repository;
  final bool Function() _canLoad;
  final DateTime Function() _clock;
  final void Function(Iterable<Song>) _register;
  final void Function() _onChange;
  final Duration _refreshAge;
  final int _maxSeeds;

  final _tracks = <String, List<Song>>{};
  final _fetchedAt = <String, int>{};
  final _artists = <String, List<SearchHit>>{};
  final _collections = <String, List<SearchHit>>{};
  final _relatedFetches = <String>{};

  late final Map<String, List<Song>> tracks = UnmodifiableMapView(_tracks);
  late final Map<String, int> fetchedAt = UnmodifiableMapView(_fetchedAt);
  late final Map<String, List<SearchHit>> artists =
      UnmodifiableMapView(_artists);
  late final Map<String, List<SearchHit>> collections =
      UnmodifiableMapView(_collections);

  void restore({
    required Map<String, List<Song>> tracks,
    required Map<String, int> fetchedAt,
    required Map<String, List<SearchHit>> artists,
    required Map<String, List<SearchHit>> collections,
  }) {
    _tracks.addAll(
        tracks.map((id, list) => MapEntry(id, List.unmodifiable(list))));
    _fetchedAt.addAll(fetchedAt);
    _artists.addAll(
        artists.map((id, list) => MapEntry(id, List.unmodifiable(list))));
    _collections.addAll(
        collections.map((id, list) => MapEntry(id, List.unmodifiable(list))));
  }

  bool isFresh(String seedId) {
    final fetched = _fetchedAt[seedId];
    return _tracks[seedId]?.isNotEmpty == true &&
        fetched != null &&
        _clock().millisecondsSinceEpoch - fetched < _refreshAge.inMilliseconds;
  }

  Future<void> learn(Song seed, {bool register = true}) async {
    if (!_canLoad() ||
        !_repository.isOnline ||
        seed.videoId == null ||
        !_relatedFetches.add(seed.id)) return;
    try {
      final cached = _tracks[seed.id];
      if (cached?.isNotEmpty == true) {
        if (register) _register(cached!);
        // A stale list is shown now and refreshed below; a fresh one is done.
        if (isFresh(seed.id)) return;
      }
      List<Song> usable(Iterable<Song> tracks) {
        final unique = <String, Song>{};
        for (final song in tracks) {
          if (song.id.trim().isNotEmpty &&
              song.title.trim().isNotEmpty &&
              song.videoId?.trim().isNotEmpty == true &&
              song.id != seed.id &&
              song.videoId != seed.videoId) {
            unique.putIfAbsent(song.videoId!, () => song);
          }
        }
        return unique.values.take(24).toList();
      }

      var tracks = <Song>[];
      if (_repository is RelatedPageRepository) {
        try {
          final page = await (_repository as RelatedPageRepository)
              .relatedPage(seed)
              .timeout(const Duration(seconds: 15));
          // Alternate radio songs with the page's curated similar songs.
          final curated =
              page.sections.expand((section) => section.tracks).toList();
          tracks = usable([
            for (var i = 0;
                i < max(page.tracks.length, curated.length);
                i++) ...[
              if (i < page.tracks.length) page.tracks[i],
              if (i < curated.length) curated[i],
            ]
          ]);
          List<SearchHit> distinctHits(Iterable<SearchHit> hits) {
            final seen = <String>{};
            return hits
                .where((hit) => seen.add('${hit.kind}:${hit.id}'))
                .take(12)
                .toList();
          }

          final artists = distinctHits(page.sections.expand((s) => s.artists));
          final collections =
              distinctHits(page.sections.expand((s) => s.collections));
          if (_canLoad()) {
            if (artists.isNotEmpty)
              _artists[seed.id] = List.unmodifiable(artists);
            if (collections.isNotEmpty) {
              _collections[seed.id] = List.unmodifiable(collections);
            }
          }
        } catch (_) {
          // Fall back to the plain radio below.
        }
      }
      if (tracks.isEmpty && _repository is RelatedTracksRepository) {
        try {
          tracks = usable(await (_repository as RelatedTracksRepository)
              .relatedTracks(seed)
              .timeout(const Duration(seconds: 12)));
        } catch (_) {
          // Try contextual song search when radio recommendations are unavailable.
        }
      }
      if (!_canLoad()) return;
      if (tracks.isEmpty) {
        final context = [
          if (seed.artist.trim().isNotEmpty &&
              !isPlaceholderArtist(seed.artist))
            seed.artist,
          seed.title,
        ].join(' ');
        tracks = usable(await _repository
            .search('$context similar songs')
            .timeout(const Duration(seconds: 12)));
      }
      if (!_canLoad() || tracks.isEmpty) return;
      _tracks[seed.id] = List.unmodifiable(tracks);
      _fetchedAt[seed.id] = _clock().millisecondsSinceEpoch;
      _onChange();
      _trimRelatedCache();
      if (register) _register(tracks);
    } catch (_) {
      // Related music is optional; keep the cached feed usable on failure.
    } finally {
      _relatedFetches.remove(seed.id);
    }
  }

  /// Keeps the newest [_maxSeeds] related lists so the cache (and the
  /// saved snapshot) cannot grow with every song ever played.
  void _trimRelatedCache() {
    if (_tracks.length <= _maxSeeds) return;
    final oldest = _tracks.keys.toList()
      ..sort((a, b) => (_fetchedAt[a] ?? 0).compareTo(_fetchedAt[b] ?? 0));
    for (final id in oldest.take(_tracks.length - _maxSeeds)) {
      _tracks.remove(id);
      _fetchedAt.remove(id);
      _artists.remove(id);
      _collections.remove(id);
    }
  }
}
