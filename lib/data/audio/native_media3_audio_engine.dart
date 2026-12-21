part of '../../app/app.dart';

/// Android Media3 transport. Resolution and queue ownership remain in Flutter;
/// the service owns only the active stream so notification controls can survive
/// the activity going into the background.
class NativeMedia3AudioEngine
    implements
        PositionedAudioEngine,
        EqualizerAudioEngine,
        RemoteTransportAudioEngine,
        TransitionAudioEngine,
        GaplessAudioEngine,
        SpectrumAudioEngine,
        NetworkAwareAudioEngine,
        OutputAwareAudioEngine {
  static const _methods = MethodChannel('stillwave/media3');
  static const _events = EventChannel('stillwave/media3/events');

  NativeMedia3AudioEngine() {
    _subscription = _events.receiveBroadcastStream().listen(
          _onEvent,
          onError: (Object error) => _fail(error),
        );
  }

  final StreamController<PlaybackSnapshot> _snapshots =
      StreamController<PlaybackSnapshot>.broadcast();
  late final StreamSubscription<Object?> _subscription;
  List<AudioSourceCandidate> _sources = const [];
  int _generation = 0;
  int _sourceIndex = -1;
  int _reportedSuccessIndex = -1;
  Duration _position = Duration.zero;
  Duration? _duration;
  PlaybackStatus _status = PlaybackStatus.idle;
  bool _closed = false;

  /// The song the service has queued behind the current one, if any.
  List<AudioSourceCandidate> _nextSources = const [];
  int? _nextGeneration;
  final _autoTransitions = StreamController<int>.broadcast();
  final _outputs = StreamController<AudioOutputDevice>.broadcast();
  @override
  Stream<AudioOutputDevice> get outputs => _outputs.stream;
  @override
  Stream<int> get autoTransitions => _autoTransitions.stream;

  Map<String, Object?> _sourceMap(AudioSourceCandidate source) => {
        'url': source.uri.toString(),
        'headers': source.headers,
        'title': source.title ?? 'Stillwave',
        'artist': source.artist ?? 'Unknown artist',
        'album': source.album ?? '',
        'artwork': source.artworkUrl,
        'videoId': source.videoId,
        'loudnessDb': source.loudnessDb,
      };

  @override
  Future<void> enqueueNext(AudioSourceCandidate source,
      {required int generation}) async {
    if (_closed || _sources.isEmpty) return;
    _nextSources = List.unmodifiable([source]);
    _nextGeneration = generation;
    await _methods.invokeMethod<void>('enqueue', {
      ..._sourceMap(source),
      'generation': generation,
    });
  }

  @override
  Future<void> clearNext() async {
    if (_nextGeneration == null) return;
    _nextSources = const [];
    _nextGeneration = null;
    if (_closed) return;
    try {
      await _methods.invokeMethod<void>('clearNext');
    } on PlatformException {
      // Nothing was queued on the native side.
    }
  }

  AudioEqualizerSettings _eqSettings =
      AudioEqualizerSettings(enabled: true, bands: const [0, 0, 0, 0, 0]);
  final _eqStatuses = StreamController<EqualizerProcessingStatus>.broadcast();
  EqualizerProcessingStatus _eqStatus = EqualizerProcessingStatus.idle;
  Timer? _eqTimer;
  final _remoteCommands = StreamController<RemoteTransportCommand>.broadcast();
  bool _canNext = false, _canPrevious = false;
  @override
  Stream<RemoteTransportCommand> get remoteCommands => _remoteCommands.stream;
  @override
  void updateTransport({required bool canNext, required bool canPrevious}) {
    _canNext = canNext;
    _canPrevious = canPrevious;
    if (!_closed && _sources.isNotEmpty) {
      unawaited(_methods.invokeMethod<void>('transport', {
        'canNext': canNext,
        'canPrevious': canPrevious,
      }).catchError((Object _) {}));
    }
  }

  @override
  bool get supportsEqualizer =>
      Features.current.has(Feature.equalizer);
  @override
  Stream<EqualizerProcessingStatus> get equalizerStatuses => _eqStatuses.stream;
  void _setEqStatus(Object? raw) {
    final value = EqualizerProcessingStatus.values
        .where((value) => value.name == raw)
        .firstOrNull;
    if (_closed || value == null || value == _eqStatus) return;
    _eqStatus = value;
    _eqStatuses.add(value);
  }

  @override
  void updateEqualizer(AudioEqualizerSettings settings) {
    _eqSettings = settings;
    if (_closed || _sources.isEmpty) return;
    _eqTimer ??= Timer(const Duration(milliseconds: 50), () async {
      _eqTimer = null;
      if (_closed || _sources.isEmpty) return;
      try {
        final status = await _methods
            .invokeMethod<String>('equalizer', _eqSettings.toMap())
            .timeout(const Duration(seconds: 3));
        _setEqStatus(status);
      } catch (_) {
        _setEqStatus('unavailable');
      }
    });
  }

  @override
  Future<List<double>?> spectrum() async {
    if (_closed) return null;
    try {
      final raw = await _methods.invokeListMethod<num>('spectrum');
      return raw?.map((v) => v.toDouble()).toList();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> stopSpectrum() async {
    try {
      await _methods.invokeMethod<void>('spectrumStop');
    } catch (_) {}
  }

  @override
  Future<bool> isMetered() async {
    try {
      return await _methods.invokeMethod<bool>('networkMetered') ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Stream<PlaybackSnapshot> get snapshots => _snapshots.stream;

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
  }) async {
    _sources = List.unmodifiable(sources);
    _generation = generation;
    _nextSources = const [];
    _nextGeneration = null;
    _sourceIndex = 0;
    _reportedSuccessIndex = -1;
    _position = position;
    _duration = null;
    if (_sources.isEmpty) throw StateError('No playable audio source.');
    await _loadCurrent();
  }

  Future<void> _loadCurrent() async {
    if (_closed || _sourceIndex < 0 || _sourceIndex >= _sources.length) return;
    final source = _sources[_sourceIndex];
    _status = PlaybackStatus.loading;
    _emit();
    try {
      await _methods.invokeMethod<void>('play', {
        ..._sourceMap(source),
        'position': _position.inMilliseconds,
        'generation': _generation,
        'equalizer': _eqSettings.toMap(),
        'canNext': _canNext,
        'canPrevious': _canPrevious,
      });
    } catch (error) {
      await _advanceOrFail(error);
    }
  }

  void _onEvent(Object? raw) {
    if (_closed || raw is! Map<Object?, Object?>) return;
    final output = raw['output'];
    if (output is String) {
      _outputs.add(
          AudioOutputDevice(output, raw['outputName'] as String? ?? ''));
      return;
    }
    final generation = (raw['generation'] as num?)?.toInt();
    if (raw['transitioned'] == true &&
        generation != null &&
        generation == _nextGeneration) {
      // The service moved onto the queued song by itself.
      _sources = _nextSources;
      _generation = generation;
      _sourceIndex = 0;
      _reportedSuccessIndex = -1;
      _nextSources = const [];
      _nextGeneration = null;
      _autoTransitions.add(generation);
    }
    if (generation != null && generation != _generation) return;
    final command = raw['command'];
    if (command == 'next' || command == 'previous') {
      _remoteCommands.add(command == 'next'
          ? RemoteTransportCommand.next
          : RemoteTransportCommand.previous);
      return;
    }
    _setEqStatus(raw['equalizerStatus']);
    _position = Duration(milliseconds: (raw['position'] as num?)?.toInt() ?? 0);
    final durationMs = (raw['duration'] as num?)?.toInt() ?? 0;
    _duration = durationMs > 0 ? Duration(milliseconds: durationMs) : null;
    final status = raw['status'] as String?;
    if (status == 'error') {
      unawaited(_advanceOrFail(
        StateError('Media3 playback failed'),
        httpStatus: (raw['httpStatus'] as num?)?.toInt(),
      ));
      return;
    }
    _status = switch (status) {
      'playing' => PlaybackStatus.playing,
      'paused' => PlaybackStatus.paused,
      'buffering' => PlaybackStatus.buffering,
      'ended' => PlaybackStatus.ended,
      'loading' => PlaybackStatus.loading,
      _ => PlaybackStatus.idle,
    };
    if (_status == PlaybackStatus.playing &&
        _sourceIndex >= 0 &&
        _reportedSuccessIndex != _sourceIndex) {
      _reportedSuccessIndex = _sourceIndex;
      unawaited(
          CatalogPlatform.reportPlaybackSuccess(_sources[_sourceIndex]));
    }
    _emit();
  }

  Future<void> _advanceOrFail(Object error, {int? httpStatus}) async {
    if (_closed) return;
    if (_sourceIndex + 1 < _sources.length) {
      await CatalogPlatform.reportPlaybackFailure(_sources[_sourceIndex],
          httpStatus: httpStatus);
      _sourceIndex++;
      _position = Duration.zero;
      await _loadCurrent();
      return;
    }
    if (_sources.isNotEmpty) {
      await CatalogPlatform.reportPlaybackFailure(_sources[_sourceIndex],
          httpStatus: httpStatus);
    }
    _status = PlaybackStatus.error;
    _emit(error: sanitizeError(error));
  }

  void _fail(Object error) {
    if (_closed) return;
    _status = PlaybackStatus.error;
    _emit(error: sanitizeError(error));
  }

  void _emit({String? error}) {
    if (_closed || _snapshots.isClosed) return;
    _snapshots.add(PlaybackSnapshot(
      generation: _generation,
      status: _status,
      position: _position,
      duration: _duration,
      error: error,
    ));
  }

  @override
  Future<void> pause() => _methods.invokeMethod<void>('pause');

  @override
  Future<void> resume() => _methods.invokeMethod<void>('resume');

  @override
  Future<void> beginTransition() async {
    _eqTimer?.cancel();
    _eqTimer = null;
    _sources = const [];
    _sourceIndex = -1;
    await _methods.invokeMethod<void>('transition');
  }

  @override
  Future<void> stop() async {
    _eqTimer?.cancel();
    _eqTimer = null;
    _sources = const [];
    _sourceIndex = -1;
    _nextSources = const [];
    _nextGeneration = null;
    _status = PlaybackStatus.idle;
    _position = Duration.zero;
    _duration = null;
    _emit();
    try {
      await _methods.invokeMethod<void>('stop');
    } on PlatformException {
      // The service may not have started yet.
    }
  }

  @override
  Future<void> seek(Duration position) async {
    _position = position;
    await _methods.invokeMethod<void>('seek', position.inMilliseconds);
  }

  @override
  Future<void> dispose() async {
    if (_closed) return;
    _eqTimer?.cancel();
    await stop();
    _closed = true;
    await _subscription.cancel();
    await _snapshots.close();
    await _eqStatuses.close();
    await _remoteCommands.close();
    await _autoTransitions.close();
    await _outputs.close();
  }
}
