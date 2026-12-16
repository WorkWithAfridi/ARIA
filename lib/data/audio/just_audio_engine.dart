part of '../../app/app.dart';

/// just_audio adapter. All provider details stay outside this class.
class JustAudioEngine implements AudioEngine {
  JustAudioEngine() {
    _player = ja.AudioPlayer(
        audioPipeline: ja.AudioPipeline(androidAudioEffects: [_equalizer]));
    _stateSubscription = _player.playerStateStream.listen(_onState);
    _positionSubscription = _player.positionStream.listen(_onPosition);
    _durationSubscription = _player.durationStream.listen(_onDuration);
    _errorSubscription = _player.errorStream.listen(_onPlayerError);
  }

  late final ja.AudioPlayer _player;
  final ja.AndroidEqualizer _equalizer = ja.AndroidEqualizer();
  bool _loaded = false, _eqEnabled = false;
  bool _recoveringSource = false;
  bool _activeRequest = false;
  List<AudioSourceCandidate> _sources = const [];
  int _sourceIndex = -1;
  List<double> _bands = const [0, 0, 0, 0, 0];
  int _eqGeneration = 0;
  bool get supportsEqualizer =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  void updateEqualizer(bool enabled, List<double> bands) {
    _eqEnabled = enabled;
    _bands = List.of(bands);
    if (_loaded) unawaited(_applyEqualizer());
  }

  Future<void> _applyEqualizer() async {
    if (!supportsEqualizer || _closed) return;
    final generation = ++_eqGeneration;
    try {
      await _equalizer.setEnabled(_eqEnabled);
      if (!_eqEnabled) return;
      final parameters = await _equalizer.parameters;
      const frequencies = [60, 230, 1000, 4000, 16000];
      for (final band in parameters.bands) {
        if (_closed || generation != _eqGeneration) return;
        var nearest = 0;
        for (var i = 1; i < frequencies.length; i++) {
          if ((log(band.centerFrequency / frequencies[i])).abs() <
              (log(band.centerFrequency / frequencies[nearest])).abs())
            nearest = i;
        }
        await band.setGain(_bands[nearest]
            .clamp(parameters.minDecibels, parameters.maxDecibels)
            .toDouble());
      }
    } catch (_) {
      /* Some Android outputs do not expose an equalizer. Keep audio playing. */
    }
  }

  final StreamController<PlaybackSnapshot> _snapshots =
      StreamController<PlaybackSnapshot>.broadcast();
  StreamSubscription<ja.PlayerState>? _stateSubscription;
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<Duration?>? _durationSubscription;
  StreamSubscription<ja.PlayerException>? _errorSubscription;

  int _generation = 0, _operation = 0;
  PlaybackStatus _status = PlaybackStatus.idle;
  Duration _position = Duration.zero;
  Duration? _duration;
  String? _error;
  bool _closed = false;

  @override
  Stream<PlaybackSnapshot> get snapshots => _snapshots.stream;

  void _emit() {
    if (_closed || _snapshots.isClosed) return;
    _snapshots.add(
      PlaybackSnapshot(
        generation: _generation,
        status: _status,
        position: _position,
        duration: _duration,
        error: _error,
      ),
    );
  }

  void _onState(ja.PlayerState state) {
    if (_recoveringSource && state.processingState == ja.ProcessingState.idle)
      return;
    if (state.processingState == ja.ProcessingState.completed) {
      _activeRequest = false;
      _status = PlaybackStatus.ended;
    } else if (state.processingState == ja.ProcessingState.loading ||
        state.processingState == ja.ProcessingState.buffering) {
      _status = PlaybackStatus.buffering;
    } else if (state.processingState == ja.ProcessingState.idle) {
      _status = PlaybackStatus.idle;
    } else {
      _status = state.playing ? PlaybackStatus.playing : PlaybackStatus.paused;
    }
    _emit();
  }

  void _onPosition(Duration position) {
    _position = position;
    _emit();
  }

  void _onDuration(Duration? duration) {
    _duration = duration;
    _emit();
  }

  void _onPlayerError(ja.PlayerException error) {
    if (error is ja.PlayerInterruptedException) return;
    if (_closed || !_activeRequest || _sources.isEmpty) return;
    unawaited(_tryNextSource(error, _operation, _generation));
  }

