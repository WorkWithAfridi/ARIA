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
    if (state.processingState == ja.ProcessingState.completed) {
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
    _error = 'Player error ${error.code}';
    _status = PlaybackStatus.error;
    _emit();
  }

  @override
  Future<void> play(
    List<AudioSourceCandidate> sources, {
    required int generation,
  }) async {
    final operation = ++_operation;
    _generation = generation;
    _error = null;
    _position = Duration.zero;
    _duration = null;
    // Stop the previous track first so no two sources can overlap.
    await _player.stop();
    if (_closed || operation != _operation || generation != _generation) return;
    _status = PlaybackStatus.buffering;
    _emit();

    Object? lastError;
    for (final source in sources) {
      if (_closed || operation != _operation || generation != _generation)
        return;
      try {
        await _player.setUrl(source.uri.toString(), preload: true);
        _loaded = true;
        unawaited(_applyEqualizer());
        if (_closed || operation != _operation || generation != _generation)
          return;
        // play() completes on pause/stop/end, not immediately; errors are
        // delivered on errorStream, which is subscribed above.
        unawaited(
          _player.play().catchError((Object e) {
            if (generation == _generation && !_closed) {
              if (e is ja.PlayerException) _onPlayerError(e);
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
    _status = PlaybackStatus.error;
    _emit();
    throw lastError ?? StateError('No playable audio source.');
  }

  @override
  Future<void> pause() async {
    await _player.pause();
  }

  @override
  Future<void> resume() async {
    // play() completes only on pause/stop/end, so it must not be awaited here.
    unawaited(
      _player.play().catchError((Object e) {
        if (!_closed && e is ja.PlayerException) _onPlayerError(e);
      }),
    );
  }

  @override
  Future<void> stop() async {
    ++_operation;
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
