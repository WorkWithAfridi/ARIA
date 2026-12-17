part of '../../app/app.dart';

/// Android Media3 transport. Resolution and queue ownership remain in Flutter;
/// the service owns only the active stream so notification controls can survive
/// the activity going into the background.
class NativeMedia3AudioEngine implements PositionedAudioEngine {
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
        'url': source.uri.toString(),
        'headers': source.headers,
        'title': source.title ?? 'Stillwave',
        'artist': source.artist ?? 'YouTube Music',
        'album': source.album ?? '',
        'artwork': source.artworkUrl,
        'videoId': source.videoId,
        'position': _position.inMilliseconds,
        'generation': _generation,
      });
    } catch (error) {
      await _advanceOrFail(error);
    }
  }

  void _onEvent(Object? raw) {
    if (_closed || raw is! Map<Object?, Object?>) return;
    final generation = (raw['generation'] as num?)?.toInt();
    if (generation != null && generation != _generation) return;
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
          MetrolistPlatform.reportPlaybackSuccess(_sources[_sourceIndex]));
    }
    _emit();
  }

  Future<void> _advanceOrFail(Object error, {int? httpStatus}) async {
    if (_closed) return;
    if (_sourceIndex + 1 < _sources.length) {
      await MetrolistPlatform.reportPlaybackFailure(_sources[_sourceIndex],
          httpStatus: httpStatus);
      _sourceIndex++;
      _position = Duration.zero;
      await _loadCurrent();
      return;
    }
    if (_sources.isNotEmpty) {
      await MetrolistPlatform.reportPlaybackFailure(_sources[_sourceIndex],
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
  Future<void> stop() async {
    _sources = const [];
    _sourceIndex = -1;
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
    await stop();
    _closed = true;
    await _subscription.cancel();
    await _snapshots.close();
  }
}
