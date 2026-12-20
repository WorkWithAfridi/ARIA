part of '../app.dart';

/// The most tiles the Start listening widget can show.
const widgetPickLimit = 12;
const _widgetUpNextLimit = 4;

/// What the home screen widgets show, as plain JSON-ready data.
///
/// Pure projection of the session: the same state always gives the same map.
/// It never contains the playback position (the widget's own chronometer
/// covers elapsed time) except as the resume point of a restored song.
Map<String, Object?> widgetSnapshot(MusicSession s, {int? seedColor}) {
  final playback = s.playback.state;
  bool playable(Song song) =>
      (!s.repository.isOnline || song.isStream) &&
      (!s.offline || s.downloaded.contains(song.id));
  Map<String, Object?> song(Song value) => {
        'id': value.id,
        'title': value.title,
        'artist': value.artist,
        'artworkUrl': value.artworkUrl,
      };

  final current = playback.current;
  final hasCurrent = s.hasCurrent && current.title.trim().isNotEmpty;
  final queue = playback.queue;
  final at = queue.indexWhere((x) => x.id == current.id);
  final upNext = !hasCurrent || at < 0
      ? const <Song>[]
      : [
          for (final next in queue.skip(at + 1))
            if (playable(next)) next
        ].take(_widgetUpNextLimit).toList();

  final feed = s.homeFeed;
  final tiles = <Map<String, Object?>>[];
  final seen = <String>{};
  void tile(String kind, String id, String title, String subtitle,
      String? artworkUrl) {
    if (title.trim().isEmpty || tiles.length >= widgetPickLimit) return;
    if (!seen.add('$kind:$id')) return;
    tiles.add({
      'kind': kind,
      'id': id,
      'title': title,
      'subtitle': subtitle,
      'artworkUrl': artworkUrl,
    });
  }

  final resume = hasCurrent && playable(current);
  if (resume) {
    tile('resume', current.id, current.title, 'Resume', current.artworkUrl);
  }
  // The song behind the Resume tile is not offered a second time.
  final picks = [
    for (final pick in feed.quickPicks)
      if (playable(pick) && !(resume && pick.id == current.id)) pick
  ];
  for (final pick in picks.take(6)) {
    tile('song', pick.id, pick.title, pick.artist, pick.artworkUrl);
  }
  // Collections open their page in the app; the tiles are only a shortcut.
  if (!s.offline) {
    for (final item in feed.collections.take(3)) {
      final cover =
          item.coverTrack ?? (item.tracks.isEmpty ? null : item.tracks.first);
      tile('collection', item.id, item.title, item.kind,
          item.artworkUrl ?? cover?.artworkUrl);
    }
  }
  final mix = feed.mix.where(playable).toList();
  if (mix.isNotEmpty) {
    tile('mix', 'mix', 'Your mix', '${mix.length} songs', mix.first.artworkUrl);
  }
  // Fill what is left with more Quick picks so the grid is never ragged.
  for (final pick in picks.skip(6)) {
    tile('song', pick.id, pick.title, pick.artist, pick.artworkUrl);
  }

  // What each Start listening source shows when the widget is set to it.
  List<Map<String, Object?>> songTiles(Iterable<Song> songs) => [
        for (final pick in songs.where(playable).take(widgetPickLimit))
          {
            'kind': 'song',
            'id': pick.id,
            'title': pick.title,
            'subtitle': pick.artist,
            'artworkUrl': pick.artworkUrl,
          }
      ];
  final sources = <String, Object?>{
    'liked': songTiles(s.favoriteTracks),
    'downloads': songTiles(s.resolveIds(s.downloaded)),
    'playlists': [
      for (final name in s.library.state.playlists.take(widgetPickLimit))
        {
          'kind': 'playlist',
          'id': name,
          'title': name,
          'subtitle': () {
            final tracks = s.tracksForPlaylist(name);
            return '${tracks.length} songs';
          }(),
          'artworkUrl': s.tracksForPlaylist(name).firstOrNull?.artworkUrl,
        }
    ],
  };

  return {
    'sources': sources,
    'nowPlaying': hasCurrent
        ? {
            ...song(current),
            'liked': s.likes.contains(current.id),
            'durationMs': max(playback.duration, current.duration) * 1000,
            'positionMs': playback.positionMilliseconds,
            'playable': playable(current),
          }
        : null,
    'upNext': [for (final next in upNext) song(next)],
    'picks': tiles,
    'offline': s.offline,
    'seedColor': seedColor,
  };
}

/// Keeps the home screen widgets in step with the session and runs their taps.
///
/// Snapshots are sent only when they change: after 300 ms for playback
/// changes and 2 s for everything else. Position ticks are ignored.
class WidgetSync {
  WidgetSync(this._s, this._bridge) {
    _subscriptions.addAll([
      _s.playback.stream.listen(_onPlayback),
      _s.library.stream.listen((_) => _schedule(_slow)),
      _s.downloads.stream.listen((_) => _schedule(_slow)),
      _s.preferences.stream.listen((_) => _schedule(_slow)),
      _s.catalog.stream.listen((_) => _schedule(_slow)),
      _bridge.commands.listen(_run),
    ]);
  }

