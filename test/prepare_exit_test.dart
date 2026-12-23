import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

/// An engine that records dispose and can hang in it, as a stuck libmpv
/// handle would.
class _Engine implements AudioEngine {
  _Engine({this.hang = false});
  final bool hang;
  final _snapshots = StreamController<PlaybackSnapshot>.broadcast();
  int disposed = 0;

  @override
  Stream<PlaybackSnapshot> get snapshots => _snapshots.stream;

  @override
  Future<void> dispose() {
    disposed++;
    return hang ? Completer<void>().future : Future.value();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Repo implements MusicRepository, PlaybackResolver {
  @override
  bool get isOnline => true;
  @override
  List<Song> get tracks => [];
  @override
  Future<List<Song>> search(String query) async => [];
  @override
  Future<List<AudioSourceCandidate>> resolve(Song song) async => [];
  @override
  void close() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('prepareExit releases the audio engine before the app quits', () async {
    final engine = _Engine();
    final session =
        MusicSession(persist: false, repository: _Repo(), audioEngine: engine);
    await session.prepareExit();
    expect(engine.disposed, 1);
  });

  test('a stuck engine never holds the quit', () async {
    final engine = _Engine(hang: true);
    final session =
        MusicSession(persist: false, repository: _Repo(), audioEngine: engine);
    final watch = Stopwatch()..start();
    await session.prepareExit(limit: const Duration(milliseconds: 200));
    expect(engine.disposed, 1);
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
  });
}
