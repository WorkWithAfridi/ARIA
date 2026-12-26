part of '../../app/app.dart';

/// libmpv playback through `media_kit`. The desktop counterpart of
/// `NativeMedia3AudioEngine`: it implements the same contracts (positioned
/// start, gapless next, equalizer with normalization and mono, remote
/// transport, transition, output awareness) so the shared playback code does
/// not care which engine it drives.
///
/// The equalizer is a single libmpv `af` graph built by [AfChain].
class MpvAudioEngine
    implements
        PositionedAudioEngine,
        GaplessAudioEngine,
        EqualizerAudioEngine,
        RemoteTransportAudioEngine,
        TransitionAudioEngine,
        OutputAwareAudioEngine,
        AudioDeviceAudioEngine,
        VolumeAudioEngine,
        ExclusiveAudioEngine {
  MpvAudioEngine(
      {Stream<AudioOutputDevice>? outputs,
      mk.Player? player,
      bool? silentOutputAllowed})
      : _silentOutputAllowed = silentOutputAllowed ?? _inSimulator {
    _player = player ??
        mk.Player(
            configuration: const mk.PlayerConfiguration(
                bufferSize: 64 * 1024 * 1024, title: 'ARIA'));
    unawaited(_configure());
    if (outputs != null) {
      _subscriptions.add(outputs.listen(_outputs.add));
    }
    _subscriptions.add(_player.stream.audioDevices.listen(_onDevices));
    _subscriptions.add(_player.stream.playing.listen(_onPlaying));
    _subscriptions.add(_player.stream.buffering.listen(_onBuffering));
    _subscriptions.add(_player.stream.position.listen((position) {
      if (_closed || !_active) return;
      _position = position;
      _emit();
    }));
    _subscriptions.add(_player.stream.duration.listen((duration) {
      if (_closed) return;
      _duration = duration > Duration.zero ? duration : null;
      _emit();
    }));
    _subscriptions.add(_player.stream.playlist.listen(_onPlaylist));
    _subscriptions.add(_player.stream.completed.listen(_onCompleted));
    _subscriptions.add(_player.stream.error.listen((error) {
      if (_closed || !_active || error.isEmpty) return;
      if (isOutputError(error)) {
        _failOutput();
        return;
      }
      _advance(_operation, _position, StateError(error));
    }));
  }

  late final mk.Player _player;
  final _snapshots = StreamController<PlaybackSnapshot>.broadcast();
  final _autoTransitions = StreamController<int>.broadcast();
  final _outputs = StreamController<AudioOutputDevice>.broadcast();
  final _deviceChanges = StreamController<void>.broadcast();
  String _selectedDevice = 'auto';
  final _eqStatuses = StreamController<EqualizerProcessingStatus>.broadcast();
  final _remoteCommands = StreamController<RemoteTransportCommand>.broadcast();
  final _volumes = StreamController<double>.broadcast();
  final List<StreamSubscription<Object?>> _subscriptions = [];

  List<AudioSourceCandidate> _sources = const [];
  AudioSourceCandidate? _nextSource;
  int? _nextGeneration;
  int _generation = 0;
  int _operation = 0;
  int _sourceIndex = -1;
  int _reportedSuccessIndex = -1;
  int _lastPlaylistIndex = 0;
  Duration _position = Duration.zero;
  Duration? _duration;
  PlaybackStatus _status = PlaybackStatus.idle;
  String? _error;
  bool _active = false;
  bool _loading = false;
  bool _closed = false;
  bool _opening = false;
  double _volume = 1;
  Timer? _watchdog, _endTimer, _eqTimer;
  AudioEqualizerSettings _eqSettings =
      AudioEqualizerSettings(enabled: true, bands: List.filled(10, 0.0));
  EqualizerProcessingStatus _eqStatus = EqualizerProcessingStatus.idle;
  String _appliedAf = '\u0000', _appliedChannels = '';
  bool canNext = false, canPrevious = false;

  /// Called when the transport availability changes (used by the system media
  /// controls on Windows to enable or disable next/previous).
  void Function(bool canNext, bool canPrevious)? onTransport;

  Future<void> _configure() async {
    final native = _player.platform;
    if (native is! mk.NativePlayer) return;
    try {
      await native.setProperty('gapless-audio', 'weak');
      await native.setProperty('prefetch-playlist', 'yes');
      await native.setProperty('audio-display', 'no');
      await native.setProperty('keep-open', 'no');
      await native.setProperty(
          'volume-max', AfChain.volumeMaxPercent.toStringAsFixed(0));
    } catch (_) {
      // The defaults still play; gapless just becomes a short gap.
    }
    try {
      // Without an output libmpv ends the file, which looks exactly like a
      // broken stream and burns every source and provider. Falling back to
      // `null` keeps the file open so the output failure can be told apart
      // (and reported) here; the app never plays silently on purpose.
      await native.setProperty('audio-fallback-to-null', 'yes');
      await native.observeProperty('current-ao', _onOutput);
    } catch (_) {
      // Older libmpv: output errors still arrive on the error stream.
    }
  }

  /// The iOS simulator's libmpv has no `audiounit` driver at all, so it can
  /// only play silently; a device that refuses its output still fails.
  final bool _silentOutputAllowed;

  static bool get _inSimulator {
    try {
      // Simulator apps run from the host's CoreSimulator folder; Dart sees
      // no SIMULATOR_* environment on iOS.
      return io.Platform.resolvedExecutable.contains('/CoreSimulator/Devices/');
    } catch (_) {
      return false;
    }
  }

  Future<void> _onOutput(String output) async {
    if (output != 'null' || _closed || !_active || _silentOutputAllowed) {
      return;
    }
    final native = _player.platform;
    if (native is! mk.NativePlayer) return;
    // A configured `null` (tests, the simulator check) is not a failure.
    final configured = await native.getProperty('ao');
    if (configured.split(',').map((e) => e.trim()).contains('null')) return;
    if (!_closed && _active) _failOutput();
  }

  @override
  Stream<PlaybackSnapshot> get snapshots => _snapshots.stream;
  @override
  Stream<int> get autoTransitions => _autoTransitions.stream;
  @override
  Stream<AudioOutputDevice> get outputs => _outputs.stream;

  @override
  List<AudioDeviceChoice> get audioDevices => [
        AudioDeviceChoice.auto,
        for (final device in _player.state.audioDevices)
          if (device.name != 'auto' && !device.name.startsWith('openal'))
            AudioDeviceChoice(device.name, _deviceLabel(device)),
      ];
  @override
  String get selectedAudioDevice => _selectedDevice;
  @override
  Stream<void> get audioDeviceChanges => _deviceChanges.stream;

  static String _deviceLabel(mk.AudioDevice device) =>
      device.description.isEmpty ? device.name : device.description;

  @override
  Future<void> selectAudioDevice(String id) async {
    if (_closed) return;
    final known = audioDevices.where((device) => device.id == id);
    final choice = known.isEmpty ? AudioDeviceChoice.auto : known.first;
    _selectedDevice = choice.id;
    try {
      await _player.setAudioDevice(choice.id == 'auto'
          ? mk.AudioDevice.auto()
          : mk.AudioDevice(choice.id, choice.label));
    } catch (_) {
      _selectedDevice = 'auto';
    }
    _outputs.add(choice.output);
    _deviceChanges.add(null);
  }

  void _onDevices(List<mk.AudioDevice> _) {
    if (_closed) return;
    // The chosen device was unplugged: go back to the system default.
    if (_selectedDevice != 'auto' &&
        !audioDevices.any((device) => device.id == _selectedDevice)) {
      unawaited(selectAudioDevice('auto'));
      return;
    }
    _deviceChanges.add(null);
  }

  @override
  Stream<RemoteTransportCommand> get remoteCommands => _remoteCommands.stream;
  @override
  bool get supportsEqualizer => true;
  @override
  Stream<EqualizerProcessingStatus> get equalizerStatuses => _eqStatuses.stream;
  @override
  double get volume => _volume;
  @override
  Stream<double> get volumes => _volumes.stream;

  /// A button on the system media controls or a media key.
  void dispatchRemote(RemoteTransportCommand command) {
    if (!_closed) _remoteCommands.add(command);
  }

  void _emit({String? error}) {
    if (_closed || _snapshots.isClosed) return;
    _snapshots.add(PlaybackSnapshot(
      generation: _generation,
      status: _status,
      position: _position,
      duration: _duration,
      error: error ?? _error,
      outputUnavailable: _outputFailed,
    ));
  }

  /// libmpv could not open the audio output (on iOS: the audio session was
  /// refused, or the simulator's libmpv has no `audiounit`). media_kit
  /// reports it on the same error stream as a broken stream.
  static bool isOutputError(String error) =>
      error.contains('Could not open/initialize audio device');

  static const outputUnavailableMessage =
      'No audio output is available. Close other apps that use audio and '
      'try again.';

  bool _outputFailed = false;

  /// Every source would fail the same way, so none is tried or reported.
  void _failOutput() {
    ++_operation;
    _endTimer?.cancel();
    _cancelWatchdog();
    _active = false;
    _loading = false;
    _nextSource = null;
    _nextGeneration = null;
    _status = PlaybackStatus.error;
    _error = outputUnavailableMessage;
    _outputFailed = true;
    _emit();
    unawaited(_player
        .stop()
        .timeout(const Duration(seconds: 5))
        .catchError((Object _) {}));
  }

  // --- player events ------------------------------------------------------

  void _onPlaying(bool playing) {
    if (_closed || !_active) return;
    if (playing) {
      if (_sourceIndex >= 0 &&
          _sourceIndex < _sources.length &&
          _reportedSuccessIndex != _sourceIndex) {
        _reportedSuccessIndex = _sourceIndex;
        unawaited(
            CatalogPlatform.reportPlaybackSuccess(_sources[_sourceIndex]));
      }
      _status = PlaybackStatus.playing;
      _cancelWatchdog();
    } else if (_status == PlaybackStatus.playing) {
      _status = PlaybackStatus.paused;
    }
    _emit();
  }

  void _onBuffering(bool buffering) {
    if (_closed || !_active) return;
    if (buffering) {
      if (_status == PlaybackStatus.playing ||
          _status == PlaybackStatus.loading) {
        _status = PlaybackStatus.buffering;
        _watchBuffering();
      }
    } else {
      _cancelWatchdog();
      _status = _player.state.playing
          ? PlaybackStatus.playing
          : PlaybackStatus.paused;
    }
    _emit();
  }

  void _onPlaylist(mk.Playlist playlist) {
    if (_closed) return;
    final index = playlist.index;
    final moved = index > _lastPlaylistIndex;
    _lastPlaylistIndex = index;
    if (_opening || !moved) return;
    final next = _nextSource, generation = _nextGeneration;
    if (next == null || generation == null) return;
    // libmpv rolls onto the queued item at any end of file, including one
    // from a stream that broke mid-song.
    if (_endedEarly) {
      _recoverEarlyEnd();
      return;
    }
    // libmpv moved onto the queued item by itself.
    _endTimer?.cancel();
    _sources = List.unmodifiable([next]);
    _sourceIndex = 0;
    _reportedSuccessIndex = -1;
    _generation = generation;
    _nextSource = null;
    _nextGeneration = null;
    _position = Duration.zero;
    _duration = null;
    _applyEqualizer(immediately: true);
    _autoTransitions.add(generation);
    _emit();
  }

  void _onCompleted(bool completed) {
    if (_closed || !completed || !_active) return;
    if (_endedEarly) {
      _recoverEarlyEnd();
      return;
    }
    // With a queued next item libmpv can flag end of file a moment before the
    // playlist index moves. Wait briefly before calling it the end.
    _endTimer?.cancel();
    _endTimer = Timer(
        _nextGeneration == null
            ? Duration.zero
            : const Duration(milliseconds: 600), () {
      if (_closed || !_active) return;
      _active = false;
      _cancelWatchdog();
      _status = PlaybackStatus.ended;
      _emit();
    });
  }

  /// How far short of the known duration an end of file may come and still
  /// be the real end of the song.
  static const earlyEndTolerance = Duration(seconds: 5);

  /// A loopback stream that breaks mid-song (the upstream refuses the rest,
  /// or a SABR session stops early) reaches libmpv as an ordinary end of
  /// file once its reconnects fail. Reporting that as the end skipped to the
  /// next song about a minute in.
  bool get _endedEarly {
    final duration = _duration;
    return !_loading &&
        duration != null &&
        _position < duration - earlyEndTolerance;
  }

  /// Treats an early end as a failed source: the next candidate opens at
  /// the same position, and when none is left the error lets the controller
  /// resolve a fresh stream and resume there.
  void _recoverEarlyEnd() {
    _endTimer?.cancel();
    _nextSource = null;
    _nextGeneration = null;
    unawaited(_advance(_operation, _position,
        const PlaybackUnavailable('The audio stream ended early.')));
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
        _advance(operation, _position,
            TimeoutException('The audio stream stopped buffering.'));
      }
    });
  }

  // --- loading ------------------------------------------------------------

  Future<void> _advance(
      int operation, Duration position, Object lastError) async {
    if (_closed || operation != _operation || _loading || !_active) return;
    _loading = true;
    _cancelWatchdog();
    _status = PlaybackStatus.loading;
    _emit();
    while (!_closed && operation == _operation && _active) {
      if (_sourceIndex >= 0 && _sourceIndex < _sources.length) {
        // The source we were on failed (not the first attempt).
        if (!identical(lastError, _noError)) {
          unawaited(CatalogPlatform.reportPlaybackFailure(
              _sources[_sourceIndex],
              httpStatus: CatalogPlatform.httpStatusFrom(lastError)));
        }
      }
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
        _opening = true;
        await _applyEqualizer(immediately: true);
        await _player
            .open(
                mk.Media(source.uri.toString(),
                    httpHeaders:
                        source.headers.isEmpty ? null : source.headers),
                play: false)
            .timeout(const Duration(seconds: 10));
        _lastPlaylistIndex = 0;
        _opening = false;
        if (_closed || operation != _operation) return;
        if (position > Duration.zero) await _player.seek(position);
        _position = position;
        _loading = false;
        await _player.play();
        _watchBuffering();
        return;
      } catch (error) {
        _opening = false;
        lastError = error;
      }
    }
    if (!_closed && operation == _operation) _loading = false;
  }

  static final Object _noError = Object();

  @override
  Future<void> play(List<AudioSourceCandidate> sources,
          {required int generation}) =>
      playAt(sources, generation: generation, position: Duration.zero);

  @override
  Future<void> playAt(List<AudioSourceCandidate> sources,
      {required int generation, required Duration position}) {
    if (sources.isEmpty) throw StateError('No playable audio source.');
    _operation++;
    _endTimer?.cancel();
    _generation = generation;
    _sources = List.unmodifiable(sources);
    _nextSource = null;
    _nextGeneration = null;
    _sourceIndex = -1;
    _reportedSuccessIndex = -1;
    _position = position;
    _duration = null;
    _error = null;
    _outputFailed = false;
    _active = true;
    _loading = false;
    _status = PlaybackStatus.loading;
    _emit();
    return _advance(_operation, position, _noError);
  }

  // --- gapless ------------------------------------------------------------

  @override
  Future<void> enqueueNext(AudioSourceCandidate source,
      {required int generation}) async {
    if (_closed || !_active || _sources.isEmpty) return;
    await _dropQueued();
    _nextSource = source;
    _nextGeneration = generation;
    await _player.add(mk.Media(source.uri.toString(),
        httpHeaders: source.headers.isEmpty ? null : source.headers));
  }

  Future<void> _dropQueued() async {
    final playlist = _player.state.playlist;
    for (var i = playlist.medias.length - 1; i > playlist.index; i--) {
      try {
        await _player.remove(i);
      } catch (_) {}
    }
  }

  @override
  Future<void> clearNext() async {
    if (_nextGeneration == null) return;
    _nextSource = null;
    _nextGeneration = null;
    if (_closed) return;
    await _dropQueued();
  }

  // --- equalizer ----------------------------------------------------------

  @override
  void updateEqualizer(AudioEqualizerSettings settings) {
    _eqSettings = settings;
    if (_closed) return;
    // Sliders send many updates; apply the last one.
    _eqTimer ??= Timer(const Duration(milliseconds: 50), () {
      _eqTimer = null;
      unawaited(_applyEqualizer());
    });
  }

  Future<void> _applyEqualizer({bool immediately = false}) async {
    if (_closed) return;
    // The full chain needs a libmpv with more FFmpeg filters (docs/AUDIO.md
    // A3); the stock build gets the peak-only rendering.
    final filters = Features.current.has(Feature.desktopDsp)
        ? await LibmpvFilters.probe()
        : const {'equalizer'};
    if (_closed) return;
    final chain = AfChain.build(_eqSettings, filters: filters);
    _limiter = chain.contains('alimiter');
    final channels = AfChain.channels(_eqSettings);
    final native = _player.platform;
    try {
      if (native is mk.NativePlayer) {
        if (chain != _appliedAf) {
          _appliedAf = chain;
          await native.setProperty('af', chain);
        }
        if (channels != _appliedChannels) {
          _appliedChannels = channels;
          await native.setProperty('audio-channels', channels);
        }
      }
      await _pushVolume();
      _setEqStatus(AfChain.isActive(_eqSettings, filters: filters)
          ? EqualizerProcessingStatus.active
          : EqualizerProcessingStatus.bypassed);
    } catch (_) {
      _appliedAf = '\u0000';
      _setEqStatus(EqualizerProcessingStatus.unavailable);
    }
  }

  /// The user's volume with the preamp gain folded in.
  Future<void> _pushVolume() => _player
      .setVolume(AfChain.outputVolume(_eqSettings, _volume, limiter: _limiter));

  /// Whether the current `af` ends in a limiter, so boosts are safe.
  bool _limiter = false;

  void _setEqStatus(EqualizerProcessingStatus status) {
    if (_closed || status == _eqStatus) return;
    _eqStatus = status;
    _eqStatuses.add(status);
  }

  /// WASAPI exclusive mode: no system mixer between ARIA and the device
  /// (docs/AUDIO.md A3). Other apps go silent while it is on.
  @override
  Future<void> setExclusive(bool value) async {
    final native = _player.platform;
    if (native is! mk.NativePlayer) return;
    try {
      await native.setProperty('audio-exclusive', value ? 'yes' : 'no');
    } catch (_) {}
  }

  // --- remote transport, transition, volume ---------------------------------

  @override
  void updateTransport({required bool canNext, required bool canPrevious}) {
    this.canNext = canNext;
    this.canPrevious = canPrevious;
    onTransport?.call(canNext, canPrevious);
  }

  @override
  Future<void> beginTransition() async {
    ++_operation;
    _endTimer?.cancel();
    _eqTimer?.cancel();
    _eqTimer = null;
    _cancelWatchdog();
    _sources = const [];
    _sourceIndex = -1;
    _nextSource = null;
    _nextGeneration = null;
    _loading = false;
    _status = PlaybackStatus.loading;
    _emit();
    try {
      await _player.stop().timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  @override
  Future<void> setVolume(double volume) async {
    _volume = volume.clamp(0.0, 1.0);
    if (_closed) return;
    _volumes.add(_volume);
    await _pushVolume();
  }

  // --- AudioEngine --------------------------------------------------------

  @override
  Future<void> pause() async {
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
    _endTimer?.cancel();
    _eqTimer?.cancel();
    _eqTimer = null;
    _active = false;
    _loading = false;
    _cancelWatchdog();
    _sources = const [];
    _sourceIndex = -1;
    _nextSource = null;
    _nextGeneration = null;
    _position = Duration.zero;
    _duration = null;
    _error = null;
    _outputFailed = false;
    _status = PlaybackStatus.idle;
    _setEqStatus(EqualizerProcessingStatus.idle);
    _emit();
    try {
      await _player.stop().timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  @override
  Future<void> seek(Duration position) async {
    _position = position;
    await _player.seek(position);
  }

  @override
  Future<void> dispose() async {
    if (_closed) return;
    _closed = true;
    _endTimer?.cancel();
    _eqTimer?.cancel();
    _cancelWatchdog();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _player.dispose();
    await _snapshots.close();
    await _autoTransitions.close();
    await _outputs.close();
    await _deviceChanges.close();
    await _eqStatuses.close();
    await _remoteCommands.close();
    await _volumes.close();
  }
}