  Future<void> _tryNextSource(
      Object cause, int operation, int generation) async {
    if (_closed ||
        !_activeRequest ||
        _recoveringSource ||
        operation != _operation) return;
    _recoveringSource = true;
    final resumePosition = _position;
    var lastError = cause;
    try {
      for (var index = _sourceIndex + 1; index < _sources.length; index++) {
        if (_closed || operation != _operation || generation != _generation) {
          return;
        }
        _sourceIndex = index;
        _status = PlaybackStatus.buffering;
        _error = null;
        _emit();
        try {
          await _player.stop();
          if (_closed || operation != _operation || generation != _generation)
            return;
          await _player
              .setUrl(_sources[index].uri.toString(), preload: true)
              .timeout(const Duration(seconds: 10));
          if (_closed || operation != _operation || generation != _generation)
            return;
          if (resumePosition > Duration.zero) {
            await _player.seek(resumePosition);
          }
          _loaded = true;
          unawaited(_applyEqualizer());
          _status = PlaybackStatus.buffering;
          _position = resumePosition;
          _duration = _player.duration;
          _emit();
          unawaited(_player.play().catchError((Object error) {
            if (!_closed && error is! ja.PlayerInterruptedException) {
              unawaited(_tryNextSource(error, operation, generation));
            }
          }));
          return;
        } catch (error) {
          lastError = error;
        }
      }
      if (_closed || operation != _operation || generation != _generation)
        return;
      _error = sanitizeError(lastError);
      _activeRequest = false;
      _status = PlaybackStatus.error;
      _emit();
    } finally {
      _recoveringSource = false;
    }
  }

  @override
  Future<void> play(
    List<AudioSourceCandidate> sources, {
    required int generation,
  }) async {
    final operation = ++_operation;
    _generation = generation;
    _activeRequest = false;
    _recoveringSource = false;
    _sources = List.of(sources);
    _sourceIndex = -1;
    _error = null;
    _position = Duration.zero;
    _duration = null;
    // Stop the previous track first so no two sources can overlap.
    await _player.stop();
    if (_closed || operation != _operation || generation != _generation) return;
    _activeRequest = true;
    _status = PlaybackStatus.buffering;
    _emit();

    Object? lastError;
    for (var index = 0; index < _sources.length; index++) {
      if (_closed || operation != _operation || generation != _generation)
        return;
      _sourceIndex = index;
      try {
        await _player
            .setUrl(_sources[index].uri.toString(), preload: true)
            .timeout(const Duration(seconds: 10));
        _loaded = true;
        unawaited(_applyEqualizer());
        if (_closed || operation != _operation || generation != _generation)
          return;
        // play() completes on pause/stop/end, not immediately; errors are
        // delivered on errorStream, which is subscribed above.
        unawaited(
          _player.play().catchError((Object e) {
            if (generation == _generation &&
                operation == _operation &&
                !_closed &&
                e is! ja.PlayerInterruptedException) {
              unawaited(_tryNextSource(e, operation, generation));
            }
          }),
        );
        return;
      } catch (error) {
        lastError = error;
      }
    }
    if (_closed || operation != _operation || generation != _generation) return;
    _error = sanitizeError(lastError ?? StateError('No playable source.'));
    _activeRequest = false;
    _status = PlaybackStatus.error;
    _emit();
    throw lastError ?? StateError('No playable audio source.');
  }

  @override
  Future<void> pause() async {
    _activeRequest = false;
    await _player.pause();
  }

  @override
  Future<void> resume() async {
    _activeRequest = true;
    // play() completes only on pause/stop/end, so it must not be awaited here.
    unawaited(
      _player.play().catchError((Object e) {
        if (!_closed && e is! ja.PlayerInterruptedException) {
          unawaited(_tryNextSource(e, _operation, _generation));
        }
      }),
    );
  }

  @override
  Future<void> stop() async {
    ++_operation;
    _activeRequest = false;
    _sources = const [];
    _sourceIndex = -1;
    await _player.stop();
    _position = Duration.zero;
    _duration = null;
    _error = null;
    _status = PlaybackStatus.idle;
    _emit();
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> dispose() async {
    _closed = true;
    await _stateSubscription?.cancel();
    await _positionSubscription?.cancel();
    await _durationSubscription?.cancel();
    await _errorSubscription?.cancel();
    await _snapshots.close();
    await _player.dispose();
  }
}
