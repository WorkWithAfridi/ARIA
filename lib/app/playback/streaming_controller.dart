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
  Timer? _deadline;
  Timer? _seekTimer;
  Duration? _pendingSeek;
  bool _bufferingAfterSeek = false;
  List<AudioSourceCandidate> _sources = const [];
  static const _playbackLimit = Duration(seconds: 22);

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

  /// Plays [track], optionally from [startAt] (a restored resume point).
  Future<void> play(Song track, {Duration startAt = Duration.zero}) {
    _seekTimer?.cancel();
    _seekTimer = null;
    _pendingSeek = null;
    _bufferingAfterSeek = false;
    _retried = false;
    _sources = const [];
    _track = track;
    _position = startAt;
    _duration = null;
    _beginDeadline();
    return _start(track);
  }

  void _beginDeadline() {
    _deadline?.cancel();
    _deadline = Timer(_playbackLimit, () {
      _deadline = null;
      ++_generation;
      _fail('Playback timed out');
      unawaited(_stopEngine());
    });
  }

  Future<void> _start(Song track, {bool refreshing = false}) async {
    final generation = ++_generation;
    final position = _position;
    _status = PlaybackStatus.loading;
    _error = null;
    _emit();

    try {
      final transport = engine;
      if (transport is TransitionAudioEngine) {
        await transport.beginTransition();
      } else {
        await transport.stop();
      }
      if (_closed || generation != _generation) return;
      final provider = resolver;
      final sources =
          await (refreshing && provider is RefreshablePlaybackResolver
                  ? provider.resolveFresh(track, _sources)
                  : provider.resolve(track))
              .timeout(const Duration(seconds: 17));
      if (_closed || generation != _generation) return;
      if (sources.isEmpty) throw StateError('No playable audio source.');
      _sources = sources;
      _status = PlaybackStatus.buffering;
      _emit();
      final player = engine;
      if (player is PositionedAudioEngine && position > Duration.zero) {
        await player.playAt(sources,
            generation: generation, position: position);
      } else {
        await player.play(sources, generation: generation);
      }
    } catch (error) {
      if (_closed || generation != _generation) return;
      _recover(sanitizeError(error));
    }
  }

  void _onSnapshot(PlaybackSnapshot snapshot) {
    if (_closed ||
        snapshot.generation != _generation ||
        _status == PlaybackStatus.error) return;
    if (snapshot.error != null) {
      _position = snapshot.position;
      _recover(snapshot.error!);
      return;
    }
    final pendingSeek = _pendingSeek;
    if (pendingSeek != null && snapshot.status == PlaybackStatus.buffering) {
      _bufferingAfterSeek = true;
      return;
    }
    if (pendingSeek != null &&
        (snapshot.position - pendingSeek).abs() <=
            const Duration(milliseconds: 900)) {
      _pendingSeek = null;
      _seekTimer?.cancel();
      _seekTimer = null;
    }
    _status = snapshot.status;
    _position = _pendingSeek ?? snapshot.position;
    _duration = snapshot.duration;
    if (snapshot.status == PlaybackStatus.playing ||
        snapshot.status == PlaybackStatus.ended ||
        snapshot.status == PlaybackStatus.paused) {
      _deadline?.cancel();
      _deadline = null;
    } else if (snapshot.status == PlaybackStatus.buffering &&
        _deadline == null) {
      _beginDeadline();
    }
    _emit();
  }

  void _recover(String reason) {
    final track = _track;
    // The resolver already checks multiple profiles. Refresh only after a URL
    // reached the player and subsequently failed.
    if (!_retried && track != null && _sources.isNotEmpty) {
      _retried = true;
      if (_deadline == null) _beginDeadline();
      unawaited(_start(track, refreshing: true));
      return;
    }
    _fail(reason);
    unawaited(_stopEngine());
  }

  void _fail(String reason) {
    _deadline?.cancel();
    _deadline = null;
    _status = PlaybackStatus.error;
    _error = reason;
    _emit();
  }

  Future<void> stop() async {
    ++_generation;
    _deadline?.cancel();
    _deadline = null;
    _seekTimer?.cancel();
    _seekTimer = null;
    _pendingSeek = null;
    _bufferingAfterSeek = false;
    _sources = const [];
    _track = null;
    _status = PlaybackStatus.idle;
    _position = Duration.zero;
    _duration = null;
    _error = null;
    _emit();
    await _stopEngine();
  }

  Future<void> _stopEngine() async {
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
    _pendingSeek = position;
    _bufferingAfterSeek = false;
    _position = position;
    _seekTimer?.cancel();
    _emit();
    _seekTimer = Timer(const Duration(milliseconds: 1400), () {
      _seekTimer = null;
      if (_pendingSeek == null || _closed) return;
      _pendingSeek = null;
      if (_bufferingAfterSeek) _status = PlaybackStatus.buffering;
      _emit();
    });
    try {
      await engine.seek(position);
    } catch (error) {
      _pendingSeek = null;
      _seekTimer?.cancel();
      _seekTimer = null;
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
    _deadline?.cancel();
    _seekTimer?.cancel();
    _generation++;
    unawaited(_subscription?.cancel());
    unawaited(_states.close());
  }
}
