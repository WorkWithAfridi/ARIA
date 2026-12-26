import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:aria/main.dart';

const _trackA = Song('a', 'A', 'Artist A', 'A', 180, videoId: 'a');
const _trackB = Song('b', 'B', 'Artist B', 'B', 180, videoId: 'b');

AudioSourceCandidate _source() => AudioSourceCandidate(
      uri: Uri.https('googlevideo.com', '/videoplayback', {'id': 'x'}),
      container: 'mp4',
      codec: 'mp4a.40.2',
      bitrate: 128000,
    );

Future<void> _flush() => Future<void>.delayed(const Duration(milliseconds: 1));

class _PendingResolver implements PlaybackResolver {
  final pending = <String, Completer<List<AudioSourceCandidate>>>{};

  @override
  Future<List<AudioSourceCandidate>> resolve(Song track) =>
      (pending[track.id] = Completer<List<AudioSourceCandidate>>()).future;
}

class _CountingResolver implements PlaybackResolver {
  int calls = 0;

  @override
  Future<List<AudioSourceCandidate>> resolve(Song track) async {
    calls++;
    return [_source()];
  }
}

class _UnavailableResolver implements PlaybackResolver {
  int calls = 0;

  @override
  Future<List<AudioSourceCandidate>> resolve(Song track) async {
    calls++;
    throw StateError('No audio returned.');
  }
}

class _FakeEngine implements AudioEngine {
  final _snapshots = StreamController<PlaybackSnapshot>.broadcast();
  final stops = <int>[];
  final Set<int> failGenerations = {};
  final Set<int> outputFailGenerations = {};

  @override
  Stream<PlaybackSnapshot> get snapshots => _snapshots.stream;

  int playCalls = 0;

  @override
  Future<void> play(
    List<AudioSourceCandidate> sources, {
    required int generation,
  }) async {
    playCalls++;
    if (outputFailGenerations.contains(generation)) {
      _snapshots.add(PlaybackSnapshot(
          generation: generation,
          status: PlaybackStatus.error,
          error: 'No audio output',
          outputUnavailable: true));
      return;
    }
    if (failGenerations.contains(generation)) {
      _snapshots.add(
        PlaybackSnapshot(
          generation: generation,
          status: PlaybackStatus.error,
          error: 'Player error 1',
        ),
      );
      return;
    }
    _snapshots.add(
      PlaybackSnapshot(generation: generation, status: PlaybackStatus.playing),
    );
    _snapshots.add(
      PlaybackSnapshot(
        generation: generation,
        status: PlaybackStatus.playing,
        position: const Duration(seconds: 3),
        duration: const Duration(minutes: 3),
      ),
    );
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  void emit(int generation, PlaybackStatus status,
      {Duration position = Duration.zero}) {
    _snapshots.add(PlaybackSnapshot(
        generation: generation,
        status: status,
        position: position,
        duration: const Duration(minutes: 3)));
  }

  @override
  Future<void> stop() async {
    stops.add(1);
  }

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> dispose() async => _snapshots.close();
}

void main() {
  test('stale playback resolution cannot replace a newer track', () async {
    final resolver = _PendingResolver();
    final engine = _FakeEngine();
    final controller = StreamingPlaybackController(resolver, engine);

    final older = controller.play(_trackA);
    await _flush();
    final newer = controller.play(_trackB);
    await _flush();
    resolver.pending['b']!.complete([_source()]);
    await newer;
    resolver.pending['a']!.complete([_source()]);
    await older;
    await _flush();

    expect(controller.current.track?.id, 'b');
    expect(controller.current.status, PlaybackStatus.playing);
    controller.dispose();
    await engine.dispose();
  });

  test('old playback is stopped before a new source is resolved', () async {
    final resolver = _PendingResolver();
    final engine = _FakeEngine();
    final controller = StreamingPlaybackController(resolver, engine);

    final pending = controller.play(_trackA);
    await _flush();
    expect(engine.stops, isNotEmpty);
    resolver.pending['a']!.complete([_source()]);
    await pending;
    controller.dispose();
    await engine.dispose();
  });

  test('a player failure triggers exactly one fresh resolution', () async {
    final resolver = _CountingResolver();
    final engine = _FakeEngine()..failGenerations.add(1);
    final controller = StreamingPlaybackController(resolver, engine);

    await controller.play(_trackA);
    await _flush();

    expect(resolver.calls, 2);
    expect(engine.playCalls, 2);
    expect(controller.current.status, PlaybackStatus.playing);
    expect(controller.current.error, isNull);
    controller.dispose();
    await engine.dispose();
  });

  test('an audio output failure neither re-resolves nor retries', () async {
    final resolver = _CountingResolver();
    final engine = _FakeEngine()..outputFailGenerations.add(1);
    final controller = StreamingPlaybackController(resolver, engine);
    addTearDown(engine.dispose);
    addTearDown(controller.dispose);

    await controller.play(_trackA);
    await _flush();

    expect(resolver.calls, 1);
    expect(engine.playCalls, 1);
    expect(controller.current.status, PlaybackStatus.error);
    expect(controller.current.error, 'No audio output');
  });

  test('an exhausted resolver reports failure without repeating resolution',
      () async {
    final resolver = _UnavailableResolver();
    final engine = _FakeEngine();
    final controller = StreamingPlaybackController(resolver, engine);
    addTearDown(engine.dispose);
    addTearDown(controller.dispose);

    await controller.play(_trackA);
    await _flush();

    expect(resolver.calls, 1);
    expect(engine.playCalls, 0);
    expect(controller.current.status, PlaybackStatus.error);
  });

  test('persistent player failure ends in a clear error state', () async {
    final resolver = _CountingResolver();
    final engine = _FakeEngine()
      ..failGenerations.add(1)
      ..failGenerations.add(2);
    final controller = StreamingPlaybackController(resolver, engine);

    await controller.play(_trackA);
    await _flush();

    expect(resolver.calls, 2);
    expect(controller.current.status, PlaybackStatus.error);
    expect(controller.current.error, contains('Player error 1'));

    controller.clearError();
    expect(controller.current.error, isNull);
    expect(controller.current.status, PlaybackStatus.idle);
    controller.dispose();
    await engine.dispose();
  });

  test('ended playback is reflected and replay restarts it', () async {
    final resolver = _CountingResolver();
    final engine = _FakeEngine();
    final controller = StreamingPlaybackController(resolver, engine);

    await controller.play(_trackA);
    await _flush();
    engine.emit(1, PlaybackStatus.ended);
    await _flush();
    expect(controller.current.status, PlaybackStatus.ended);

    await controller.toggle();
    await _flush();
    expect(controller.current.status, PlaybackStatus.playing);
    controller.dispose();
    await engine.dispose();
  });

  test('stale playback snapshots do not undo a scrub position', () async {
    final resolver = _CountingResolver();
    final engine = _FakeEngine();
    final controller = StreamingPlaybackController(resolver, engine);

    await controller.play(_trackA);
    await _flush();
    await controller.seek(const Duration(seconds: 90));

    engine.emit(1, PlaybackStatus.playing,
        position: const Duration(seconds: 3));
    await _flush();
    expect(controller.current.position, const Duration(seconds: 90));

    engine.emit(1, PlaybackStatus.playing,
        position: const Duration(seconds: 90));
    await _flush();
    expect(controller.current.position, const Duration(seconds: 90));

    controller.dispose();
    await engine.dispose();
  });
}
