import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

class FakeWidgetBridge implements WidgetBridge {
  final controller = StreamController<WidgetCommand>.broadcast();
  final updates = <Map<String, Object?>>[];
  var pending = <WidgetCommand>[];
  @override
  Stream<WidgetCommand> get commands => controller.stream;
  @override
  Future<void> update(Map<String, Object?> snapshot) async =>
      updates.add(jsonDecode(jsonEncode(snapshot)) as Map<String, Object?>);
  @override
  Future<bool> pin(String widget) async => true;
  @override
  Future<List<WidgetCommand>> takePending() async {
    final taken = pending;
    pending = [];
    return taken;
  }
}

Future<void> settle() =>
    Future<void>.delayed(const Duration(milliseconds: 2400));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the snapshot describes the song, the next songs and the picks', () {
    final s = MusicSession(persist: false);
    final snapshot = widgetSnapshot(s, seedColor: 0xFF336699);
    final now = snapshot['nowPlaying']! as Map<String, Object?>;
    expect(now['id'], s.current.id);
    expect(now['title'], s.current.title);
    expect(now['liked'], s.likes.contains(s.current.id));
    expect((snapshot['upNext']! as List).length, lessThanOrEqualTo(4));
    final picks = (snapshot['picks']! as List).cast<Map<String, Object?>>();
    expect(picks, isNotEmpty);
    expect(picks.length, lessThanOrEqualTo(widgetPickLimit));
    expect(picks.first['kind'], 'resume');
    final keys = [for (final p in picks) '${p['kind']}:${p['id']}'];
    expect(keys.toSet().length, keys.length, reason: 'no duplicate tiles');
    expect(picks.where((p) => p['id'] == s.current.id), hasLength(1),
        reason: 'the resume song is not repeated as a pick');
    expect(snapshot['seedColor'], 0xFF336699);

    final sources = snapshot['sources']! as Map<String, Object?>;
    expect(sources.keys, containsAll(['liked', 'downloads', 'playlists']));
    final liked = (sources['liked']! as List).cast<Map<String, Object?>>();
    expect(liked.length, s.favoriteTracks.length.clamp(0, widgetPickLimit));
    expect(liked.every((t) => t['kind'] == 'song'), isTrue);
    final playlists =
        (sources['playlists']! as List).cast<Map<String, Object?>>();
    expect(playlists.every((p) => p['kind'] == 'playlist'), isTrue);
    s.dispose();
  });

  test('a like changes the snapshot; position ticks do not push', () async {
    final bridge = FakeWidgetBridge();
    final s = MusicSession(persist: false, widgets: bridge);
    await s.ready;
    await settle();
    expect(bridge.updates, isNotEmpty);
    final first = bridge.updates.length;

    s.playback.seek(5);
    await settle();
    expect(bridge.updates.length, first, reason: 'progress is not pushed');

    final liked = s.likes.contains(s.current.id);
    s.like(s.current);
    await settle();
    expect(bridge.updates.length, first + 1);
    expect((bridge.updates.last['nowPlaying']! as Map)['liked'], !liked);
    s.dispose();
  });

  test('taps run through the session, including ones from before launch',
      () async {
    final bridge = FakeWidgetBridge()
      ..pending = const [
        WidgetCommand('open', {'target': 'search'})
      ];
    final s = MusicSession(persist: false, widgets: bridge);
    final opened = <String>[];
    await s.ready;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    // The UI registers after the session started: the tap waited for it.
    s.setWidgetOpenHandler(opened.add);
    expect(opened, ['search']);

    final before = s.current.id;
    bridge.controller.add(const WidgetCommand('next'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(s.current.id, isNot(before));

    final song = s.current;
    final want = !s.likes.contains(song.id);
    bridge.controller
        .add(WidgetCommand('like', {'id': song.id, 'liked': want}));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(s.likes.contains(song.id), want);
    // Asking for the state it is already in changes nothing.
    bridge.controller
        .add(WidgetCommand('like', {'id': song.id, 'liked': want}));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(s.likes.contains(song.id), want);

    final upcoming = s.playback.state.queue[1];
    bridge.controller.add(WidgetCommand('jump', {'id': upcoming.id}));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(s.current.id, upcoming.id);

    bridge.controller.add(const WidgetCommand('shuffleLiked'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(s.playback.state.source?.kind, 'Liked Songs');

    final likedSong = s.favoriteTracks.first;
    bridge.controller
        .add(WidgetCommand('playSong', {'id': likedSong.id, 'list': 'liked'}));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(s.current.id, likedSong.id);
    expect(s.playback.state.source?.kind, 'Liked Songs');
    s.dispose();
  });
}
