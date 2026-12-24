import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

/// An in-memory Discord desktop app speaking the real frame format.
class _FakeDiscord implements DiscordPipe {
  _FakeDiscord({this.refuse = false, this.pingFirst = false});
  final bool refuse;
  bool pingFirst;
  final frames = <(int, Map<String, dynamic>)>[];
  final _out = <int>[];
  bool closed = false;

  List<Map<String, dynamic>?> get activities => [
        for (final (op, json) in frames)
          if (op == 1)
            (json['args'] as Map)['activity'] as Map<String, dynamic>?
      ];

  void _reply(int op, Object payload) =>
      _out.addAll(DiscordIpc.encode(op, payload));

  @override
  Future<void> write(List<int> bytes) async {
    final data = ByteData.sublistView(Uint8List.fromList(bytes));
    final op = data.getUint32(0, Endian.little);
    final json = jsonDecode(utf8.decode(bytes.sublist(8)));
    frames.add((op, json as Map<String, dynamic>));
    if (op == 0) {
      if (refuse) {
        _reply(2, {'code': 4000, 'message': 'Invalid Client ID'});
      } else {
        if (pingFirst) _reply(3, {'n': 1});
        _reply(1, {'cmd': 'DISPATCH', 'evt': 'READY', 'data': {}});
      }
    } else if (op == 1) {
      _reply(1, {'cmd': 'SET_ACTIVITY', 'evt': null, 'nonce': json['nonce']});
    }
  }

  @override
  Future<Uint8List> read(int count) async {
    if (_out.length < count) throw StateError('Discord closed');
    final bytes = Uint8List.fromList(_out.sublist(0, count));
    _out.removeRange(0, count);
    return bytes;
  }

  @override
  Future<void> close() async => closed = true;
}

