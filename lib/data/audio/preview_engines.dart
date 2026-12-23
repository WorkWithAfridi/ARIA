part of '../../app/app.dart';

/// Android: a pool of prepared ExoPlayers in `StillwavePreviewPlayer.kt`.
class NativePreviewEngine implements PreviewEngine {
  NativePreviewEngine() {
    _subscription = _eventsChannel.receiveBroadcastStream().listen((raw) {
      if (raw is! Map) return;
      final id = raw['id'];
      if (id is! String) return;
      final status = switch (raw['state']) {
        'ready' => PreviewStatus.ready,
        'playing' || 'position' => PreviewStatus.playing,
        'paused' => PreviewStatus.paused,
        'ended' => PreviewStatus.ended,
        'error' => PreviewStatus.error,
        _ => null,
      };
      if (status == null) return;
      final duration = (raw['durationMs'] as num?)?.toInt() ?? 0;
      _events.add(PreviewEvent(id, status,
          position:
              Duration(milliseconds: (raw['positionMs'] as num?)?.toInt() ?? 0),
          duration: duration > 0 ? Duration(milliseconds: duration) : null,
          error: raw['error'] as String?));
    }, onError: (_) {});
  }

  static const _methods = MethodChannel('stillwave/preview');
  static const _eventsChannel = EventChannel('stillwave/preview/events');
  final _events = StreamController<PreviewEvent>.broadcast();
  StreamSubscription<Object?>? _subscription;

  @override
  Stream<PreviewEvent> get events => _events.stream;

  @override
  Future<void> load(String id, AudioSourceCandidate source,
          {required Duration start}) =>
      _methods.invokeMethod<void>('load', {
        'id': id,
        'url': source.uri.toString(),
        'headers': source.headers,
        'startMs': start.inMilliseconds,
      });

  @override
  Future<void> play(String id,
          {required Duration start,
          required Duration clip,
          bool loop = false}) =>
      _methods.invokeMethod<void>('play', {
        'id': id,
        'startMs': start.inMilliseconds,
        'clipMs': clip.inMilliseconds,
        'loop': loop,
      });

  @override
  Future<void> pause() => _methods.invokeMethod<void>('pause');
  @override
  Future<void> resume() => _methods.invokeMethod<void>('resume');
  @override
  Future<void> keepOnly(Set<String> ids) =>
      _methods.invokeMethod<void>('release', {'keep': ids.toList()});
  @override
  Future<void> stop() => _methods.invokeMethod<void>('stop');
  @override
  Future<void> dispose() async {
    await _subscription?.cancel();
    try {
      await stop();
    } catch (_) {}
    await _events.close();
  }
}

/// Desktop: a pool of up to three parked libmpv players, mirroring
/// `StillwavePreviewPlayer.kt`. Each prepared clip is opened paused at its
/// start so a swipe plays it at once, with a fade in and out.
class MediaKitPreviewEngine implements PreviewEngine {
  MediaKitPreviewEngine(
      {mk.Player Function()? create,
      this.handOverOutput = false,
      this.liveOutput = ''})
      : _create = create ??
            (() => mk.Player(
                configuration: const mk.PlayerConfiguration(
                    bufferSize: 8 * 1024 * 1024, title: 'Stillwave preview')));
  final mk.Player Function() _create;

  /// Parks clips on libmpv's `null` output and gives the real one
  /// ([liveOutput]) to the clip that plays, one player at a time
  /// ([Feature.exclusiveAudioOutput]). Opening or closing an output on iOS
  /// reconfigures the shared audio session, and closing one stops every
  /// other player that is sounding.
  final bool handOverOutput;

  /// The `ao` value of the playing clip when [handOverOutput] is set; empty
  /// is libmpv's default for the platform.
  final String liveOutput;

  /// The clip whose player holds the real output.
  String? _live;
  final _players = <String, (mk.Player, Duration)>{};
  final _events = StreamController<PreviewEvent>.broadcast();
  String? _current;
  Duration _clip = ExploreEngine.defaultClip;
  bool _loop = false;
  Timer? _ticker;

  @override
  Stream<PreviewEvent> get events => _events.stream;

  @override
  Future<void> load(String id, AudioSourceCandidate source,
      {required Duration start}) async {
    if (_players.containsKey(id)) return;
    while (_players.length >= 3) {
      final oldest =
          _players.keys.firstWhere((key) => key != _current, orElse: () => '');
      if (oldest.isEmpty) break;
      await _release(oldest);
    }
    final player = _create();
    _players[id] = (player, start);
    try {
      if (handOverOutput) await _setOutput(player, live: false);
      await player.setVolume(0);
      await player
          .open(
              mk.Media(source.uri.toString(),
                  httpHeaders: source.headers.isEmpty ? null : source.headers,
                  start: start),
              play: false)
          .timeout(const Duration(seconds: 15));
      if (!_events.isClosed && _players.containsKey(id)) {
        _events.add(PreviewEvent(id, PreviewStatus.ready));
      }
    } catch (error) {
      if (!_events.isClosed) {
        _events.add(
            PreviewEvent(id, PreviewStatus.error, error: sanitizeError(error)));
      }
    }
  }

