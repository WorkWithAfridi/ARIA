part of '../../app/app.dart';

/// Android stream player using MediaKit's native demuxer and large network
/// buffer, with candidate failover retained from the shared audio contract.
class MediaKitAudioEngine implements PositionedAudioEngine {
  MediaKitAudioEngine() {
    mk.MediaKit.ensureInitialized();
    _player = mk.Player(
      configuration: const mk.PlayerConfiguration(
        bufferSize: 64 * 1024 * 1024,
      ),
    );
    _subscriptions.add(_player.stream.playing.listen((playing) {
      if (_closed) return;
      if (playing &&
          _sourceIndex >= 0 &&
          _reportedSuccessIndex != _sourceIndex) {
        _reportedSuccessIndex = _sourceIndex;
        unawaited(
            MetrolistPlatform.reportPlaybackSuccess(_sources[_sourceIndex]));
      }
      _status = playing ? PlaybackStatus.playing : PlaybackStatus.paused;
      if (playing) {
        _position = _player.state.position;
        _duration = _player.state.duration;
        _cancelWatchdog();
      } else if (_active) {
        _status = PlaybackStatus.buffering;
        _watchBuffering();
      }
      _emit();
    }));
    _subscriptions.add(_player.stream.buffering.listen((buffering) {
      if (_closed || !_active) return;
      if (buffering) {
        _status = PlaybackStatus.buffering;
        _watchBuffering();
      } else {
        _cancelWatchdog();
        _status = _player.state.playing
            ? PlaybackStatus.playing
            : PlaybackStatus.paused;
      }
      _emit();
    }));
    _subscriptions.add(_player.stream.position.listen((position) {
      if (_closed) return;
      _position = position;
      _emit();
    }));
    _subscriptions.add(_player.stream.duration.listen((duration) {
      if (_closed) return;
      _duration = duration;
      _emit();
    }));
    _subscriptions.add(_player.stream.completed.listen((completed) {
      if (!_closed && completed) {
        _active = false;
        _cancelWatchdog();
        _status = PlaybackStatus.ended;
        _emit();
      }
    }));
    _subscriptions.add(_player.stream.error.listen((error) {
      if (!_closed && _active && error.isNotEmpty) {
        _loadNext(_operation, _position, StateError(error));
      }
    }));
  }

  late final mk.Player _player;
  final _snapshots = StreamController<PlaybackSnapshot>.broadcast();
  final List<StreamSubscription<Object?>> _subscriptions = [];
  List<AudioSourceCandidate> _sources = const [];
  int _generation = 0;
  int _operation = 0;
  int _sourceIndex = -1;
  int _reportedSuccessIndex = -1;
  Duration _position = Duration.zero;
  Duration? _duration;
  PlaybackStatus _status = PlaybackStatus.idle;
  String? _error;
  bool _active = false;
  bool _loading = false;
  bool _closed = false;
  Timer? _watchdog;

  @override
  Stream<PlaybackSnapshot> get snapshots => _snapshots.stream;

  void _emit() {
    if (!_closed && !_snapshots.isClosed) {
      _snapshots.add(PlaybackSnapshot(
        generation: _generation,
        status: _status,
        position: _position,
        duration: _duration,
        error: _error,
      ));
    }
  }

  void _cancelWatchdog() {
    _watchdog?.cancel();
    _watchdog = null;
  }

  void _watchBuffering() {
    if (_watchdog != null || !_active) return;
    final operation = _operation;
    _watchdog = Timer(const Duration(seconds: 15), () {
      _watchdog = null;
      if (operation == _operation) {
        _loadNext(operation, _position,
            TimeoutException('The audio stream stopped buffering.'));
      }
    });
  }

  Future<void> _loadNext(
      int operation, Duration position, Object lastError) async {
    if (_closed || operation != _operation || _loading || !_active) return;
    _loading = true;
    _cancelWatchdog();
    _status = PlaybackStatus.buffering;
    _emit();
    while (!_closed && operation == _operation && _active) {
      if (++_sourceIndex >= _sources.length) {
        _loading = false;
        _active = false;
        _status = PlaybackStatus.error;
        _error = sanitizeError(lastError);
        _emit();
        return;
      }
      final source = _sources[_sourceIndex];
      try {
        await _player.stop().timeout(const Duration(seconds: 5));
        if (_closed || operation != _operation) return;
        await _player
            .open(
                mk.Media(source.uri.toString(),
                    httpHeaders:
                        source.headers.isEmpty ? null : source.headers),
                play: false)
            .timeout(const Duration(seconds: 8));
        if (_closed || operation != _operation) return;
        if (position > Duration.zero) await _player.seek(position);
        _position = position;
        _duration = _player.state.duration;
        _loading = false;
        await _player.play();
        _watchBuffering();
        return;
      } catch (error) {
        unawaited(MetrolistPlatform.reportPlaybackFailure(
          source,
          httpStatus: MetrolistPlatform.httpStatusFrom(error),
        ));
        lastError = error;
      }
    }
    if (!_closed && operation == _operation) _loading = false;
  }

  @override
  Future<void> play(List<AudioSourceCandidate> sources,
          {required int generation}) =>
      playAt(sources, generation: generation, position: Duration.zero);

  @override
  Future<void> playAt(List<AudioSourceCandidate> sources,
      {required int generation, required Duration position}) {
    _operation++;
    _generation = generation;
    _sources = List.of(sources);
    _sourceIndex = -1;
    _reportedSuccessIndex = -1;
    _position = position;
    _duration = null;
    _error = null;
    _active = true;
    _loading = false;
    return _loadNext(_operation, position, StateError('No playable source'));
  }

  @override
  Future<void> pause() async {
    _active = false;
    _cancelWatchdog();
    await _player.pause();
  }

  @override
  Future<void> resume() async {
    _active = true;
    await _player.play();
  }

  @override
  Future<void> stop() async {
    ++_operation;
    _active = false;
    _loading = false;
    _cancelWatchdog();
    _sources = const [];
    _sourceIndex = -1;
    _position = Duration.zero;
    _duration = null;
    _error = null;
    _status = PlaybackStatus.idle;
    _emit();
    await _player.stop().timeout(const Duration(seconds: 5));
  }

  @override
  Future<void> seek(Duration position) async {
    _position = position;
    await _player.seek(position);
  }

  @override
  Future<void> dispose() async {
    _closed = true;
    _cancelWatchdog();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _player.dispose();
    await _snapshots.close();
  }
}