Song _song(
        {String title = 'Night Drive',
        String artist = 'Aurora Lane',
        String? artwork = 'https://lh3.googleusercontent.com/art',
        String? videoId = 'abc123'}) =>
    Song('yt:$videoId', title, artist, 'Late Hours', Colors.black,
        Icons.music_note, 200,
        videoId: videoId, artworkUrl: artwork);

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('protocol', () {
    test('frames are opcode, length, then JSON, little-endian', () {
      final bytes = DiscordIpc.encode(1, {'a': 'é'});
      final header = ByteData.sublistView(bytes);
      expect(header.getUint32(0, Endian.little), 1);
      expect(header.getUint32(4, Endian.little), bytes.length - 8);
      expect(utf8.decode(bytes.sublist(8)), '{"a":"é"}');
    });

    test('handshake answers pings and waits for READY', () async {
      final discord = _FakeDiscord(pingFirst: true);
      await DiscordIpc(discord).handshake('42');
      expect(discord.frames.first.$1, 0);
      expect(discord.frames.first.$2, {'v': 1, 'client_id': '42'});
      expect(discord.frames.map((f) => f.$1), [0, 4]);
    });

    test('a refused client id throws', () async {
      expect(DiscordIpc(_FakeDiscord(refuse: true)).handshake('1'),
          throwsStateError);
    });

    test('endpoints cover pipes, runtime folders, Flatpak and Snap', () {
      final pipes = discordEndpoints(namedPipes: true);
      expect(pipes.first, r'\\?\pipe\discord-ipc-0');
      expect(pipes, hasLength(10));
      final sockets = discordEndpoints(
          namedPipes: false, environment: {'XDG_RUNTIME_DIR': '/run/user/1/'});
      expect(sockets.first, '/run/user/1/discord-ipc-0');
      expect(sockets,
          contains('/run/user/1/app/com.discordapp.Discord/discord-ipc-0'));
      expect(sockets, contains('/run/user/1/snap.discord/discord-ipc-3'));
      expect(sockets, contains('/tmp/discord-ipc-9'));
    });
  });

  group('activity', () {
    test('playing shows song, artist, artwork, progress and a link', () {
      final a = DiscordPresence.activityFor(_song(),
          playing: true, positionMs: 30000, durationMs: 200000, nowMs: 100000)!;
      expect(a['type'], 2);
      expect(a['status_display_type'], 1);
      expect(a['details'], 'Night Drive');
      expect(a['state'], 'Aurora Lane');
      expect(a['timestamps'], {'start': 70000, 'end': 270000});
      expect((a['assets'] as Map)['large_image'],
          'https://lh3.googleusercontent.com/art');
      expect((a['assets'] as Map)['large_text'], 'Late Hours');
      expect((a['buttons'] as List).single, {
        'label': 'Open in YouTube Music',
        'url': 'https://music.youtube.com/watch?v=abc123'
      });
    });

    test('paused drops the progress bar and marks it paused', () {
      final a = DiscordPresence.activityFor(_song(),
          playing: false, positionMs: 0, durationMs: 200000, nowMs: 0)!;
      expect(a.containsKey('timestamps'), isFalse);
      expect((a['assets'] as Map)['small_text'], 'Paused');
    });

    test('local songs use the app icon and have no link', () {
      final a = DiscordPresence.activityFor(
          _song(artwork: 'C:/Music/cover.jpg', videoId: null),
          playing: true,
          positionMs: 0,
          durationMs: 0,
          nowMs: 0)!;
      expect((a['assets'] as Map)['large_image'], 'stillwave');
      expect(a.containsKey('buttons'), isFalse);
      expect(a.containsKey('timestamps'), isFalse);
    });

    test('text fits Discord limits', () {
      final a = DiscordPresence.activityFor(
          _song(title: 'x' * 300, artist: 'A'),
          playing: true,
          positionMs: 0,
          durationMs: 1000,
          nowMs: 0)!;
      expect((a['details'] as String).length, 128);
      expect((a['state'] as String).length, 2);
      expect(
          DiscordPresence.activityFor(_song(title: '  '),
              playing: true, positionMs: 0, durationMs: 1, nowMs: 0),
          isNull);
    });

    test('hidden titles show only the app', () {
      final a = DiscordPresence.activityFor(_song(),
          playing: true,
          positionMs: 0,
          durationMs: 1000,
          nowMs: 0,
          hideTitles: true)!;
      expect(a.containsKey('details'), isFalse);
      expect(a.containsKey('buttons'), isFalse);
      expect(jsonEncode(a), isNot(contains('Night Drive')));
    });
  });

  group('presence', () {
    late _FakeDiscord discord;
    late DateTime now;
    late int connects;
    DiscordPresence make({bool online = true}) {
      connects = 0;
      return DiscordPresence(
          clientId: '42',
          pid: 7,
          clock: () => now,
          debounce: Duration.zero,
          minRetry: const Duration(milliseconds: 5),
          maxRetry: const Duration(milliseconds: 5),
          connect: () async {
            connects++;
            return online ? discord : null;
          });
    }

    setUp(() {
      discord = _FakeDiscord();
      now = DateTime(2026, 12, 24, 12);
    });

    test('sends nothing while off, and does not connect just to clear',
        () async {
      final p = make()..show({'details': 'a'});
      await _settle();
      expect(connects, 0);
      p.show(null);
      p.enable(true);
      await _settle();
      expect(connects, 0);
      expect(p.status.value, DiscordPresenceStatus.waiting);
      await p.close();
    });

    test('shows an activity once and clears it when turned off', () async {
      final p = make()..enable(true);
      p.show({'details': 'Song'});
      p.show({'details': 'Song'});
      await _settle();
      expect(p.status.value, DiscordPresenceStatus.connected);
      expect(discord.activities, [
        {'details': 'Song'}
      ]);
      expect((discord.frames[1].$2['args'] as Map)['pid'], 7);
      p.enable(false);
      await _settle();
      expect(discord.activities.last, isNull);
      expect(discord.closed, isTrue);
      expect(p.status.value, DiscordPresenceStatus.off);
      await p.close();
    });

    test('stays under five updates in twenty seconds', () async {
      final p = make()..enable(true);
      for (var i = 0; i < 8; i++) {
        p.show({'details': 'Song $i'});
        await _settle();
      }
      expect(discord.activities, hasLength(DiscordPresence.rateLimit));
      // The window passes: the newest activity goes out, not the backlog.
      now = now.add(DiscordPresence.rateWindow);
      p.show({'details': 'Song 8'});
      await _settle();
      expect(discord.activities.last, {'details': 'Song 8'});
      expect(discord.activities, hasLength(6));
      await p.close();
    });

    test('keeps retrying while Discord is closed', () async {
      final p = make(online: false)..enable(true);
      p.show({'details': 'Song'});
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(connects, greaterThan(2));
      expect(p.status.value, DiscordPresenceStatus.waiting);
      await p.close();
      expect(p.status.value, DiscordPresenceStatus.off);
    });

    test('a refused handshake is retried, not fatal', () async {
      discord = _FakeDiscord(refuse: true);
      final p = make()..enable(true);
      p.show({'details': 'Song'});
      await _settle();
      expect(p.status.value, DiscordPresenceStatus.waiting);
      expect(discord.activities, isEmpty);
      await p.close();
    });

    test('a paused song clears itself after a while', () async {
      final p = make()..enable(true);
      p.show({'details': 'Song'},
          expireAfter: const Duration(milliseconds: 10));
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(discord.activities, [
        {'details': 'Song'},
        null
      ]);
      await p.close();
    });
  });

  group('session', () {
    late _FakeDiscord discord;
    late MusicSession s;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      discord = _FakeDiscord();
      s = MusicSession(
          persist: false,
          discord: DiscordPresence(
              clientId: '42',
              debounce: Duration.zero,
              connect: () async => discord));
      await s.ready;
      await _settle();
    });
    tearDown(() => s.dispose());

    test('off by default: playing sends nothing', () async {
      final song = s.availableTracks.first;
      s.playFromCollection(song, [song]);
      await _settle();
      expect(discord.frames, isEmpty);
      expect(s.preferences.state.discordPresence, isFalse);
    });

    test('turned on, the current song shows and hiding it clears it', () async {
      s.setDiscordPresence(true);
      final song = s.availableTracks.first;
      s.playFromCollection(song, [song]);
      await _settle();
      expect(discord.activities.last?['details'], song.title);
      s.hideTrack(song);
      await _settle();
      expect(discord.activities.last, isNull);
    });

    test('hidden titles reach Discord without the song', () async {
      s.setDiscordPresence(true);
      s.setDiscordHideTitles(true);
      final song = s.availableTracks.first;
      s.playFromCollection(song, [song]);
      await _settle();
      expect(jsonEncode(discord.activities.last), isNot(contains(song.title)));
    });

    test('the settings survive a restart', () async {
      s.setDiscordPresence(true);
      final restored = PreferencesViewModel()
        ..restore({'discordPresence': true, 'discordHideTitles': true});
      expect(restored.state.discordPresence, isTrue);
      expect(restored.state.discordHideTitles, isTrue);
      expect(PreferencesViewModel().state.discordPresence, isFalse);
    });
  });

  testWidgets('Settings has the Discord switch only when a presence exists',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    Features.debugUse(Features.only(const {}));
    addTearDown(() => Features.debugUse(null));
    final discord = _FakeDiscord();
    final s = MusicSession(
        persist: false,
        discord: DiscordPresence(
            clientId: '42',
            debounce: Duration.zero,
            connect: () async => discord));
    await s.ready;
    await tester.pumpWidget(SessionScope(
        session: s,
        child: MaterialApp(
            theme: stillwaveTheme(Brightness.dark), home: SettingsPage(s: s))));
    await tester.pump(const Duration(milliseconds: 200));
    final toggle = find.text('Show what I\'m listening to on Discord');
    await tester.scrollUntilVisible(toggle, 300,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(toggle);
    await tester.pump();
    expect(find.text('Hide song titles on Discord'), findsNothing);
    await tester.tap(toggle);
    await tester.pump(const Duration(milliseconds: 200));
    expect(s.preferences.state.discordPresence, isTrue);
    expect(find.text('Hide song titles on Discord'), findsOneWidget);
    // Turning it off clears the profile and disconnects.
    s.setDiscordPresence(false);
    await tester.pump(const Duration(seconds: 3));
    expect(s.discordPresence!.status.value, DiscordPresenceStatus.off);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 13));
    s.dispose();
    await tester.pump(const Duration(seconds: 3));
  });
}