  static const _fast = Duration(milliseconds: 300);
  static const _slow = Duration(seconds: 2);

  final MusicSession _s;
  final WidgetBridge _bridge;
  final _subscriptions = <StreamSubscription<Object?>>[];
  Timer? _timer;
  DateTime? _due;
  String? _lastSent;
  Object? _lastPlaybackKey;
  int? _seedColor;
  bool _closed = false;

  /// Opens a place in the app. Held until the UI is ready to navigate.
  void Function(String target)? _openHandler;
  String? _pendingOpen;

  /// Starts forwarding taps that arrived while the app was not running and
  /// pushes the first snapshot. Call after the session has restored.
  Future<void> start() async {
    for (final command in await _bridge.takePending()) {
      if (_closed) return;
      _run(command);
    }
    if (!_closed) _schedule(Duration.zero);
  }

  void setSeedColor(int? value) {
    if (_seedColor == value) return;
    _seedColor = value;
    _schedule(_slow);
  }

  void setOpenHandler(void Function(String target)? handler) {
    _openHandler = handler;
    final pending = _pendingOpen;
    if (handler != null && pending != null) {
      _pendingOpen = null;
      handler(pending);
    }
  }

  void _onPlayback(PlaybackState state) {
    // Only what the widgets show: skip position ticks and play state, which
    // the native service reports on its own.
    final key = (state.current.id, state.queue, state.error);
    if (_lastPlaybackKey != null && _lastPlaybackKey == key) return;
    _lastPlaybackKey = key;
    _schedule(_fast);
  }

  void _schedule(Duration delay) {
    if (_closed) return;
    final due = DateTime.now().add(delay);
    if (_timer?.isActive == true && _due != null && !due.isBefore(_due!)) {
      return;
    }
    _timer?.cancel();
    _due = due;
    _timer = Timer(delay, _push);
  }

  void _push() {
    if (_closed) return;
    final snapshot = widgetSnapshot(_s, seedColor: _seedColor);
    // Identity ignores the resume point: it only matters when the song
    // changes, and that changes the id too.
    final identity = jsonEncode({
      ...snapshot,
      'nowPlaying': (snapshot['nowPlaying'] as Map<String, Object?>?)
          ?.map((k, v) => MapEntry(k, k == 'positionMs' ? null : v)),
    });
    if (identity == _lastSent) return;
    _lastSent = identity;
    unawaited(_bridge.update(snapshot));
  }

  void _run(WidgetCommand command) {
    if (_closed) return;
    final id = command.id;
    final song = id == null ? null : _s.catalog.lookup(id);
    switch (command.type) {
      case 'resume':
        // The service could not resume by itself (the process had died).
        if (_s.hasCurrent && !_s.playback.state.playing) _s.toggle();
      case 'next':
        if (_s.hasCurrent) _s.next();
      case 'previous':
        if (_s.hasCurrent) _s.next(-1);
      case 'like':
        final liked = command.args['liked'];
        if (song != null &&
            (liked is! bool || liked != _s.likes.contains(id))) {
          _s.like(song);
        }
      case 'jump':
        // A row of Up next: play that song within the current queue.
        final queued = _s.playback.state.queue.where((x) => x.id == id);
        if (queued.isNotEmpty) _s.playback.play(queued.first);
      case 'playSong':
        if (song == null) return;
        // Start listening can be set to liked songs or downloads, so the
        // queue follows the list the tapped tile came from.
        final (list, source) = switch (command.args['list']) {
          'liked' => (_s.favoriteTracks, const QueueSource('Liked Songs', '')),
          'downloads' => (
              _s.resolveIds(_s.downloaded),
              const QueueSource('Downloads', '')
            ),
          _ => (
              _s.homeFeed.quickPicks,
              const QueueSource('Home', 'Quick picks')
            ),
        };
        _s.playFromCollection(
            song, list.any((x) => x.id == song.id) ? list : [song],
            source: source);
      case 'playMix':
        final mix = _s.homeFeed.mix;
        if (mix.isNotEmpty) {
          _s.playCollection(mix, source: const QueueSource('Home', 'Your mix'));
        }
      case 'shuffleLiked':
        final liked = _s.favoriteTracks;
        if (liked.isNotEmpty) {
          _s.playCollection(liked,
              shuffled: true, source: const QueueSource('Liked Songs', ''));
        }
      case 'open':
        final target = command.args['target'];
        if (target is! String || target.isEmpty) return;
        final handler = _openHandler;
        if (handler == null) {
          _pendingOpen = target;
        } else {
          handler(target);
        }
    }
    // A tap changed what is playing or liked; the playback and library
    // streams schedule the follow-up snapshot.
  }

  Future<void> close() async {
    _closed = true;
    _timer?.cancel();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
  }
}
