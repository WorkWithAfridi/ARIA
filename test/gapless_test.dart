import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

Song _song(String id) => Song(
    id, 'Song $id', 'Artist $id', 'Album', Colors.black, Icons.music_note, 180,
    videoId: id);

AudioSourceCandidate _source(String id) => AudioSourceCandidate(
      uri: Uri.https('googlevideo.com', '/videoplayback', {'id': id}),
      container: 'mp4',
      codec: 'mp4a.40.2',
      bitrate: 128000,
    );

Future<void> _flush() => Future<void>.delayed(const Duration(milliseconds: 5));

class _Resolver implements PlaybackResolver {
  final calls = <String>[];
  @override
  Future<List<AudioSourceCandidate>> resolve(Song track) async {
    calls.add(track.id);
    return [_source(track.id)];
  }
}

class _GaplessEngine implements GaplessAudioEngine {
  final _snapshots = StreamController<PlaybackSnapshot>.broadcast();
  final _transitions = StreamController<int>.broadcast();
  final played = <String>[];
  final queued = <String>[];
  int clears = 0;
  int? queuedGeneration;
  int generation = 0;

  @override
  Stream<PlaybackSnapshot> get snapshots => _snapshots.stream;
  @override
  Stream<int> get autoTransitions => _transitions.stream;

  @override
  Future<void> play(List<AudioSourceCandidate> sources,
      {required int generation}) async {
    this.generation = generation;
    played.add(sources.first.uri.queryParameters['id']!);
    _snapshots.add(PlaybackSnapshot(
        generation: generation,
        status: PlaybackStatus.playing,
        duration: const Duration(minutes: 3)));
  }

  @override
  Future<void> enqueueNext(AudioSourceCandidate source,
      {required int generation}) async {
    queued.add(source.uri.queryParameters['id']!);
    queuedGeneration = generation;
  }

  @override
  Future<void> clearNext() async {
    clears++;
    queuedGeneration = null;
  }

  /// What the service does when the current song ends with one queued.
  void finishCurrent() {
    final next = queuedGeneration!;
    queuedGeneration = null;
    generation = next;
    _transitions.add(next);
    _snapshots.add(PlaybackSnapshot(
        generation: next,
        status: PlaybackStatus.playing,
        duration: const Duration(minutes: 3)));
  }

  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {
    await _snapshots.close();
    await _transitions.close();
  }
}

void main() {
  test('a prepared song starts by itself without resolving again', () async {
    final resolver = _Resolver();
    final engine = _GaplessEngine();
    final controller = StreamingPlaybackController(resolver, engine);
    final playback =
        PlaybackViewModel(streaming: controller, prepareDelay: Duration.zero);
    final songs = [_song('a'), _song('b'), _song('c')];

    playback.startContext(songs);
    await _flush();
    await _flush();
    expect(engine.played, ['a']);
    expect(engine.queued, ['b']);
    expect(resolver.calls, ['a', 'b']);

    engine.finishCurrent();
    await _flush();
    expect(playback.state.current.id, 'b');
    expect(playback.state.playing, isTrue);
    expect(playback.state.history.last, 'a');
    expect(engine.played, ['a'], reason: 'the engine was never restarted');
    expect(controller.current.track?.id, 'b');

    await _flush();
    expect(engine.queued, ['b', 'c']);

    await playback.close();
    controller.dispose();
    await engine.dispose();
  });

  test('queue edits re-prepare and repeat-one prepares nothing', () async {
    final resolver = _Resolver();
    final engine = _GaplessEngine();
    final controller = StreamingPlaybackController(resolver, engine);
    final playback =
        PlaybackViewModel(streaming: controller, prepareDelay: Duration.zero);

    playback.startContext([_song('a'), _song('b')]);
    await _flush();
    await _flush();
    expect(engine.queued, ['b']);

    playback.addToQueue(_song('x'), next: true);
    await _flush();
    expect(engine.queued, ['b', 'x']);

    playback.setRepeatMode(QueueRepeat.one);
    await _flush();
    expect(engine.queuedGeneration, isNull);

    await playback.close();
    controller.dispose();
    await engine.dispose();
  });

  test('a cached prepared source is used when the user skips to it', () async {
    final resolver = _Resolver();
    final engine = _GaplessEngine();
    final controller = StreamingPlaybackController(resolver, engine);

    await controller.play(_song('a'));
    await _flush();
    await controller.prepareNext(_song('b'), gapless: false);
    expect(engine.queued, isEmpty);
    await controller.play(_song('b'));
    await _flush();
    expect(resolver.calls, ['a', 'b'], reason: 'b resolved only once');
    expect(engine.played, ['a', 'b']);

    controller.dispose();
    await engine.dispose();
  });
}