  @override
  Future<void> play(String id,
      {required Duration start,
      required Duration clip,
      bool loop = false}) async {
    final entry = _players[id];
    if (entry == null) return;
    for (final other in _players.entries) {
      if (other.key == id) continue;
      final pausing = other.value.$1.pause();
      handOverOutput ? await pausing : unawaited(pausing);
    }
    if (handOverOutput && _live != id) {
      // Close the old output before opening the new one: closing deactivates
      // the session, which must not happen while the new clip sounds.
      final previous = _players[_live];
      if (previous != null) await _setOutput(previous.$1, live: false);
      await _setOutput(entry.$1, live: true);
      if (!_players.containsKey(id)) return;
      _live = id;
    }
    _players[id] = (entry.$1, start);
    _current = id;
    _clip = clip;
    _loop = loop;
    await entry.$1.setVolume(0);
    await entry.$1.seek(start);
    unawaited(entry.$1.play());
    _tick(DateTime.now());
  }

  void _tick(DateTime started) {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) {
      final id = _current;
      final entry = id == null ? null : _players[id];
      if (id == null || entry == null || !entry.$1.state.playing) return;
      final (player, start) = entry;
      final position = player.state.position;
      final elapsed = position - start;
      final fadeIn = (DateTime.now().difference(started).inMilliseconds / 350)
          .clamp(0.0, 1.0);
      final fadeOut = _loop
          ? 1.0
          : ((_clip - elapsed).inMilliseconds / 900).clamp(0.0, 1.0);
      unawaited(player.setVolume(min(fadeIn, fadeOut) * 100));
      if (elapsed >= _clip) {
        if (_loop) {
          unawaited(player.seek(start));
          started = DateTime.now();
        } else {
          unawaited(player.pause());
          _events.add(PreviewEvent(id, PreviewStatus.ended, position: position));
          _ticker?.cancel();
          return;
        }
      }
      final duration = player.state.duration;
      _events.add(PreviewEvent(id, PreviewStatus.playing,
          position: position,
          duration: duration > Duration.zero ? duration : null));
    });
  }

  @override
  Future<void> pause() async {
    final entry = _players[_current];
    _ticker?.cancel();
    await entry?.$1.pause();
    if (_current != null) {
      _events.add(PreviewEvent(_current!, PreviewStatus.paused));
    }
  }

  @override
  Future<void> resume() async {
    final entry = _players[_current];
    if (entry == null) return;
    unawaited(entry.$1.play());
    _tick(DateTime.now());
  }

  @override
  Future<void> keepOnly(Set<String> ids) async {
    for (final id in _players.keys.where((id) => !ids.contains(id)).toList()) {
      await _release(id);
    }
  }

  /// Switches [player] between the real output and `null`. A failure leaves
  /// the clip silent rather than breaking the feed.
  Future<void> _setOutput(mk.Player player, {required bool live}) async {
    final native = player.platform;
    if (native is! mk.NativePlayer) return;
    try {
      await native.setProperty('ao', live ? liveOutput : 'null');
      await native.command(['ao-reload']);
    } catch (_) {}
  }

  Future<void> _release(String id) async {
    final entry = _players.remove(id);
    if (id == _live) _live = null;
    if (id == _current) {
      _current = null;
      _ticker?.cancel();
    }
    await entry?.$1.dispose();
  }

  @override
  Future<void> stop() => keepOnly(const {});

  @override
  Future<void> dispose() async {
    _ticker?.cancel();
    await stop();
    await _events.close();
  }
}

/// Other platforms: one just_audio player per prepared clip, at most three.
class JustAudioPreviewEngine implements PreviewEngine {
  final _players = <String, (ja.AudioPlayer, Duration)>{};
  final _events = StreamController<PreviewEvent>.broadcast();
  String? _current;
  Duration _clip = ExploreEngine.defaultClip;
  bool _loop = false;
  Timer? _ticker;

  @override
  Stream<PreviewEvent> get events => _events.stream;

  @override
  Future<void> load(String id, AudioSourceCandidate source,
      {required Duration start}) async {
    if (_players.containsKey(id)) return;
    while (_players.length >= 3) {
      final oldest =
          _players.keys.firstWhere((key) => key != _current, orElse: () => '');
      if (oldest.isEmpty) break;
      await _release(oldest);
    }
    final player = ja.AudioPlayer();
    _players[id] = (player, start);
    try {
      await player.setAudioSource(
          ja.AudioSource.uri(source.uri, headers: source.headers),
          initialPosition: start);
      await player.setVolume(0);
      if (!_events.isClosed) _events.add(PreviewEvent(id, PreviewStatus.ready));
    } catch (error) {
      if (!_events.isClosed) {
        _events.add(PreviewEvent(id, PreviewStatus.error, error: '$error'));
      }
    }
  }

