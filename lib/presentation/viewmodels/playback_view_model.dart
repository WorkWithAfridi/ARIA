import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';

import '../../app/playback/streaming_controller.dart';
import '../../app/recommend/shuffle.dart';
import '../../domain/domain.dart';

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

Set<T> _frozenSet<T>(Set<T> value) =>
    value is UnmodifiableSetView<T> ? value : UnmodifiableSetView(Set.of(value));

/// Off, loop the queue, or loop the current track.
enum QueueRepeat { off, all, one }

/// Where the queue came from, shown as "Playing from …" and used to seed
/// autoplay. [kind] is a short label such as Album, Playlist, Search or Radio.
@immutable
class QueueSource {
  const QueueSource(this.kind, this.title, {this.id});
  final String kind, title;
  final String? id;
  String get label => title.trim().isEmpty ? kind : '$kind · $title';
  Map<String, Object?> toJson() => {'kind': kind, 'title': title, if (id != null) 'id': id};
  static QueueSource? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final kind = raw['kind'], title = raw['title'], id = raw['id'];
    if (kind is! String || kind.trim().isEmpty) return null;
    return QueueSource(kind, title is String ? title : '', id: id is String ? id : null);
  }

  @override
  bool operator ==(Object other) =>
      other is QueueSource && other.kind == kind && other.title == title && other.id == id;
  @override
  int get hashCode => Object.hash(kind, title, id);
}

@immutable
class PlaybackState {
  final Song current;
  final bool playing;
  final bool shuffle;
  final QueueRepeat repeatMode;
  bool get repeat => repeatMode == QueueRepeat.one;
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

  /// Where the current queue came from; null for an ad hoc queue.
  final QueueSource? source;

  /// Songs the listener added with Play next / Add to queue that have not
  /// played yet. They always play before the rest of the queue.
  final Set<String> userQueued;

  /// Songs the app appended to keep music going (autoplay radio).
  final Set<String> autoplayIds;

  /// Ids of songs that actually played, oldest first, capped at 50.
  final List<String> history;

