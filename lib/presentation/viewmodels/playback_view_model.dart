part of '../../app/app.dart';

// Playback state is copied on every progress tick. These wrappers copy a
// collection once and then keep its identity, so listeners can detect real
// changes with `identical` instead of comparing contents.
List<T> _frozenList<T>(List<T> value) => value is UnmodifiableListView<T>
    ? value
    : UnmodifiableListView(List.of(value));
Map<K, V> _frozenMap<K, V>(Map<K, V> value) =>
    value is UnmodifiableMapView<K, V>
        ? value
        : UnmodifiableMapView(Map.of(value));

@immutable
class PlaybackState {
  final Song current;
  final bool playing;
  final bool shuffle;
  final bool repeat;
  final bool error;
  final int position;
  final int positionMilliseconds;
  final int duration;
  final int trackSlide;
  final bool busy;
  final String message;
  final String device;
  final List<Song> queue;
  final List<String> recentlyPlayed;
  final Map<String, int> playCounts;

  /// Finished listens, oldest first. Replaced (never mutated) on each append.
  final List<ListeningEvent> events;
  PlaybackState(
      {Song? current,
      bool? playing,
      bool? shuffle,
      bool? repeat,
      bool? error,
      int? position,
      int? positionMilliseconds,
      int? duration,
      this.trackSlide = 0,
      bool? busy,
      String? message,
      String? device,
      List<Song>? queue,
      List<String>? recentlyPlayed,
      Map<String, int>? playCounts,
      List<ListeningEvent>? events})
      : current = current ?? songs.first,
        playing = playing ?? false,
        shuffle = shuffle ?? false,
        repeat = repeat ?? false,
        error = error ?? false,
        position = position ?? 42,
        positionMilliseconds = positionMilliseconds ?? (position ?? 42) * 1000,
        duration = duration ?? 0,
        busy = busy ?? false,
        message = message ?? '',
        device = device ?? 'This device',
        queue = _frozenList(queue ?? songs),
        recentlyPlayed =
            _frozenList(recentlyPlayed ?? const ['after', 'lunar']),
        playCounts = _frozenMap(playCounts ?? const {}),
        events = _frozenList(events ?? const []);
  PlaybackState copyWith(
          {Song? current,
          bool? playing,
          bool? shuffle,
          bool? repeat,
          bool? error,
          int? position,
          int? positionMilliseconds,
          int? duration,
          int? trackSlide,
          bool? busy,
          String? message,
          String? device,
          List<Song>? queue,
          List<String>? recentlyPlayed,
          Map<String, int>? playCounts,
          List<ListeningEvent>? events}) =>
      PlaybackState(
          current: current ?? this.current,
          playing: playing ?? this.playing,
          shuffle: shuffle ?? this.shuffle,
          repeat: repeat ?? this.repeat,
          error: error ?? this.error,
          position: position ?? this.position,
          positionMilliseconds: positionMilliseconds ??
              (position != null ? position * 1000 : this.positionMilliseconds),
          duration: duration ?? this.duration,
          trackSlide: trackSlide ?? this.trackSlide,
          busy: busy ?? this.busy,
          message: message ?? this.message,
          device: device ?? this.device,
          queue: queue ?? this.queue,
          recentlyPlayed: recentlyPlayed ?? this.recentlyPlayed,
          playCounts: playCounts ?? this.playCounts,
          events: events ?? this.events);
}

