import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:aria/main.dart';

// A loopback stream that breaks mid-song reaches libmpv as an ordinary end of
// file. On macOS that skipped to the next song about a minute into every
// track; it must be recovered as a failed source instead.
void main() {
  late _FakePlayer player;
  late MpvAudioEngine engine;
  late List<PlaybackSnapshot> snapshots;
  late List<int> transitions;

  AudioSourceCandidate source(String path) => AudioSourceCandidate(
      uri: Uri.parse('http://127.0.0.1:1/$path'),
      container: 'webm',
      codec: 'opus',
      bitrate: 132286);

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 20));

  Future<void> playUntil(Duration position, List<AudioSourceCandidate> sources,
      {AudioSourceCandidate? next}) async {
    await engine.play(sources, generation: 1);
    player.duration.add(const Duration(seconds: 175));
    player.playing.add(true);
    if (next != null) {
      await engine.enqueueNext(next, generation: 2);
    }
    player.position.add(position);
    await settle();
  }

  setUp(() {
    player = _FakePlayer();
    engine = MpvAudioEngine(player: player);
    snapshots = [];
    transitions = [];
    engine.snapshots.listen(snapshots.add);
    engine.autoTransitions.listen(transitions.add);
  });

  tearDown(() => engine.dispose());

  test('an early end of file opens the next candidate at the same position',
      () async {
    await playUntil(
        const Duration(seconds: 59), [source('broken'), source('fresh')]);
    player.endOfFile();
    await settle();
    expect(
        player.opened.map((uri) => uri.split('/').last), ['broken', 'fresh']);
    expect(player.seeks.last, const Duration(seconds: 59));
    expect(
        snapshots.map((s) => s.status), isNot(contains(PlaybackStatus.ended)));
  });

  test('an early end with no candidate left is an error, not the end',
      () async {
    await playUntil(const Duration(seconds: 59), [source('broken')]);
    player.endOfFile();
    await settle();
    final last = snapshots.last;
    expect(last.status, PlaybackStatus.error);
    expect(last.error, isNotNull);
    expect(last.position, const Duration(seconds: 59));
    expect(
        snapshots.map((s) => s.status), isNot(contains(PlaybackStatus.ended)));
  });

  test('the real end of the song still ends it', () async {
    await playUntil(
        const Duration(milliseconds: 174600), [source('a'), source('b')]);
    player.endOfFile();
    await settle();
    expect(snapshots.last.status, PlaybackStatus.ended);
    expect(player.opened, hasLength(1));
  });

  test('rolling onto the queued song early is recovered, not a transition',
      () async {
    await playUntil(
        const Duration(seconds: 59), [source('broken'), source('fresh')],
        next: source('next'));
    player.moveTo(1);
    await settle();
    expect(transitions, isEmpty);
    expect(player.opened.last.split('/').last, 'fresh');
    expect(player.seeks.last, const Duration(seconds: 59));
  });

  test('rolling onto the queued song at the end is a gapless transition',
      () async {
    await playUntil(const Duration(milliseconds: 174800), [source('a')],
        next: source('next'));
    player.moveTo(1);
    await settle();
    expect(transitions, [2]);
    expect(player.opened, hasLength(1));
  });

  test('an audio output failure is not blamed on the source', () async {
    await playUntil(Duration.zero, [source('good'), source('other')]);
    player.error.add('Could not open/initialize audio device -> no sound.');
    player.endOfFile();
    await settle();
    expect(player.opened.map((uri) => uri.split('/').last), ['good']);
    final last = snapshots.last;
    expect(last.status, PlaybackStatus.error);
    expect(last.outputUnavailable, isTrue);
    expect(last.error, MpvAudioEngine.outputUnavailableMessage);
  });

  test('a stream error still moves to the next candidate', () async {
    await playUntil(const Duration(seconds: 5), [source('bad'), source('ok')]);
    player.error.add('tcp: Connection reset by peer');
    await settle();
    expect(player.opened.map((uri) => uri.split('/').last), ['bad', 'ok']);
    expect(snapshots.last.outputUnavailable, isFalse);
  });
}

class _FakePlayer implements mk.Player {
  final playing = StreamController<bool>.broadcast(sync: true);
  final completed = StreamController<bool>.broadcast(sync: true);
  final position = StreamController<Duration>.broadcast(sync: true);
  final duration = StreamController<Duration>.broadcast(sync: true);
  final buffering = StreamController<bool>.broadcast(sync: true);
  final playlist = StreamController<mk.Playlist>.broadcast(sync: true);
  final error = StreamController<String>.broadcast(sync: true);
  final audioDevices =
      StreamController<List<mk.AudioDevice>>.broadcast(sync: true);
  final opened = <String>[];
  final seeks = <Duration>[];
  var _medias = <mk.Media>[];
  var _index = 0;
  var _state = const mk.PlayerState();

  void endOfFile() {
    playing.add(false);
    completed.add(true);
  }

  void moveTo(int index) {
    _index = index;
    _publish();
  }

  void _publish() {
    final list = mk.Playlist(List.of(_medias), index: _index);
    _state = _state.copyWith(playlist: list);
    playlist.add(list);
  }

  @override
  mk.PlayerState get state => _state;

  @override
  late final mk.PlayerStream stream = _FakeStream(this);

  @override
  mk.PlatformPlayer? platform;

  @override
  Future<void> open(mk.Playable playable, {bool play = true}) async {
    final media = playable as mk.Media;
    opened.add(media.uri);
    _medias = [media];
    _index = 0;
    _publish();
  }

  @override
  Future<void> add(mk.Media media) async {
    _medias = [..._medias, media];
    _publish();
  }

  @override
  Future<void> remove(int index) async {
    _medias = [..._medias]..removeAt(index);
    _publish();
  }

  @override
  Future<void> seek(Duration duration) async => seeks.add(duration);
  @override
  Future<void> play() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _FakeStream implements mk.PlayerStream {
  _FakeStream(this._player);
  final _FakePlayer _player;
  @override
  Stream<bool> get playing => _player.playing.stream;
  @override
  Stream<bool> get completed => _player.completed.stream;
  @override
  Stream<Duration> get position => _player.position.stream;
  @override
  Stream<Duration> get duration => _player.duration.stream;
  @override
  Stream<bool> get buffering => _player.buffering.stream;
  @override
  Stream<mk.Playlist> get playlist => _player.playlist.stream;
  @override
  Stream<String> get error => _player.error.stream;
  @override
  Stream<List<mk.AudioDevice>> get audioDevices => _player.audioDevices.stream;
  @override
  dynamic noSuchMethod(Invocation invocation) => const Stream<Never>.empty();
}