  /// Keep playing similar music when the queue runs out.
  final bool autoplay;
  PlaybackState(
      {Song? current,
      bool? playing,
      bool? shuffle,
      bool? repeat,
      QueueRepeat? repeatMode,
      bool? error,
      int? position,
      int? positionMilliseconds,
      int? duration,
      this.trackSlide = 0,
      this.source,
      Set<String>? userQueued,
      Set<String>? autoplayIds,
      List<String>? history,
      bool? autoplay,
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
        repeatMode = repeatMode ??
            (repeat == true ? QueueRepeat.one : QueueRepeat.off),
        userQueued = _frozenSet(userQueued ?? const {}),
        autoplayIds = _frozenSet(autoplayIds ?? const {}),
        history = _frozenList(history ?? const []),
        autoplay = autoplay ?? true,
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
          QueueRepeat? repeatMode,
          bool? error,
          int? position,
          int? positionMilliseconds,
          int? duration,
          int? trackSlide,
          QueueSource? source,
          bool clearSource = false,
          Set<String>? userQueued,
          Set<String>? autoplayIds,
          List<String>? history,
          bool? autoplay,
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
          repeatMode: repeatMode ??
              (repeat == null
                  ? this.repeatMode
                  : repeat
                      ? QueueRepeat.one
                      : QueueRepeat.off),
          source: clearSource ? null : source ?? this.source,
          userQueued: userQueued ?? this.userQueued,
          autoplayIds: autoplayIds ?? this.autoplayIds,
          history: history ?? this.history,
          autoplay: autoplay ?? this.autoplay,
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
      DateTime Function()? clock,
      this.prepareDelay = const Duration(seconds: 8)})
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
      _transitionSubscription =
          streaming.transitions.listen(_onEngineTransition);
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }
  final bool Function(Song) _canPlay;
  final DateTime Function() _clock;
  final StreamingPlaybackController? _streaming;

  /// The stream behind the current track, for the stream info readout.
  AudioSourceCandidate? get activeSource => _streaming?.activeSource;
  StreamSubscription<StreamingPlaybackState>? _streamSubscription;
  StreamSubscription<Song>? _transitionSubscription;

  /// Prepares the next song a little after the current one starts, so its
  /// stream is resolved (and queued in the engine) before it is needed.
  Timer? _prepareTimer;
  String? _prepareScheduledFor;
  final Duration prepareDelay;
  String? _preparedNextId;
  bool _prepared = false;

  /// What should play after the current song, or null for nothing (repeat
  /// track, a sleep timer stopping at the end, or the end of the queue).
  Song? _upNext() {
    if (state.repeat || stopAfterCurrent) return null;
    final next = _nextPlayable();
    if (next != null) return next;
    if (state.repeatMode == QueueRepeat.all) {
      final first = state.queue.where(_canPlay).firstOrNull;
      return first?.id == state.current.id ? null : first;
    }
    return null;
  }

  void _prepareNext() {
    final streaming = _streaming;
    if (streaming == null || isClosed) return;
    final next = _upNext();
    _prepared = true;
    _preparedNextId = next?.id;
    unawaited(streaming.prepareNext(next));
  }

  /// Queue edits can change what plays next; re-prepare only then.
  @override
  void onChange(Change<PlaybackState> change) {
    super.onChange(change);
    if (!_prepared || _streaming == null) return;
    final a = change.currentState, b = change.nextState;
    if (identical(a.queue, b.queue) &&
        a.current.id == b.current.id &&
        a.repeatMode == b.repeatMode) {
      return;
    }
    if (a.current.id != b.current.id) return; // a new track schedules anew
    scheduleMicrotask(() {
      if (isClosed || !_prepared) return;
      if (_upNext()?.id != _preparedNextId) _prepareNext();
    });
  }

  /// The engine started the prepared song by itself (gapless).
  void _onEngineTransition(Song song) {
    if (isClosed) return;
    _finishListening(abandoned: false, end: ListenEnd.finished);
    _enter(song, trackSlide: -1, startEngine: false);
    _beginListening(song);
    _handledEnd = false;
  }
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
  /// Adds a listen that did not come from this player (Explore previews).
  void recordListening(ListeningEvent event) {
    final cutoff = _clock().subtract(maxEventAge).millisecondsSinceEpoch;
    final events = [
      ...state.events.where((e) => e.startedAt >= cutoff),
      event,
    ];
    emit(state.copyWith(
        events: events.length > maxStoredEvents
            ? events.sublist(events.length - maxStoredEvents)
            : events));
  }

  /// The candidate source that offered an autoplay song, saved with its
  /// listen (docs/RECOMMENDER.md §5.1).
  String? Function(String songId)? pickerOf;

  void _finishListening({required bool abandoned, ListenEnd? end}) {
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
          outcome: outcome,
          end: end,
          source: state.source?.kind,
          picker: state.autoplayIds.contains(song.id)
              ? pickerOf?.call(song.id)
              : null,
          autoplay: state.autoplayIds.contains(song.id))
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
        // An error, or while loading the source being tried next.
        message: snapshot.error ?? snapshot.note ?? ''));
    if (status == PlaybackStatus.playing &&
        _prepareScheduledFor != state.current.id) {
      _prepareScheduledFor = state.current.id;
      _prepareTimer?.cancel();
      _prepareTimer = Timer(prepareDelay, _prepareNext);
    }
    if (status == PlaybackStatus.playing) {
      _trackListening(snapshot.position.inMilliseconds,
          snapshot.duration?.inMilliseconds ?? 0);
    } else {
      // Pauses and buffering must not be counted as listening time.
      _lastPositionMs = -1;
    }
    if (status == PlaybackStatus.ended && !_handledEnd) {
      _handledEnd = true;
      _finishListening(abandoned: false, end: ListenEnd.finished);
      _advanceAfterEnd();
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
    } else if (_nextPlayable() == null &&
        state.repeatMode != QueueRepeat.all) {
      emit(state.copyWith(position: state.current.duration, playing: false));
      _stalledAtEnd = state.autoplay;
      onQueueLow?.call();
    } else {
      _advanceAfterEnd();
    }
  }

  /// Called when few songs are left after the current one, so the owner can
  /// append more (autoplay). Never called on progress ticks.
  void Function()? onQueueLow;

  /// Called when [stopAfterCurrent] paused playback at a track end.
  void Function()? onStoppedAfterCurrent;

  /// How many upcoming songs trigger [onQueueLow].
  static const lowQueueThreshold = 5;
  static const maxHistory = 50;

  /// Playback reached the end with nothing left while autoplay was loading.
  bool _stalledAtEnd = false;

  /// The upcoming order before shuffle, restored when shuffle is turned off.
  List<String>? _unshuffledOrder;

  int get upcomingCount {
    final index = state.queue.indexWhere((song) => song.id == state.current.id);
    return index < 0 ? state.queue.length : state.queue.length - index - 1;
  }

  Song? _nextPlayable() {
    final queue = state.queue;
    final index = queue.indexWhere((song) => song.id == state.current.id);
    for (var i = index + 1; i < queue.length; i++) {
      if (_canPlay(queue[i])) return queue[i];
    }
    return null;
  }

  /// Sleep timer "end of track": pause instead of moving on, once.
  bool get stopAfterCurrent => _stopAfterCurrent;
  bool _stopAfterCurrent = false;
  set stopAfterCurrent(bool value) {
    if (value == _stopAfterCurrent) return;
    _stopAfterCurrent = value;
    if (_prepared) _prepareNext();
  }

  void _advanceAfterEnd() {
    if (_stopAfterCurrent) {
      _stopAfterCurrent = false;
      onStoppedAfterCurrent?.call();
      emit(state.copyWith(playing: false, busy: false));
      return;
    }
    if (state.repeat) {
      play(state.current);
      return;
    }
    final next = _nextPlayable();
    if (next != null) {
      play(next, trackSlide: -1);
      return;
    }
    if (state.repeatMode == QueueRepeat.all) {
      final first = state.queue.where(_canPlay).firstOrNull;
      if (first != null) play(first, trackSlide: -1);
      return;
    }
    // Wait for autoplay; [appendAutoplay] resumes when songs arrive.
    _stalledAtEnd = state.autoplay;
    if (_stalledAtEnd) onQueueLow?.call();
  }

  void _checkQueueLow() {
    if (upcomingCount < lowQueueThreshold) onQueueLow?.call();
  }

  /// [end] says what this does to the song playing now: pressing Next is a
  /// clearer "no" than starting something else.
  void play(Song song,
      {int trackSlide = 0,
      bool fromHistory = false,
      int startAt = 0,
      ListenEnd end = ListenEnd.replaced}) {
    _handledEnd = false;
    _finishListening(abandoned: true, end: end);
    // A song from outside the queue starts a new direction for autoplay.
    if (!state.queue.contains(song)) _newContext();
    final allowed = _canPlay(song);
    if (allowed && _streaming != null) _beginListening(song);
    _enter(song,
        trackSlide: trackSlide,
        fromHistory: fromHistory,
        startAt: startAt,
        allowed: allowed);
  }

  /// Makes [song] current. [startEngine] is false when the engine already
  /// started it (gapless), so nothing is resolved or restarted.
  void _enter(Song song,
      {int trackSlide = 0,
      bool fromHistory = false,
      int startAt = 0,
      bool allowed = true,
      bool startEngine = true}) {
    _stalledAtEnd = false;
    _prepared = false;
    _preparedNextId = null;
    _prepareTimer?.cancel();
    _prepareScheduledFor = startEngine ? null : song.id;
    if (!startEngine) _prepareTimer = Timer(prepareDelay, _prepareNext);
    final playCounts = {...state.playCounts};
    if (allowed && _streaming == null) {
      playCounts[song.id] = (playCounts[song.id] ?? 0) + 1;
    }
    final previous = state.current;
    final history = fromHistory || previous.id == song.id
        ? state.history
        : [
            ...state.history.where((id) => id != previous.id),
            previous.id
          ];
    var queue =
        state.queue.contains(song) ? state.queue : [...state.queue, song];
    // Keep at most [maxHistory] played songs before the current one so a long
    // autoplay session cannot grow the queue (and the saved snapshot) forever.
    final at = queue.indexWhere((x) => x.id == song.id);
    if (at > maxHistory) queue = queue.sublist(at - maxHistory);
    emit(state.copyWith(
        current: song,
        trackSlide: trackSlide,
        position: startAt,
        playing: allowed && (_streaming == null || !startEngine),
        error: !allowed,
        busy: allowed && _streaming != null && startEngine,
        duration: song.duration,
        message: allowed
            ? ''
            : !song.isStream && _streaming != null
                ? 'This preview track has no audio. Search for a song to stream.'
                : 'This track is not available offline.',
        queue: queue,
        userQueued: state.userQueued.contains(song.id)
            ? ({...state.userQueued}..remove(song.id))
            : null,
        history: history.length > maxHistory
            ? history.sublist(history.length - maxHistory)
            : history,
        recentlyPlayed: allowed && _streaming == null
            ? [song.id, ...state.recentlyPlayed.where((id) => id != song.id)]
                .take(12)
                .toList()
            : state.recentlyPlayed,
        playCounts: playCounts));
    if (_streaming != null && startEngine) {
      if (allowed)
        unawaited(_streaming.play(song, startAt: Duration(seconds: startAt)));
      else
        unawaited(_streaming.stop());
    }
    _checkQueueLow();
  }

  /// Starts a new queue from [tracks] (an album, a playlist, search results).
  /// Songs the listener queued and has not heard yet stay right after the
  /// first song; earlier autoplay songs are dropped.
  void startContext(List<Song> tracks,
      {Song? start, QueueSource? source, bool? shuffled}) {
    if (tracks.isEmpty) return;
    final shuffle = shuffled ?? state.shuffle;
    final first = start != null && tracks.any((x) => x.id == start.id)
        ? tracks.firstWhere((x) => x.id == start.id)
        : shuffled == true
            ? tracks[Random().nextInt(tracks.length)]
            : tracks.first;
    final pending = [
      for (final song in state.queue)
        if (state.userQueued.contains(song.id) && song.id != first.id) song
    ];
    final pendingIds = {for (final song in pending) song.id};
    final context = {
      for (final song in tracks)
        if (!pendingIds.contains(song.id)) song.id: song
    }.values.toList();
    final at = context.indexWhere((x) => x.id == first.id);
    var upcoming = [...context.sublist(at + 1)];
    _unshuffledOrder = null;
    if (shuffle) {
      _unshuffledOrder = [
        for (final song in context)
          if (song.id != first.id) song.id
      ];
      upcoming = SmartShuffle.order([
        ...context.sublist(0, at),
        ...upcoming,
      ], _random,
          hoursSinceHeard: _hoursSinceHeard(),
          previousArtist: homeArtistKey(first));
    }
    final before = shuffle ? <Song>[] : context.sublist(0, at);
    _newContext();
    emit(state.copyWith(
        queue: [...before, first, ...pending, ...upcoming],
        shuffle: shuffle,
        source: source,
        clearSource: source == null,
        userQueued: pendingIds,
        autoplayIds: const {}));
    play(first);
  }

  void playCollection(List<Song> tracks,
      {bool shuffled = false, QueueSource? source}) =>
      startContext(tracks, source: source, shuffled: shuffled);

  final Random _random = Random();

  /// Hours since each song was last heard, for shuffle.
  double? Function(Song) _hoursSinceHeard() {
    final now = _clock().millisecondsSinceEpoch;
    final heard = <String, double>{
      for (final event in state.events)
        if (event.qualified && !event.explore)
          event.songId: max(0, now - event.startedAt) /
              Duration.millisecondsPerHour
    };
    return (song) => heard[song.id];
  }

  /// Goes up whenever the listener starts something new, so autoplay knows
  /// to follow it.
  int get contextSerial => _contextSerial;
  int _contextSerial = 0;

  void _newContext() {
    _contextSerial++;
    _pinnedAutoplay.clear();
    _dismissed.clear();
  }

  /// Autoplay songs the listener put in place by hand.
  final Set<String> _pinnedAutoplay = {};

  /// Songs the listener took out of this queue. Autoplay never brings them
  /// back while it lasts.
  Set<String> get dismissed => UnmodifiableSetView(_dismissed);
  final Set<String> _dismissed = {};

  void _dismiss(Iterable<Song> songs) {
    for (final song in songs) {
      _dismissed.add(song.id);
      _pinnedAutoplay.remove(song.id);
    }
  }

  /// The queue without the autoplay songs that may still change: everything
  /// up to the current song, what the listener chose or placed, and the next
  /// song once it is loaded for gapless play. [replaceNext] gives that one
  /// up too (two skips in a row).
  List<Song> settledQueue({bool replaceNext = false}) {
    final current = state.queue.indexWhere((x) => x.id == state.current.id);
    var lastPinned = -1;
    for (var i = current + 1; i < state.queue.length; i++) {
      if (_pinnedAutoplay.contains(state.queue[i].id)) lastPinned = i;
    }
    return [
      for (var i = 0; i < state.queue.length; i++)
        if (i <= current ||
            i <= lastPinned ||
            !state.autoplayIds.contains(state.queue[i].id) ||
            !replaceNext &&
                i == current + 1 &&
                _prepared &&
                _preparedNextId == state.queue[i].id)
          state.queue[i]
    ];
  }

  /// Replaces the changeable part of the queue with [songs], in that order.
  /// Nothing is emitted when the result is what is already there.
  void setAutoplayTail(Iterable<Song> songs, {bool replaceNext = false}) {
    final settled = settledQueue(replaceNext: replaceNext);
    final have = {for (final song in settled) song.id};
    final added = [
      for (final song in songs)
        if (have.add(song.id)) song
    ];
    final queue = [...settled, ...added];
    final same = queue.length == state.queue.length &&
        Iterable<int>.generate(queue.length)
            .every((i) => queue[i].id == state.queue[i].id);
    if (!same) {
      final ids = {for (final song in queue) song.id};
      emit(state.copyWith(queue: queue, autoplayIds: {
        ...state.autoplayIds.where(ids.contains),
        for (final song in added) song.id,
      }));
    }
    _resumeIfStalled();
  }

  void _resumeIfStalled() {
    if (!_stalledAtEnd) return;
    final next = _nextPlayable();
    if (next == null) return;
    _stalledAtEnd = false;
    play(next, trackSlide: -1);
  }

  /// Appends songs the app picked. Duplicates of anything already queued are
  /// ignored. Resumes playback if it had stopped at the end waiting for them.
  void appendAutoplay(Iterable<Song> songs) {
    final have = {for (final song in state.queue) song.id};
    final added = [
      for (final song in songs)
        if (have.add(song.id)) song
    ];
    if (added.isEmpty) return;
    emit(state.copyWith(
        queue: [...state.queue, ...added],
        autoplayIds: {...state.autoplayIds, for (final s in added) s.id}));
    _resumeIfStalled();
  }

  void setAutoplay(bool value) {
    emit(state.copyWith(autoplay: value));
    if (value) _checkQueueLow();
  }

  /// Starts the current song again where it is, resolving its source anew
  /// ("Try another source", docs/PROVIDERS.md).
  void restartCurrent() {
    final streaming = _streaming;
    if (streaming == null) return;
    // Same song, same listen: no history entry and no skip signal.
    emit(state.copyWith(busy: true, error: false));
    unawaited(streaming.play(state.current,
        startAt: Duration(seconds: state.error ? 0 : state.position)));
  }

  void toggle() {
    if (_streaming != null) {
      if (state.error || _streaming.current.track?.id != state.current.id) {
        // A restored song resumes where it was left.
        play(state.current,
            startAt: state.error || state.position < 5 ? 0 : state.position);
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
    if (step < 0) {
      if (state.position > 3) {
        seek(0);
        return;
      }
      // Previous returns to what actually played, when it is still queued.
      final byId = {for (final song in state.queue) song.id: song};
      for (var i = state.history.length - 1; i >= 0; i--) {
        final song = byId[state.history[i]];
        if (song != null && song.id != state.current.id && _canPlay(song)) {
          emit(state.copyWith(history: state.history.sublist(0, i)));
          play(song, trackSlide: 1, fromHistory: true);
          return;
        }
      }
    }
    final index = choices.indexOf(state.current);
    final target = choices[(index + step + choices.length) % choices.length];
    play(target,
        trackSlide: -step.sign,
        end: step > 0 ? ListenEnd.next : ListenEnd.replaced);
  }

  void seek(int position) {
    final target =
        position.clamp(0, max(state.duration, state.current.duration)).toInt();
    emit(state.copyWith(position: target));
    if (_streaming != null)
      unawaited(_streaming.seek(Duration(seconds: target)));
  }

  /// Shuffle reorders what is left to play into a fixed random order (songs
  /// the listener queued stay first). Turning it off restores the order.
  void setShuffle(bool value) {
    if (value == state.shuffle) return;
    final queue = state.queue;
    final index = queue.indexWhere((x) => x.id == state.current.id);
    final head = queue.sublist(0, index + 1);
    final upcoming = queue.sublist(index + 1);
    final queued = [
      for (final song in upcoming)
        if (state.userQueued.contains(song.id)) song
    ];
    final rest = [
      for (final song in upcoming)
        if (!state.userQueued.contains(song.id)) song
    ];
    if (value) {
      _unshuffledOrder = [for (final song in rest) song.id];
      final order = SmartShuffle.order(rest, _random,
          hoursSinceHeard: _hoursSinceHeard(),
          previousArtist:
              homeArtistKey(queued.isEmpty ? state.current : queued.last));
      rest
        ..clear()
        ..addAll(order);
    } else {
      final order = _unshuffledOrder ?? const <String>[];
      final rank = {for (var i = 0; i < order.length; i++) order[i]: i};
      // Songs added after shuffling (autoplay) keep their place at the end.
      final known = rest.where((x) => rank.containsKey(x.id)).toList()
        ..sort((a, b) => rank[a.id]!.compareTo(rank[b.id]!));
      final added = rest.where((x) => !rank.containsKey(x.id));
      rest
        ..clear()
        ..addAll([...known, ...added]);
      _unshuffledOrder = null;
    }
    emit(state.copyWith(
        shuffle: value, queue: [...head, ...queued, ...rest]));
  }

  void setRepeat(bool value) => emit(state.copyWith(
      repeatMode: value ? QueueRepeat.one : QueueRepeat.off));
  void setRepeatMode(QueueRepeat value) {
    emit(state.copyWith(repeatMode: value));
    if (value == QueueRepeat.off) _checkQueueLow();
  }

  /// Off → all → one → off.
  void cycleRepeat() => setRepeatMode(QueueRepeat
      .values[(state.repeatMode.index + 1) % QueueRepeat.values.length]);
  void selectDevice(String value) => emit(state.copyWith(device: value));
  void fail() {
    _finishListening(abandoned: false);
    if (_streaming != null) unawaited(_streaming.stop());
    emit(state.copyWith(error: true, playing: false, busy: false));
  }

  /// Play next puts [song] right after the current one; Add to queue puts it
  /// after the other songs the listener queued, before the rest.
  void addToQueue(Song song, {bool next = false}) {
    if (song.id == state.current.id && state.queue.contains(song)) return;
    final queue = state.queue.where((x) => x.id != song.id).toList();
    final current = queue.indexWhere((x) => x.id == state.current.id);
    var at = current + 1;
    if (!next) {
      while (at < queue.length && state.userQueued.contains(queue[at].id)) {
        at++;
      }
    }
    queue.insert(at.clamp(0, queue.length), song);
    emit(state.copyWith(
        queue: queue,
        userQueued: {...state.userQueued, song.id},
        autoplayIds: state.autoplayIds.contains(song.id)
            ? ({...state.autoplayIds}..remove(song.id))
            : null));
  }

  void replaceQueue(List<Song> queue) {
    final ids = {for (final song in queue) song.id};
    emit(state.copyWith(
        queue: queue,
        userQueued: state.userQueued.where(ids.contains).toSet(),
        autoplayIds: state.autoplayIds.where(ids.contains).toSet()));
  }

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

  /// Reorders one section of the upcoming queue (Next in queue, Next from,
  /// Autoplay): [ids] is that section's new order. Other songs keep their
  /// slots, so sections never mix.
  void reorderSection(List<String> ids) {
    _pinMoved(ids);
    final wanted = ids.toSet();
    final byId = {for (final song in state.queue) song.id: song};
    final ordered = ids.map((id) => byId[id]).whereType<Song>().iterator;
    final current = state.queue.indexWhere((x) => x.id == state.current.id);
    replaceQueue([
      for (var i = 0; i < state.queue.length; i++)
        if (i > current && wanted.contains(state.queue[i].id))
          (ordered..moveNext()).current
        else
          state.queue[i]
    ]);
  }

  /// Dragging an autoplay song pins it, so later re-ranking leaves it, and
  /// what comes before it, alone.
  void _pinMoved(List<String> ids) {
    if (!ids.any(state.autoplayIds.contains)) return;
    final wanted = ids.toSet();
    final current = state.queue.indexWhere((x) => x.id == state.current.id);
    final before = [
      for (final song in state.queue.skip(current + 1))
        if (wanted.contains(song.id)) song.id
    ];
    if (before.length != ids.length) return;
    var first = 0, last = ids.length - 1;
    while (first < ids.length && before[first] == ids[first]) {
      first++;
    }
    if (first > last) return;
    while (before[last] == ids[last]) {
      last--;
    }
    // One song moved: down when the next one slid into its old place.
    _pinnedAutoplay.add(before[first + 1 > last ? last : first + 1] == ids[first]
        ? ids[last]
        : ids[first]);
  }

  /// Undo for a queue edit: puts back an earlier queue and its sections
  /// while the same song is playing.
  void restoreQueue(PlaybackState before) {
    if (before.current.id != state.current.id) return;
    for (final song in before.queue) {
      _dismissed.remove(song.id);
    }
    emit(state.copyWith(
        queue: before.queue,
        userQueued: before.userQueued,
        autoplayIds: before.autoplayIds));
  }

  /// Removes upcoming songs matching [test] (for example an artist the
  /// listener does not want), then refills if autoplay is on.
  void removeUpcomingWhere(bool Function(Song song) test) {
    final current = state.queue.indexWhere((x) => x.id == state.current.id);
    _dismiss(state.queue.skip(current + 1).where(test).toList());
    replaceQueue([
      for (var i = 0; i < state.queue.length; i++)
        if (i <= current || !test(state.queue[i])) state.queue[i]
    ]);
    _checkQueueLow();
  }

  /// Clears everything after the current song. Autoplay refills it when on.
  void clearUpcoming() {
    final index = state.queue.indexWhere((x) => x.id == state.current.id);
    _dismiss(state.queue.skip(index + 1).toList());
    replaceQueue(index < 0 ? [state.current] : state.queue.sublist(0, index + 1));
    _checkQueueLow();
  }

  void moveInQueue(Song song, int delta) {
    final queue = [...state.queue];
    final at = queue.indexOf(song);
    if (at < 0) return;
    queue.removeAt(at);
    queue.insert((at + delta).clamp(0, queue.length), song);
    replaceQueue(queue);
  }

  void removeFromQueue(int index) {
    if (index < 0 || index >= state.queue.length) return;
    final queue = [...state.queue];
    final removed = queue.removeAt(index);
    if (removed.id != state.current.id) _dismiss([removed]);
    replaceQueue(queue);
    if (removed.id == state.current.id && (state.playing || state.busy)) {
      if (queue.isEmpty) {
        _finishListening(abandoned: true);
        if (_streaming != null) unawaited(_streaming.stop());
        emit(state.copyWith(playing: false, position: 0));
      } else {
        play(queue[index.clamp(0, queue.length - 1)]);
      }
    } else {
      _checkQueueLow();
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
        duration: restoredCurrent?.duration,
        shuffle: data['shuffle'] as bool?,
        repeatMode: QueueRepeat.values
                .where((mode) => mode.name == data['repeatMode'])
                .firstOrNull ??
            (data['repeat'] == true ? QueueRepeat.one : QueueRepeat.off),
        autoplay: data['autoplay'] is bool ? data['autoplay'] as bool : null,
        source: QueueSource.tryParse(data['queueSource']),
        clearSource: data['queueSource'] == null,
        userQueued: _restoredIds(data['userQueued'], queue),
        autoplayIds: _restoredIds(data['autoplayQueued'], queue),
        history: (data['playbackHistory'] as List? ?? const [])
            .whereType<String>()
            .toList(),
        position: _restoredPosition(data, restoredCurrent),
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

  static Set<String> _restoredIds(Object? raw, List<Song> queue) {
    if (raw is! List) return const {};
    final ids = {for (final song in queue) song.id};
    return raw.whereType<String>().where(ids.contains).toSet();
  }

  /// Resume point for the restored song, in seconds; 0 when unknown.
  static int _restoredPosition(Map<String, dynamic> data, Song? current) {
    final raw = data['playbackPosition'];
    if (current == null || raw is! num || !raw.isFinite || raw <= 0) return 0;
    final limit = current.duration > 0 ? current.duration - 5 : raw.toInt();
    return raw.toInt().clamp(0, max(0, limit)).toInt();
  }

  /// Persistence fields for the queue model (all optional on restore).
  Map<String, Object> get persistedQueue => {
        'repeatMode': state.repeatMode.name,
        'autoplay': state.autoplay,
        if (state.source != null) 'queueSource': state.source!.toJson(),
        'userQueued': state.userQueued.toList(),
        'autoplayQueued': state.autoplayIds.toList(),
        'playbackHistory': state.history,
        'playbackPosition': state.position,
      };

  void stopClock() {
    _timer?.cancel();
    _prepareTimer?.cancel();
  }
  @override
  Future<void> close() {
    stopClock();
    _finishListening(abandoned: false, end: ListenEnd.stopped);
    unawaited(_streamSubscription?.cancel());
    unawaited(_transitionSubscription?.cancel());
    _streaming?.dispose();
    return super.close();
  }
}

typedef PlaybackCubit = PlaybackViewModel;