  @override
  Future<void> play(String id,
      {required Duration start,
      required Duration clip,
      bool loop = false}) async {
    final entry = _players[id];
    if (entry == null) return;
    for (final other in _players.entries) {
      if (other.key != id) unawaited(other.value.$1.pause());
    }
    _players[id] = (entry.$1, start);
    _current = id;
    _clip = clip;
    _loop = loop;
    await entry.$1.seek(start);
    await entry.$1.setVolume(0);
    unawaited(entry.$1.play());
    _tick(DateTime.now());
  }

  void _tick(DateTime started) {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) {
      final id = _current;
      final entry = id == null ? null : _players[id];
      if (id == null || entry == null || !entry.$1.playing) return;
      final (player, start) = entry;
      final elapsed = player.position - start;
      final fadeIn = (DateTime.now().difference(started).inMilliseconds / 350)
          .clamp(0.0, 1.0);
      final fadeOut = _loop
          ? 1.0
          : ((_clip - elapsed).inMilliseconds / 900).clamp(0.0, 1.0);
      unawaited(player.setVolume(min(fadeIn, fadeOut)));
      if (elapsed >= _clip) {
        if (_loop) {
          unawaited(player.seek(start));
          started = DateTime.now();
        } else {
          unawaited(player.pause());
          _events.add(
              PreviewEvent(id, PreviewStatus.ended, position: player.position));
          return;
        }
      }
      _events.add(PreviewEvent(id, PreviewStatus.playing,
          position: player.position, duration: player.duration));
    });
  }

  @override
  Future<void> pause() async {
    final entry = _players[_current];
    await entry?.$1.pause();
    if (_current != null)
      _events.add(PreviewEvent(_current!, PreviewStatus.paused));
  }

  @override
  Future<void> resume() async {
    final entry = _players[_current];
    if (entry == null) return;
    unawaited(entry.$1.play());
    _tick(DateTime.now());
  }

  @override
  Future<void> keepOnly(Set<String> ids) async {
    for (final id in _players.keys.where((id) => !ids.contains(id)).toList()) {
      await _release(id);
    }
  }

  Future<void> _release(String id) async {
    final entry = _players.remove(id);
    if (id == _current) {
      _current = null;
      _ticker?.cancel();
    }
    await entry?.$1.dispose();
  }

  @override
  Future<void> stop() => keepOnly(const {});

  @override
  Future<void> dispose() async {
    _ticker?.cancel();
    await stop();
    await _events.close();
  }
}

/// Demo mode and tests: a timer stands in for audio.
class DemoPreviewEngine implements PreviewEngine {
  final _events = StreamController<PreviewEvent>.broadcast();
  final _loaded = <String, Duration>{};
  String? _current;
  Duration _position = Duration.zero, _start = Duration.zero;
  Duration _clip = ExploreEngine.defaultClip;
  bool _loop = false;
  Timer? _timer;

  /// Ids in the order they were played, for tests.
  final played = <String>[];

  @override
  Stream<PreviewEvent> get events => _events.stream;

  @override
  Future<void> load(String id, AudioSourceCandidate source,
      {required Duration start}) async {
    _loaded[id] = start;
    if (!_events.isClosed) _events.add(PreviewEvent(id, PreviewStatus.ready));
  }

  @override
  Future<void> play(String id,
      {required Duration start,
      required Duration clip,
      bool loop = false}) async {
    if (!_loaded.containsKey(id)) return;
    _current = id;
    _start = _position = start;
    _clip = clip;
    _loop = loop;
    played.add(id);
    _run();
  }

  void _run() {
    _timer?.cancel();
    _emit(PreviewStatus.playing);
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      _position += const Duration(milliseconds: 250);
      if (_position - _start >= _clip) {
        if (_loop) {
          _position = _start;
        } else {
          _timer?.cancel();
          _emit(PreviewStatus.ended);
          return;
        }
      }
      _emit(PreviewStatus.playing);
    });
  }

  void _emit(PreviewStatus status) {
    final id = _current;
    if (id == null || _events.isClosed) return;
    _events.add(PreviewEvent(id, status, position: _position));
  }

  @override
  Future<void> pause() async {
    _timer?.cancel();
    _emit(PreviewStatus.paused);
  }

  @override
  Future<void> resume() async {
    if (_current != null) _run();
  }

  @override
  Future<void> keepOnly(Set<String> ids) async {
    _loaded.removeWhere((id, _) => !ids.contains(id));
    if (_current != null && !ids.contains(_current)) {
      _timer?.cancel();
      _current = null;
    }
  }

  @override
  Future<void> stop() async {
    _timer?.cancel();
    _loaded.clear();
    _current = null;
  }

  @override
  Future<void> dispose() async {
    await stop();
    await _events.close();
  }
}
