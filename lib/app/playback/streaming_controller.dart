part of '../app.dart';

/// Ui-facing state for the compact player bar.
class StreamingPlaybackState {
  const StreamingPlaybackState({
    this.track,
    this.status = PlaybackStatus.idle,
    this.position = Duration.zero,
    this.duration,
    this.error,
  });

  final Song? track;
  final PlaybackStatus status;
  final Duration position;
  final Duration? duration;
  final String? error;

  bool get busy =>
      status == PlaybackStatus.loading || status == PlaybackStatus.buffering;
}

/// Owns play requests, stale-response guards, retry and error presentation.
class StreamingPlaybackController {
  StreamingPlaybackController(this.resolver, this.engine) {
    _subscription = engine.snapshots.listen(_onSnapshot);
  }

  final PlaybackResolver resolver;
  final AudioEngine engine;

  final StreamController<StreamingPlaybackState> _states =
      StreamController<StreamingPlaybackState>.broadcast();
  StreamSubscription<PlaybackSnapshot>? _subscription;
  Stream<StreamingPlaybackState> get states => _states.stream;

  int _generation = 0;
  Song? _track;
  PlaybackStatus _status = PlaybackStatus.idle;
  Duration _position = Duration.zero;
  Duration? _duration;
  String? _error;
  bool _retried = false;
  bool _closed = false;

  StreamingPlaybackState get current => StreamingPlaybackState(
        track: _track,
        status: _status,
        position: _position,
        duration: _duration,
        error: _error,
      );

  void _emit() {
    if (!_closed && !_states.isClosed) _states.add(current);
  }

  Future<void> play(Song track, {bool refreshing = false}) async {
    final generation = ++_generation;
    if (!refreshing) _retried = false;
    _track = track;
    _status = PlaybackStatus.loading;
    _position = Duration.zero;
    _duration = null;
    _error = null;
    _emit();

    try {
      await engine.stop();
      if (_closed || generation != _generation) return;
      final sources =
          await resolver.resolve(track).timeout(const Duration(seconds: 35));
      if (_closed || generation != _generation) return;
      _status = PlaybackStatus.buffering;
      _emit();
      await engine.play(sources, generation: generation);
    } catch (error) {
      if (_closed || generation != _generation) return;
      if (!_retried && _track != null) {
        _retried = true;
        unawaited(play(_track!, refreshing: true));
        return;
      }
      _fail(sanitizeError(error));
    }
  }

  void _onSnapshot(PlaybackSnapshot snapshot) {
    if (_closed || snapshot.generation != _generation) return;
    if (snapshot.error != null) {
      // A source can expire between resolution and load. Refresh exactly once.
      if (!_retried && _track != null) {
        _retried = true;
        unawaited(play(_track!, refreshing: true));
        return;
      }
      _fail(snapshot.error!);
      return;
    }
    _status = snapshot.status;
    _position = snapshot.position;
    _duration = snapshot.duration;
    if (snapshot.status == PlaybackStatus.idle) _error = null;
    _emit();
  }

  void _fail(String reason) {
    _status = PlaybackStatus.error;
    _error = reason;
    _emit();
  }

  Future<void> stop() async {
    ++_generation;
    _track = null;
    _status = PlaybackStatus.idle;
    _position = Duration.zero;
    _duration = null;
    _error = null;
    _emit();
    try {
      await engine.stop();
    } catch (_) {}
  }

  Future<void> toggle() async {
    try {
      if (_status == PlaybackStatus.playing) {
        await engine.pause();
      } else if (_status == PlaybackStatus.paused) {
        await engine.resume();
      } else if (_status == PlaybackStatus.ended && _track != null) {
        await play(_track!);
      }
    } catch (error) {
      if (!_closed) _fail(sanitizeError(error));
    }
  }

  Future<void> seek(Duration position) async {
    try {
      await engine.seek(position);
    } catch (error) {
      _fail(sanitizeError(error));
    }
  }

  void clearError() {
    _error = null;
    if (_status == PlaybackStatus.error) _status = PlaybackStatus.idle;
    _emit();
  }

  void dispose() {
    _closed = true;
    _generation++;
    unawaited(_subscription?.cancel());
    unawaited(_states.close());
  }
}
