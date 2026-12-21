import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

const remote = Song('yt:test', 'Live song', 'Artist', 'Live song', Colors.black,
    Icons.music_note, 180,
    videoId: 'test', artworkUrl: 'https://example.com/cover.jpg');

class CatalogFake implements MusicRepository, PlaybackResolver {
  final pending = <String, Completer<List<Song>>>{};
  bool hold = false;
  @override
  bool get isOnline => true;
  @override
  List<Song> get tracks => [];
  @override
  Future<List<Song>> search(String query) async {
    if (hold) return await (pending[query] = Completer<List<Song>>()).future;
    return [remote];
  }

  @override
  Future<List<AudioSourceCandidate>> resolve(Song song) async => [
        AudioSourceCandidate(
            uri: Uri.https('example.com', '/audio'),
            container: 'mp4',
            codec: 'aac',
            bitrate: 128000)
      ];
  @override
  void close() {}
}

class EngineFake implements AudioEngine {
  final events = StreamController<PlaybackSnapshot>.broadcast();
  int generation = 0;
  Duration position = Duration.zero;
  @override
  Stream<PlaybackSnapshot> get snapshots => events.stream;
  void send(PlaybackStatus status) {
    events.add(PlaybackSnapshot(
        generation: generation,
        status: status,
        position: position,
        duration: const Duration(seconds: 181)));
  }

  @override
  Future<void> play(List<AudioSourceCandidate> sources,
      {required int generation}) async {
    this.generation = generation;
    send(PlaybackStatus.playing);
  }

  @override
  Future<void> pause() async => send(PlaybackStatus.paused);
  @override
  Future<void> resume() async => send(PlaybackStatus.playing);
  @override
  Future<void> seek(Duration position) async {
    this.position = position;
    send(PlaybackStatus.paused);
  }

  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async => events.close();
}

Future<void> flush() => Future<void>.delayed(const Duration(milliseconds: 5));
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('cold-start Play loads the restored current track without searching', () async {
    SharedPreferences.setMockInitialValues({});
    final first = MusicSession(persist: false, repository: CatalogFake(), audioEngine: EngineFake());
    await first.ready;
    first.play(remote);
    await flush();
    await first.save();
    await first.close();
    final engine = EngineFake();
    final restored = MusicSession(persist: false, repository: CatalogFake(), audioEngine: engine);
    await restored.ready;
    await restored.restore();
    expect(restored.current.toJson(), remote.toJson());
    expect(restored.playing, false);
    restored.toggle();
    await flush();
    expect(engine.generation, greaterThan(0));
    expect(restored.playing, true);
    restored.toggle();
    await flush();
    expect(restored.playing, false);
    await restored.close();
  });
  test(
      'asynchronous search discards stale results and registers current metadata',
      () async {
    final repo = CatalogFake()..hold = true;
    final registered = <Song>[];
    final cubit = SearchCubit(repository: repo, register: registered.addAll);
    final old = cubit.submit('older');
    final newer = cubit.submit('newer');
    repo.pending['newer']!.complete([remote]);
    await newer;
    repo.pending['older']!.complete([songs.first]);
    await old;
    expect(cubit.state.results.single.id, remote.id);
    expect(registered, [remote]);
    await cubit.close();
  });
  test(
      'live session follows engine events, seeks and never advances a fake clock',
      () async {
    final repo = CatalogFake();
    final engine = EngineFake();
    final session =
        MusicSession(persist: false, repository: repo, audioEngine: engine);
    expect(session.hasCurrent, false);
    session.play(remote);
    await flush();
    expect(session.hasCurrent, true);
    expect(session.playing, true);
    expect(session.duration, 181);
    session.playback.tick();
    expect(session.position, 0);
    session.toggle();
    await flush();
    expect(session.playing, false);
    session.seek(40);
    await flush();
    expect(engine.position.inSeconds, 40);
    expect(session.position, 40);
    session.toggle();
    await flush();
    expect(session.playing, true);
    session.removeFromQueue(0);
    await flush();
    expect(session.hasCurrent, false);
    expect(session.playing, false);
    await session.close();
  });
  test(
      'remote metadata survives restart for favorites and playlists without stream URLs',
      () async {
    SharedPreferences.setMockInitialValues({});
    final first = MusicSession(
        persist: false, repository: CatalogFake(), audioEngine: EngineFake());
    first.like(remote);
    first.createPlaylist('Live favorites');
    first.addPlaylistTrack('Live favorites', remote);
    await first.save();
    await first.close();
    final restored = MusicSession(
        persist: false, repository: CatalogFake(), audioEngine: EngineFake());
    await restored.restore();
    expect(restored.likes, contains(remote.id));
    expect(restored.tracksForPlaylist('Live favorites').single.videoId, 'test');
    expect(restored.tracksForPlaylist('Live favorites').single, remote);
    final raw = (await SharedPreferences.getInstance()).getString('stillwave')!;
    expect(raw, isNot(contains('/audio')));
    await restored.close();
  });
  test(
      'source selection keeps signatures, prefers AAC and excludes WebM on Apple',
      () {
    AudioSourceCandidate candidate(
            String codec, String container, int bitrate) =>
        AudioSourceCandidate(
            uri: Uri.parse('https://example.com/audio?sig=keep%2Bme&n=a'),
            container: container,
            codec: codec,
            bitrate: bitrate);
    final sorted = selectAudioSources([
      candidate('opus', 'webm', 160000),
      candidate('mp4a.40.2', 'mp4', 128000),
      candidate('aac', 'm4a', 256000)
    ]);
    expect(sorted.first.bitrate, 256000);
    expect(sorted.first.uri.query, 'sig=keep%2Bme&n=a');
    expect(selectAudioSources(sorted, allowWebm: false).length, 2);
    final opus = selectAudioSources(sorted, preferOpus: true);
    expect(opus.first.codec, 'opus');
    expect(selectAudioSources(sorted, preferOpus: true, allowWebm: false)
        .first.bitrate, 256000);
    expect(selectAudioSources(sorted, preferOpus: true, highQuality: false)
        .first.codec, isNot('opus'));
    expect(
        sanitizeError(StateError('https://example.com/private?token=secret')),
        isNot(contains('secret')));
  });

  test('stream quality restores old switches and persists its own choice', () {
    final vm = PreferencesViewModel();
    vm.restore({'quality': false});
    expect(vm.state.streamQuality, StreamQuality.dataSaver);
    vm.restore({'quality': true});
    expect(vm.state.streamQuality, StreamQuality.auto);
    vm.restore({'quality': true, 'streamQuality': 'high'});
    expect(vm.state.streamQuality, StreamQuality.high);
    vm.setStreamQuality(StreamQuality.dataSaver);
    expect(vm.state.quality, isFalse);
    vm.setQuality(true);
    expect(vm.state.streamQuality, StreamQuality.high);
    vm.close();
  });

  test('stream description names codec, bitrate and delivery', () {
    expect(
        describeStream(AudioSourceCandidate(
            uri: Uri.parse('https://example.com/a'),
            container: 'webm',
            codec: 'opus',
            bitrate: 160000)),
        'Opus · 160 kbps · WebM');
    expect(
        describeStream(AudioSourceCandidate(
            uri: Uri.parse('stillwave-sabr://abc'),
            container: 'mp4',
            codec: 'mp4a.40.2',
            bitrate: 0)),
        'AAC · MP4 · SABR');
  });
}
