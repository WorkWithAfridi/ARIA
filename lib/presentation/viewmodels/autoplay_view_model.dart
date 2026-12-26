import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';

import 'playback_view_model.dart';
import '../../domain/domain.dart';

@immutable
class AutoplayState {
  const AutoplayState({this.loading = false, this.failed = false, this.seed});
  final bool loading, failed;

  /// The song the current autoplay run is similar to.
  final Song? seed;
}

/// Keeps the queue going with music similar to what is playing.
///
/// When fewer than [PlaybackViewModel.lowQueueThreshold] songs are left, it
/// pages through the seed song's radio (keeping the provider's continuation),
/// filters out recent, hidden and queued songs, spaces out artists, and
/// appends the rest as autoplay songs. When a radio runs dry, or the listener
/// skips two autoplay songs in a row, it reseeds from the most recent song
/// they actually finished. Work happens on track changes and explicit
/// requests only, never on progress ticks.
class AutoplayViewModel extends Cubit<AutoplayState> {
  AutoplayViewModel({
    required this.repository,
    required this.playback,
    required this.canFetch,
    required this.excluded,
    required this.offlinePool,
    this.relatedFor,
    this.register,
    this.avoidedArtists,
    this.ranker,
    this.onPage,
  }) : super(const AutoplayState());

  final MusicRepository repository;
  final PlaybackViewModel playback;

  /// False while offline mode or the network forbids provider requests.
  final bool Function() canFetch;

  /// Song ids and artist keys that must never be added (hidden music).
  final ({Set<String> songs, Set<String> artists}) Function() excluded;

  /// Songs that can play offline, best first, used when [canFetch] is false.
  final List<Song> Function() offlinePool;

  /// Cached related songs for a seed (the session's related cache).
  final List<Song> Function(Song seed)? relatedFor;
  final void Function(Iterable<Song>)? register;

  /// Artist keys to move to the back of each batch (skipped this session).
  final Set<String> Function()? avoidedArtists;

  /// Builds a scorer for one batch: how well a song fits what is playing
  /// now (session, taste or a playlist's vibe). Higher plays sooner; the
  /// provider's order breaks near-ties (docs/TASTE_ENGINE.md T4).
  final double Function(Song song) Function()? ranker;

  /// Every radio page fetched for a seed, so the taste model can learn
  /// which songs go together.
  final void Function(Song seed, List<Song> page)? onPage;

  static const pageTimeout = Duration(seconds: 12);

  /// Score a song loses per place down the provider's radio list.
  static const providerOrderWeight = .004;

  /// Upper bound on upcoming autoplay songs, so paging stays bounded.
  static const maxUpcomingAutoplay = 120;

  int _generation = 0;
  Song? _seed;
  String? _token;
  bool _exhausted = false;
  String? _contextKey;
  final Set<String> _triedSeeds = {};
  int _failures = 0;
  int _skipCheckedAt = 0;

  /// The seed each autoplay song came from, to explain it in the queue.
  final Map<String, Song> _seedOf = {};
  Song? seedFor(String songId) => _seedOf[songId];

  /// Clears the current radio run, for example when a new context starts.
  void reset() {
    _generation++;
    _seed = null;
    _token = null;
    _exhausted = false;
    _triedSeeds.clear();
    _failures = 0;
    if (!isClosed) emit(const AutoplayState());
  }

  /// Retry after a failure (the queue's "Retry" row).
  Future<void> retry() {
    _failures = 0;
    return request(force: true);
  }

  /// Loads one more batch even when the queue is long (infinite scroll).
  Future<void> loadMore() => request(force: true);

  /// Demo mode has no provider, so its queues end as they always did.
  bool get _active {
    final state = playback.state;
    return repository.isOnline &&
        state.autoplay &&
        state.repeatMode == QueueRepeat.off;
  }

  /// Appends more songs when the queue is running low, or always when
  /// [force] is set (scrolling the queue).
  Future<void> request({bool force = false}) async {
    if (isClosed || !_active || state.loading) return;
    final playbackState = playback.state;
    final upcomingAutoplay = _upcoming(playbackState)
        .where((song) => playbackState.autoplayIds.contains(song.id))
        .length;
    if (upcomingAutoplay >= maxUpcomingAutoplay) return;
    if (!force &&
        playback.upcomingCount >= PlaybackViewModel.lowQueueThreshold) {
      return;
    }
    if (!force && _failures >= 2) return;
    _syncContext(playbackState);
    _reseedAfterSkips(playbackState);
    final generation = _generation;
    final seed = _seed ?? _pickSeed(playbackState);
    if (seed == null) return;
    _seed = seed;
    emit(AutoplayState(loading: true, seed: seed));
    try {
      final added = await _fill(seed, generation);
      if (isClosed || generation != _generation) return;
      _failures = added ? 0 : _failures + 1;
      emit(AutoplayState(seed: _seed, failed: !added && _failures > 0));
    } catch (_) {
      if (isClosed || generation != _generation) return;
      _failures++;
      emit(AutoplayState(seed: _seed, failed: true));
    }
  }