class PlaybackViewModel extends Cubit<PlaybackState> {
  PlaybackViewModel(
      {bool Function(Song)? canPlay,
      StreamingPlaybackController? streaming,
      List<Song>? initialQueue,
      DateTime Function()? clock})
      : _canPlay = canPlay ?? ((_) => true),
        _clock = clock ?? DateTime.now,
        _streaming = streaming,
        super(PlaybackState(
            queue: initialQueue,
            position: streaming == null ? 42 : 0,
            recentlyPlayed: streaming == null && initialQueue?.isEmpty != true
                ? null
                : const [])) {
    if (streaming != null) {
      _streamSubscription = streaming.states.listen(_onStream);
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }
  final bool Function(Song) _canPlay;
  final DateTime Function() _clock;
  final StreamingPlaybackController? _streaming;
  StreamSubscription<StreamingPlaybackState>? _streamSubscription;
  bool _handledEnd = false;

  // The listen in progress. Only real engine playback is measured: the demo
  // transport has no true audio, so it keeps counting a play immediately.
  Song? _listenSong;
  int _listenStartedAt = 0, _listenedMs = 0, _lastPositionMs = -1;
  int _listenDurationMs = 0;
  bool _listenStarted = false, _listenQualified = false;

  /// Listening time needed before a play counts: 30 seconds, or half of a
  /// shorter track.
  static const qualifiedListenMs = 30000;
  static const maxStoredEvents = 500;
  static const maxEventAge = Duration(days: 90);

  void _beginListening(Song song) {
    _listenSong = song;
    _listenStartedAt = _clock().millisecondsSinceEpoch;
    _listenedMs = 0;
    _lastPositionMs = -1;
    _listenDurationMs = song.duration * 1000;
    _listenStarted = false;
    _listenQualified = false;
  }

  /// Accumulates real played time from engine position snapshots. This only
  /// updates a few integers; state is emitted once, when a play qualifies.
  void _trackListening(int positionMs, int durationMs) {
    if (_listenSong == null) return;
    _listenStarted = true;
    if (durationMs > 0) _listenDurationMs = durationMs;
    if (_lastPositionMs >= 0) {
      final delta = positionMs - _lastPositionMs;
      // Large jumps are seeks, not listening.
      if (delta > 0 && delta <= 3000) _listenedMs += delta;
    }
    _lastPositionMs = positionMs;
    if (_listenQualified) return;
    final needed = _listenDurationMs > 0
        ? min(qualifiedListenMs, _listenDurationMs ~/ 2)
        : qualifiedListenMs;
    if (_listenedMs < needed) return;
    _listenQualified = true;
    final id = _listenSong!.id;
    emit(state.copyWith(
        recentlyPlayed: [id, ...state.recentlyPlayed.where((x) => x != id)]
            .take(12)
            .toList(),
        playCounts: {
          ...state.playCounts,
          id: (state.playCounts[id] ?? 0) + 1
        }));
  }

  /// Closes the current listen. [abandoned] means the listener moved on.
  /// Unqualified listens that end any other way (errors, app exit, seeking
  /// to the end) say nothing about taste and are dropped.
  void _finishListening({required bool abandoned}) {
    final song = _listenSong;
    _listenSong = null;
    if (song == null || !_listenStarted || _listenedMs < 500) return;
    final ListeningOutcome outcome;
    if (_listenQualified) {
      outcome =
          abandoned ? ListeningOutcome.partial : ListeningOutcome.completed;
    } else if (abandoned) {
      outcome = ListeningOutcome.skipped;
    } else {
      return;
    }
    final cutoff = _clock().subtract(maxEventAge).millisecondsSinceEpoch;
    final events = [
      ...state.events.where((event) => event.startedAt >= cutoff),
      ListeningEvent(
          songId: song.id,
          artistKey: homeArtistKey(song),
          startedAt: _listenStartedAt,
          listenedMs: _listenedMs,
          durationMs: _listenDurationMs,
          outcome: outcome)
    ];
    emit(state.copyWith(
        events: events.length > maxStoredEvents
            ? events.sublist(events.length - maxStoredEvents)
            : events));
  }

  void _onStream(StreamingPlaybackState snapshot) {
    if (isClosed ||
        snapshot.track == null ||
        snapshot.track!.id != state.current.id) return;
    final status = snapshot.status;
    emit(state.copyWith(
        current: snapshot.track,
        position: snapshot.position.inSeconds,
        positionMilliseconds: snapshot.position.inMilliseconds,
        duration: snapshot.duration?.inSeconds ?? snapshot.track!.duration,
        playing: status == PlaybackStatus.playing,
        busy: status == PlaybackStatus.loading ||
            status == PlaybackStatus.buffering,
        error: status == PlaybackStatus.error,
        message: snapshot.error ?? ''));
    if (status == PlaybackStatus.playing) {
      _trackListening(snapshot.position.inMilliseconds,
          snapshot.duration?.inMilliseconds ?? 0);
    } else {
      // Pauses and buffering must not be counted as listening time.
      _lastPositionMs = -1;
    }
    if (status == PlaybackStatus.ended && !_handledEnd) {
      _handledEnd = true;
      _finishListening(abandoned: false);
      if (state.repeat) {
        play(state.current);
      } else if (state.shuffle && state.queue.length > 1 ||
          state.queue.indexOf(state.current) < state.queue.length - 1) {
        next();
      }
    }
  }

  Timer? _timer;
  void tick() {
    if (_streaming != null || !state.playing || state.error) return;
    final nextPosition = state.position + 1;
    if (nextPosition < state.current.duration) {
      emit(state.copyWith(position: nextPosition));
      return;
    }
    if (state.repeat) {
      emit(state.copyWith(position: 0));
    } else if (!state.shuffle &&
        state.queue.isNotEmpty &&
        state.queue.last.id == state.current.id) {
      emit(state.copyWith(position: state.current.duration, playing: false));
    } else {
      next();
    }
  }

  void play(Song song, {int trackSlide = 0}) {
    _handledEnd = false;
    _finishListening(abandoned: true);
    final allowed = _canPlay(song);
    if (allowed && _streaming != null) _beginListening(song);
    final playCounts = {...state.playCounts};
    if (allowed && _streaming == null) {
      playCounts[song.id] = (playCounts[song.id] ?? 0) + 1;
    }
    emit(state.copyWith(
        current: song,
        trackSlide: trackSlide,
        position: 0,
        playing: allowed && _streaming == null,
        error: !allowed,
        busy: allowed && _streaming != null,
        duration: song.duration,
        message: allowed
            ? ''
            : !song.isStream && _streaming != null
                ? 'This preview track has no audio. Search for a song to stream.'
                : 'This track is not available offline.',
        queue:
            state.queue.contains(song) ? state.queue : [...state.queue, song],
        recentlyPlayed: allowed && _streaming == null
            ? [song.id, ...state.recentlyPlayed.where((id) => id != song.id)]
                .take(12)
                .toList()
            : state.recentlyPlayed,
        playCounts: playCounts));
    if (_streaming != null) {
      if (allowed)
        unawaited(_streaming.play(song));
      else
        unawaited(_streaming.stop());
    }
  }

  void playCollection(List<Song> tracks, {bool shuffled = false}) {
    if (tracks.isEmpty) return;
    emit(state.copyWith(queue: tracks, shuffle: shuffled));
    play(tracks[shuffled ? Random().nextInt(tracks.length) : 0]);
  }

  void toggle() {
    if (_streaming != null) {
      if (state.error || _streaming.current.track?.id != state.current.id) {
        play(state.current);
      } else {
        unawaited(_streaming.toggle());
      }
      return;
    }
    if (state.error) {
      play(state.current);
      return;
    }
    final allowed = _canPlay(state.current);
    emit(state.copyWith(
        playing: allowed ? !state.playing : false, error: !allowed));
  }

  void next([int step = 1]) {
    final choices = state.queue.where(_canPlay).toList();
    if (choices.isEmpty) {
      emit(state.copyWith(playing: false, position: 0));
      return;
    }
    if (step < 0 && state.position > 3) {
      seek(0);
      return;
    }
    final index = choices.indexOf(state.current);
    final shuffled = choices.where((s) => s.id != state.current.id).toList();
    final target = state.shuffle && step > 0 && shuffled.isNotEmpty
        ? shuffled[Random().nextInt(shuffled.length)]
        : choices[(index + step + choices.length) % choices.length];
    play(target, trackSlide: -step.sign);
  }

  void seek(int position) {
    final target =
        position.clamp(0, max(state.duration, state.current.duration)).toInt();
    emit(state.copyWith(position: target));
    if (_streaming != null)
      unawaited(_streaming.seek(Duration(seconds: target)));
  }

  void setShuffle(bool value) => emit(state.copyWith(shuffle: value));
  void setRepeat(bool value) => emit(state.copyWith(repeat: value));
  void selectDevice(String value) => emit(state.copyWith(device: value));
  void fail() {
    _finishListening(abandoned: false);
    if (_streaming != null) unawaited(_streaming.stop());
    emit(state.copyWith(error: true, playing: false, busy: false));
  }

  void addToQueue(Song song, {bool next = false}) {
    if (song.id == state.current.id && state.queue.contains(song)) return;
    final queue = state.queue.where((x) => x.id != song.id).toList();
    if (next) {
      queue.insert(
          (queue.indexOf(state.current) + 1).clamp(0, queue.length), song);
    } else {
      queue.add(song);
    }
    emit(state.copyWith(queue: queue));
  }

  void replaceQueue(List<Song> queue) => emit(state.copyWith(queue: queue));

  /// Prepares a first-run selection without starting audio or recording a play.
  void prepare(Song song) {
    if (state.playing || state.busy) return;
    emit(state.copyWith(
        current: song,
        queue: [song],
        position: 0,
        duration: song.duration,
        error: false,
        message: ''));
  }

  void reorderQueue(int from, int to) {
    final queue = [...state.queue];
    if (to > from) to--;
    queue.insert(to, queue.removeAt(from));
    replaceQueue(queue);
  }

  void reorderUpcoming(int from, int to) {
    final upcoming =
        state.queue.where((x) => x.id != state.current.id).toList();
    if (to > from) to--;
    upcoming.insert(to, upcoming.removeAt(from));
    replaceQueue([state.current, ...upcoming]);
  }

  void clearUpcoming() => replaceQueue([state.current]);
  void moveInQueue(Song song, int delta) {
    final queue = [...state.queue];
    final at = queue.indexOf(song);
    if (at < 0) return;
    queue.removeAt(at);
    queue.insert((at + delta).clamp(0, queue.length), song);
    replaceQueue(queue);
  }

  void removeFromQueue(int index) {
    final queue = [...state.queue];
    final removed = queue.removeAt(index);
    replaceQueue(queue);
    if (removed.id == state.current.id && (state.playing || state.busy)) {
      if (queue.isEmpty) {
        _finishListening(abandoned: true);
        if (_streaming != null) unawaited(_streaming.stop());
        emit(state.copyWith(playing: false, position: 0));
      } else {
        play(queue[index.clamp(0, queue.length - 1)]);
      }
    }
  }

  void restore(Map<String, dynamic> data) {
    final currentRow = data['playbackCurrent'];
    final restoredCurrent = currentRow is Map
        ? Song.fromJson(Map<String, dynamic>.from(currentRow))
        : null;
    final queueRows = data['playbackQueue'];
    final restoredQueue = queueRows is List
        ? queueRows
            .whereType<Map>()
            .map((row) => Song.fromJson(Map<String, dynamic>.from(row)))
            .toList()
        : state.queue;
    final queue = restoredCurrent != null &&
            !restoredQueue.any((song) => song.id == restoredCurrent.id)
        ? [...restoredQueue, restoredCurrent]
        : restoredQueue;
    emit(state.copyWith(
        current: restoredCurrent,
        queue: queue,
        playing: false,
        busy: false,
        error: false,
        position: 0,
        duration: restoredCurrent?.duration,
        shuffle: data['shuffle'] as bool?,
        repeat: data['repeat'] as bool?,
        device: data['device'] as String?,
        recentlyPlayed: data['recentlyPlayed'] == null
            ? null
            : List<String>.from(data['recentlyPlayed']).toList(),
        playCounts: data['playCounts'] == null
            ? null
            : Map<String, int>.from(data['playCounts']),
        events: (data['listeningEvents'] as List? ?? const [])
            .map(ListeningEvent.tryParse)
            .whereType<ListeningEvent>()
            .toList()));
  }

  void stopClock() => _timer?.cancel();
  @override
  Future<void> close() {
    stopClock();
    _finishListening(abandoned: false);
    unawaited(_streamSubscription?.cancel());
    _streaming?.dispose();
    return super.close();
  }
}

typedef PlaybackCubit = PlaybackViewModel;
