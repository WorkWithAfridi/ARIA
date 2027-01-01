part of '../../app/app.dart';

/// just_audio adapter. All provider details stay outside this class.
class JustAudioEngine
    implements PositionedAudioEngine, EqualizerAudioEngine, VolumeAudioEngine {
  JustAudioEngine() {
    _player = ja.AudioPlayer(
      audioLoadConfiguration: const ja.AudioLoadConfiguration(
        androidLoadControl: ja.AndroidLoadControl(
          bufferForPlaybackDuration: Duration(milliseconds: 750),
          bufferForPlaybackAfterRebufferDuration: Duration(seconds: 2),
        ),
      ),
      audioPipeline: supportsEqualizer
          ? ja.AudioPipeline(androidAudioEffects: [_equalizer])
          : null,
    );
    _stateSubscription = _player.playerStateStream.listen(_onState);
    _positionSubscription = _player.positionStream.listen(_onPosition);
    _durationSubscription = _player.durationStream.listen(_onDuration);
    _errorSubscription = _player.errorStream.listen(_onPlayerError);
  }

  late final ja.AudioPlayer _player;
  final ja.AndroidEqualizer _equalizer = ja.AndroidEqualizer();
  bool _loaded = false, _eqEnabled = false;
  bool _loadingSource = false;
  bool _activeRequest = false;
  Timer? _bufferingWatchdog;
  List<AudioSourceCandidate> _sources = const [];
  int _sourceIndex = -1;
  List<double> _bands = const [0, 0, 0, 0, 0];
  int _eqGeneration = 0;
  bool get supportsEqualizer =>
      Features.current.has(Feature.equalizer);
  AudioEqualizerSettings _eqSettings =
      AudioEqualizerSettings(enabled: true, bands: const [0, 0, 0, 0, 0]);
  final _eqStatuses = StreamController<EqualizerProcessingStatus>.broadcast();
  EqualizerProcessingStatus _eqStatus = EqualizerProcessingStatus.idle;
  @override
  Stream<EqualizerProcessingStatus> get equalizerStatuses => _eqStatuses.stream;
  void _setEqStatus(EqualizerProcessingStatus value) {
    if (_closed || _eqStatus == value) return;
    _eqStatus = value;
    _eqStatuses.add(value);
  }

  @override
  void updateEqualizer(AudioEqualizerSettings settings) {
    _eqSettings = settings;
    _eqEnabled = settings.enabled;
    _bands = List.of(settings.bands);
    if (_loaded) unawaited(_applyEqualizer());
  }

  Future<void> _applyEqualizer() async {
    if (!supportsEqualizer || _closed) return;
    final generation = ++_eqGeneration;
    try {
      await _equalizer.setEnabled(_eqEnabled);
      if (_closed || generation != _eqGeneration) return;
      await _player.setVolume(_eqSettings.volume);
      if (!_eqEnabled) {
        _setEqStatus(EqualizerProcessingStatus.bypassed);
        return;
      }
      final parameters = await _equalizer.parameters;
      for (final band in parameters.bands) {
        if (_closed || generation != _eqGeneration) return;
        await band.setGain(AudioEqualizerSettings.gainAt(
                _bands, band.centerFrequency.toDouble())
            .clamp(parameters.minDecibels, parameters.maxDecibels)
            .toDouble());
      }
      if (_closed || generation != _eqGeneration) return;
      _setEqStatus(EqualizerProcessingStatus.active);
    } catch (_) {
      if (_closed || generation != _eqGeneration) return;
      try {
        await _player.setVolume(1);
      } catch (_) {
        // The player may have been disposed while the effect failed.
      }
      if (_closed || generation != _eqGeneration) return;
      _setEqStatus(EqualizerProcessingStatus.unavailable);
      // Audio-effect failure must not stop playback.
    }
  }

  final StreamController<PlaybackSnapshot> _snapshots =
      StreamController<PlaybackSnapshot>.broadcast();
  StreamSubscription<ja.PlayerState>? _stateSubscription;
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<Duration?>? _durationSubscription;
  StreamSubscription<ja.PlayerException>? _errorSubscription;

  int _generation = 0, _operation = 0;
  int _reportedSuccessIndex = -1;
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

  static const _sourceTimeout = Duration(seconds: 5);
  static const _bufferingTimeout = Duration(seconds: 7);

  void _onState(ja.PlayerState state) {
    if (_loadingSource || _status == PlaybackStatus.error) return;
    if (state.playing &&
        _sourceIndex >= 0 &&
        _reportedSuccessIndex != _sourceIndex) {
      _reportedSuccessIndex = _sourceIndex;
      unawaited(
          CatalogPlatform.reportPlaybackSuccess(_sources[_sourceIndex]));
    }
    switch (state.processingState) {
      case ja.ProcessingState.ready:
        if (_activeRequest && !state.playing) {
          _status = PlaybackStatus.buffering;
          _watchBuffering();
        } else {
          _cancelWatchdog();
          _status =
              _activeRequest ? PlaybackStatus.playing : PlaybackStatus.paused;
        }
      case ja.ProcessingState.completed:
        _cancelWatchdog();
        _activeRequest = false;
        _status = PlaybackStatus.ended;
      case ja.ProcessingState.idle:
        if (!_activeRequest) return;
        _status = PlaybackStatus.buffering;
        _watchBuffering();
      case ja.ProcessingState.loading:
      case ja.ProcessingState.buffering:
        if (!_activeRequest) return;
        _status = PlaybackStatus.buffering;
        _watchBuffering();
    }
    _emit();
  }

  void _cancelWatchdog() {
    _bufferingWatchdog?.cancel();
    _bufferingWatchdog = null;
  }

  void _watchBuffering() {
    if (_bufferingWatchdog != null) return;
    final operation = _operation;
    final index = _sourceIndex;
    _bufferingWatchdog = Timer(_bufferingTimeout, () {
      _bufferingWatchdog = null;
      _recover(TimeoutException('The player stopped receiving audio.'),
          operation, index);
    });
  }

  void _onPosition(Duration position) {
    if (_loadingSource || _status == PlaybackStatus.error) return;
    _position = position;
    _emit();
  }

  void _onDuration(Duration? duration) {
    if (_loadingSource || _status == PlaybackStatus.error) return;
    _duration = duration;
    _emit();
  }

  void _onPlayerError(ja.PlayerException error) =>
      _recover(error, _operation, _sourceIndex);

  void _recover(Object error, int operation, int index) {
    if (error is ja.PlayerInterruptedException ||
        _closed ||
        !_activeRequest ||
        _loadingSource ||
        operation != _operation ||
        index != _sourceIndex) return;
    unawaited(_loadNextSource(operation, _position, error));
  }

  Future<void> _loadNextSource(
      int operation, Duration position, Object cause) async {
    _cancelWatchdog();
    _loadingSource = true;
    _status = PlaybackStatus.buffering;
    _emit();

    var lastError = cause;
    while (!_closed && operation == _operation && _activeRequest) {
      if (++_sourceIndex >= _sources.length) {
        _loadingSource = false;
        _activeRequest = false;
        _error = sanitizeError(lastError);
        _status = PlaybackStatus.error;
        _emit();
        return;
      }

      final source = _sources[_sourceIndex];
      try {
        await _player.stop().timeout(_sourceTimeout);
        if (_closed || operation != _operation) return;
        final duration = await _player
            .setUrl(source.uri.toString(),
                headers: source.headers.isEmpty ? null : source.headers,
                initialPosition: position)
            .timeout(_sourceTimeout);
        if (_closed || operation != _operation) return;
        _loaded = true;
        _position = position;
        _duration = duration ?? _player.duration;
        _loadingSource = false;
        unawaited(_applyEqualizer());
        if (_activeRequest) {
          _startPlayer();
        } else {
          _status = PlaybackStatus.paused;
          _emit();
        }
        return;
      } catch (error) {
        unawaited(CatalogPlatform.reportPlaybackFailure(
          source,
          httpStatus: CatalogPlatform.httpStatusFrom(error),
        ));
        if (kDebugMode && operation == _operation) {
          debugPrint('Audio load failed (${source.container}): '
              '${sanitizeError(error)}');
        }
        lastError = error;
      }
    }
    if (!_closed && operation == _operation) {
      _loadingSource = false;
      _status = PlaybackStatus.paused;
      _emit();
    }
  }

  void _startPlayer() {
    final operation = _operation;
    final index = _sourceIndex;
    _watchBuffering();
    unawaited(_player.play().catchError((Object error) {
      _recover(error, operation, index);
    }));
  }

  @override
  Future<void> play(
    List<AudioSourceCandidate> sources, {
    required int generation,
  }) =>
      playAt(sources, generation: generation, position: Duration.zero);

  @override
  Future<void> playAt(
    List<AudioSourceCandidate> sources, {
    required int generation,
    required Duration position,
  }) {
    final operation = ++_operation;
    _generation = generation;
    _activeRequest = true;
    _sources = List.of(sources);
    _sourceIndex = -1;
    _reportedSuccessIndex = -1;
    _error = null;
    _position = position;
    _duration = null;
    return _loadNextSource(
        operation, position, StateError('No playable audio source.'));
  }

  @override
  Future<void> pause() async {
    _activeRequest = false;
    _cancelWatchdog();
    await _player.pause();
  }

  @override
  Future<void> resume() async {
    _activeRequest = true;
    if (!_loadingSource) _startPlayer();
  }

  @override
  Future<void> stop() async {
    ++_operation;
    _activeRequest = false;
    _loadingSource = false;
    _cancelWatchdog();
    _sources = const [];
    _sourceIndex = -1;
    _position = Duration.zero;
    _duration = null;
    _error = null;
    _status = PlaybackStatus.idle;
    _emit();
    await _player.stop().timeout(_sourceTimeout);
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  final _volumes = StreamController<double>.broadcast();
  double _volume = 1;
  @override
  double get volume => _volume;
  @override
  Stream<double> get volumes => _volumes.stream;
  @override
  Future<void> setVolume(double volume) async {
    if (_closed) return;
    _volume = volume.clamp(0, 1);
    _volumes.add(_volume);
    await _player.setVolume(_volume);
  }

  @override
  Future<void> dispose() async {
    _closed = true;
    _cancelWatchdog();
    await _stateSubscription?.cancel();
    await _positionSubscription?.cancel();
    await _durationSubscription?.cancel();
    await _errorSubscription?.cancel();
    await _snapshots.close();
    await _volumes.close();
    await _player.dispose();
    await _eqStatuses.close();
  }
}