  List<Song> _upcoming(PlaybackState state) {
    final index = state.queue.indexWhere((x) => x.id == state.current.id);
    return index < 0 ? state.queue : state.queue.sublist(index + 1);
  }

  /// A new context (a different list or a different song chosen) restarts
  /// the radio from the last song the listener chose.
  void _syncContext(PlaybackState state) {
    final chosen = state.queue.lastWhere(
        (song) => !state.autoplayIds.contains(song.id),
        orElse: () => state.current);
    final key = '${state.source?.label ?? ''}|${chosen.id}';
    if (key == _contextKey) return;
    _contextKey = key;
    _generation++;
    _seed = chosen;
    _token = null;
    _exhausted = false;
    _triedSeeds.clear();
    _failures = 0;
  }

  /// Two autoplay songs skipped in a row: this radio is not working. Drop the
  /// rest of it and restart from the latest song the listener finished.
  void _reseedAfterSkips(PlaybackState state) {
    final events = state.events;
    if (events.length < 2) return;
    final last = events.sublist(events.length - 2);
    if (last.last.startedAt <= _skipCheckedAt ||
        !last.every(
            (e) => e.autoplay && e.outcome == ListeningOutcome.skipped)) {
      return;
    }
    _skipCheckedAt = last.last.startedAt;
    final finished = events.reversed
        .where((e) => e.outcome == ListeningOutcome.completed)
        .map((e) => e.songId)
        .where((id) => id != _seed?.id && !_triedSeeds.contains(id));
    final byId = {for (final song in state.queue) song.id: song};
    final next = finished.map((id) => byId[id]).whereType<Song>().firstOrNull;
    if (next == null) return;
    _generation++;
    _triedSeeds.add(_seed?.id ?? '');
    _seed = next;
    _token = null;
    _exhausted = false;
    // Keep the very next song (it may already be buffering), drop the rest of
    // the unplayed autoplay songs from the failed radio.
    final upcoming = _upcoming(state);
    final keep = upcoming.isEmpty ? null : upcoming.first.id;
    playback.replaceQueue([
      for (final song in state.queue)
        if (!state.autoplayIds.contains(song.id) ||
            song.id == keep ||
            !upcoming.contains(song))
          song
    ]);
  }

  Song? _pickSeed(PlaybackState state) {
    final candidates = [
      state.current,
      ...state.history.reversed
          .map((id) => state.queue.where((x) => x.id == id).firstOrNull)
          .whereType<Song>(),
    ];
    return candidates
        .where((song) => !_triedSeeds.contains(song.id))
        .firstOrNull;
  }

  /// Fetches pages until something new is added (at most 3 requests).
  Future<bool> _fill(Song seed, int generation) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      if (generation != _generation) return false;
      final candidates = await _fetch(seed);
      if (generation != _generation || isClosed) return false;
      if (candidates.isNotEmpty) {
        register?.call(candidates);
        onPage?.call(seed, candidates);
      }
      final picked = _filter(candidates);
      if (picked.isNotEmpty) {
        final queued = playback.state.autoplayIds;
        _seedOf.removeWhere((id, _) => !queued.contains(id));
        for (final song in picked) {
          _seedOf[song.id] = seed;
        }
        playback.appendAutoplay(picked);
        return true;
      }
      if (_exhausted) {
        // This radio is done: continue from a song autoplay already played.
        _triedSeeds.add(seed.id);
        final state = playback.state;
        final next = state.history.reversed
            .where((id) =>
                state.autoplayIds.contains(id) && !_triedSeeds.contains(id))
            .map((id) => state.queue.where((x) => x.id == id).firstOrNull)
            .whereType<Song>()
            .firstOrNull;
        final fallback = next ??
            _upcoming(state)
                .reversed
                .where((song) => !_triedSeeds.contains(song.id))
                .firstOrNull;
        if (fallback == null) return false;
        seed = fallback;
        _seed = fallback;
        _token = null;
        _exhausted = false;
      }
    }
    return false;
  }

  Future<List<Song>> _fetch(Song seed) async {
    if (!canFetch() || !repository.isOnline) {
      _exhausted = true;
      return offlinePool();
    }
    final repo = repository;
    if (repo is PaginatedRecommendationsRepository && seed.videoId != null) {
      try {
        final page = await (repo as PaginatedRecommendationsRepository)
            .recommendations(seed, pageToken: _token)
            .timeout(pageTimeout);
        _token = page.nextPageToken;
        _exhausted = _token == null;
        if (page.tracks.isNotEmpty) return page.tracks;
      } catch (_) {
        // An expired continuation or a failed page: fall back below.
        _token = null;
      }
    }
    _exhausted = true;
    final cached = relatedFor?.call(seed) ?? const <Song>[];
    if (cached.isNotEmpty) return cached;
    if (repo is RelatedTracksRepository) {
      final related = await (repo as RelatedTracksRepository)
          .relatedTracks(seed)
          .timeout(pageTimeout);
      if (related.isNotEmpty) return related;
    }
    final context = [
      if (seed.artist.trim().isNotEmpty && !isPlaceholderArtist(seed.artist))
        seed.artist,
      seed.title,
    ].join(' ');
    return repository.search('$context similar songs').timeout(pageTimeout);
  }

  /// Drops songs that should not play next and spaces out artists: at most
  /// two in a row and three in any ten by the same artist.
  List<Song> _filter(List<Song> candidates) {
    final state = playback.state;
    final hidden = excluded();
    final recent = <String>{
      ...state.history,
      ...state.recentlyPlayed,
      ...state.events.reversed.take(50).map((e) => e.songId),
      for (final song in state.queue) song.id,
    };
    final seenVideos = <String>{
      for (final song in state.queue)
        if (song.videoId != null) song.videoId!
    };
    final online = repository.isOnline && canFetch();
    final usable = <Song>[];
    for (final song in candidates) {
      if (song.id.trim().isEmpty || song.title.trim().isEmpty) continue;
      if (recent.contains(song.id) || hidden.songs.contains(song.id)) continue;
      if (hidden.artists.contains(homeArtistKey(song))) continue;
      if (online && (!song.isStream || song.videoId == null)) continue;
      if (song.videoId != null && !seenVideos.add(song.videoId!)) continue;
      recent.add(song.id);
      usable.add(song);
    }
    final score = ranker?.call();
    if (score != null && usable.length > 1) {
      // Fit first, but a song far down the radio needs a clearly better fit
      // to jump ahead of the provider's own order.
      final values = {
        for (var i = 0; i < usable.length; i++)
          usable[i].id: score(usable[i]) - providerOrderWeight * i
      };
      final order = {for (var i = 0; i < usable.length; i++) usable[i].id: i};
      usable.sort((a, b) {
        final byScore = values[b.id]!.compareTo(values[a.id]!);
        return byScore != 0 ? byScore : order[a.id]!.compareTo(order[b.id]!);
      });
    }
    final avoided = avoidedArtists?.call() ?? const <String>{};
    if (avoided.isNotEmpty) {
      int penalty(Song song) => avoided.contains(homeArtistKey(song)) ? 1 : 0;
      // Stable: keeps the provider order among equally ranked songs.
      final indexed = [for (var i = 0; i < usable.length; i++) (i, usable[i])]
        ..sort((a, b) {
          final byPenalty = penalty(a.$2).compareTo(penalty(b.$2));
          return byPenalty != 0 ? byPenalty : a.$1.compareTo(b.$1);
        });
      usable
        ..clear()
        ..addAll(indexed.map((entry) => entry.$2));
    }
    final tail = [
      ...state.queue.reversed.take(9).map(homeArtistKey).toList().reversed
    ];
    final placed = <Song>[];
    final deferred = <Song>[];
    bool fits(Song song) {
      final artist = homeArtistKey(song);
      if (artist.isEmpty) return true;
      final window = [...tail, ...placed.map(homeArtistKey)];
      final lastTwo = window.reversed.take(2);
      if (lastTwo.length == 2 && lastTwo.every((a) => a == artist)) {
        return false;
      }
      return window.reversed.take(9).where((a) => a == artist).length < 3;
    }

    for (final song in usable) {
      if (fits(song)) {
        placed.add(song);
        // A deferred song may fit now that another artist sits in between.
        for (var i = 0; i < deferred.length; i++) {
          if (fits(deferred[i])) placed.add(deferred.removeAt(i--));
        }
      } else {
        deferred.add(song);
      }
    }
    return placed;
  }
}
