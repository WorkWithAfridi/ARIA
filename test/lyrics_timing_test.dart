import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aria/main.dart';

const _lines = [
  LyricLine(Duration(seconds: 10), 'First'),
  LyricLine(Duration(seconds: 20), 'Second'),
  LyricLine(Duration(seconds: 30), 'Third'),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the active line follows the lead and the offset', () {
    expect(activeLyricLine(_lines, 0), 0, reason: 'before the first line');
    expect(activeLyricLine(_lines, 20000), 0, reason: 'the 250 ms lead');
    expect(activeLyricLine(_lines, 20250), 1);
    // Lyrics 5 s later: the second line lands at 25.25 s.
    expect(activeLyricLine(_lines, 25000, offsetMs: 5000), 0);
    expect(activeLyricLine(_lines, 25250, offsetMs: 5000), 1);
    // Lyrics 12 s earlier: at 8.25 s the second line is already up.
    expect(activeLyricLine(_lines, 8250, offsetMs: -12000), 1);
  });

  test('nudges add up, clamp, and zero forgets the song', () async {
    final vm = LyricsTimingViewModel();
    vm.nudge('a', 500);
    vm.nudge('a', 100);
    expect(vm.state.offsetFor('a'), 600);
    vm.nudge('a', -600);
    expect(vm.state.songs, isEmpty);
    vm.setSong('b', 999999);
    expect(vm.state.offsetFor('b'), LyricsTimingViewModel.limit);
    expect(vm.state.offsetFor('unknown'), 0,
        reason: 'another song is in sync until it is shifted');
    await vm.close();
  });

  test('only the most recent songs are kept', () async {
    final vm = LyricsTimingViewModel();
    for (var i = 0; i < LyricsTimingViewModel.maxSongs + 2; i++) {
      vm.setSong('s$i', 100);
    }
    expect(vm.state.songs.length, LyricsTimingViewModel.maxSongs);
    expect(vm.state.songs.containsKey('s0'), isFalse);
    expect(vm.state.songs.containsKey('s1'), isFalse);
    // Touching a song makes it recent again.
    vm.nudge('s2', 100);
    vm.setSong('new', 100);
    expect(vm.state.songs.containsKey('s2'), isTrue);
    expect(vm.state.songs.containsKey('s3'), isFalse);
    await vm.close();
  });

  test('tapping the heard line makes it the active one', () async {
    final vm = LyricsTimingViewModel();
    // A 12 s intro: "Second" (timed 20 s) is heard at 32 s.
    vm.syncTo('song', _lines[1].at, 32000);
    final offset = vm.state.offsetFor('song');
    expect(activeLyricLine(_lines, 32000, offsetMs: offset), 1);
    expect(activeLyricLine(_lines, 31900, offsetMs: offset), 0);
    expect(vm.state.offsetFor('song'), 32000 - 250 - 20000);
    await vm.close();
  });

  test('offsets survive a restart and bad data is ignored', () async {
    final s = MusicSession(persist: true);
    await s.ready;
    s.lyricsTiming.setSong(s.lyricsTimingKey(s.current), 1500);
    await s.save();
    await s.close();
    final restored = MusicSession(persist: true);
    await restored.ready;
    expect(restored.lyricsOffset, 1500);
    await restored.close();

    final vm = LyricsTimingViewModel()
      ..restore({
        'lyricsOffset': 900,
        'lyricsOffsets': {'a': 'late', 'b': 0, 'c': 120000, 'd': 40},
      });
    expect(vm.state.offsetFor('other'), 0,
        reason: 'the old all-songs offset is no longer read');
    expect(vm.persisted.containsKey('lyricsOffset'), isFalse);
    expect(vm.state.songs, {'c': LyricsTimingViewModel.limit, 'd': 40});
    await vm.close();
  });

  test('offsets read as earlier or later', () {
    expect(describeLyricsOffset(0), 'In sync');
    expect(describeLyricsOffset(1500), 'Lyrics 1.5 s later');
    expect(describeLyricsOffset(-12000), 'Lyrics 12 s earlier');
    expect(describeLyricsOffset(-250), 'Lyrics 0.25 s earlier');
  });

  testWidgets('the timing bar nudges, resets and syncs by tapping a line',
      (tester) async {
    final s = MusicSession(persist: false);
    await tester.pumpWidget(MaterialApp(
        theme: ariaTheme(Brightness.dark),
        home: Scaffold(
            body: LyricsPanel(
                s: s,
                lyrics: Future.value(
                    const TrackLyrics(lines: _lines, synced: true)),
                position: 0,
                positionMilliseconds: 0))));
    await tester.pumpAndSettle();
    final key = s.lyricsTimingKey(s.current);
    expect(find.byKey(const ValueKey('lyrics-line-1')), findsNothing,
        reason: 'lines take taps only while timing');
    await tester.tap(find.byKey(const ValueKey('lyrics-timing')));
    await tester.pumpAndSettle();
    expect(find.text('In sync'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('lyrics-nudge-500')));
    await tester.pumpAndSettle();
    expect(find.text('Lyrics 0.5 s later'), findsOneWidget);
    expect(s.lyricsTiming.state.offsetFor(key), 500);
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(s.lyricsTiming.state.songs, isEmpty);
    await tester.tap(find.byKey(const ValueKey('lyrics-line-2')));
    await tester.pumpAndSettle();
    expect(
        activeLyricLine(_lines, s.positionMilliseconds,
            offsetMs: s.lyricsOffset),
        2);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lyrics-timing-bar')), findsNothing);
    expect(find.text(describeLyricsOffset(s.lyricsOffset)), findsOneWidget,
        reason: 'the closed bar shows the offset');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets('the next song closes the timing bar and starts in sync',
      (tester) async {
    final s = MusicSession(persist: false);
    await s.ready;
    await tester.pumpWidget(MaterialApp(
        theme: ariaTheme(Brightness.dark),
        home: Scaffold(
            body: SessionView(
                session: s,
                aspects: const [SessionAspect.track],
                builder: (context) => LyricsPanel(
                    s: s,
                    lyrics: Future.value(
                        const TrackLyrics(lines: _lines, synced: true)),
                    position: 0,
                    positionMilliseconds: 0)))));
    await tester.pumpAndSettle();
    final first = s.lyricsTimingKey(s.current);
    await tester.tap(find.byKey(const ValueKey('lyrics-timing')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('lyrics-nudge-500')));
    await tester.pumpAndSettle();
    expect(s.lyricsOffset, 500);

    s.next();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(s.lyricsTimingKey(s.current), isNot(first));
    expect(find.byKey(const ValueKey('lyrics-timing-bar')), findsNothing,
        reason: 'another song closes the bar');
    expect(s.lyricsOffset, 0, reason: 'the next song is in sync');
    expect(find.text('Lyrics early or late? Adjust timing'), findsOneWidget,
        reason: 'the control is in plain sight, at the top');
    expect(s.lyricsTiming.state.offsetFor(first), 500,
        reason: 'the first song keeps its own timing');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets('Settings has no lyrics timing page', (tester) async {
    final s = MusicSession(persist: false);
    await tester.pumpWidget(MaterialApp(
        theme: ariaTheme(Brightness.light),
        home: Scaffold(body: SettingsPage(s: s))));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-lyrics-timing')), findsNothing);
    expect(find.text('Lyrics timing'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets('lyrics can open with the timing bar already open',
      (tester) async {
    final s = MusicSession(persist: false);
    await tester.pumpWidget(MaterialApp(
        theme: ariaTheme(Brightness.dark),
        home: Scaffold(
            body: LyricsPanel(
                s: s,
                openTiming: true,
                lyrics: Future.value(
                    const TrackLyrics(lines: _lines, synced: true)),
                position: 0,
                positionMilliseconds: 0))));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lyrics-timing-bar')), findsOneWidget);
    // The bar sits above the lines, where no player dock can cover it.
    expect(
        tester.getTopLeft(find.byKey(const ValueKey('lyrics-timing-bar'))).dy,
        lessThan(tester.getTopLeft(find.text('First')).dy));
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets('the player shows Start radio and offers lyrics timing',
      (tester) async {
    final s = MusicSession(persist: false);
    await s.ready;
    await tester.pumpWidget(
        MaterialApp(theme: ariaTheme(Brightness.dark), home: NowPlaying(s: s)));
    await tester.pumpAndSettle();
    final radio = find.byKey(const ValueKey('player-start-radio'));
    await tester.ensureVisible(radio);
    await tester.pumpAndSettle();
    for (final tooltip in ['Start radio', 'Lyrics', 'Sleep timer', 'Queue']) {
      expect(find.byTooltip(tooltip), findsOneWidget, reason: tooltip);
    }
    final song = s.current;
    await tester.tap(radio);
    await tester.pump();
    expect(find.text('Radio from ${song.title}'), findsOneWidget);
    expect(s.queueSource?.kind, 'Radio');
    expect(s.queueSource?.id, song.id);

    await tester.tap(find.byTooltip('Player options'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('player-option-lyrics-timing')));
    await tester.pumpAndSettle();
    expect(find.byKey(const PageStorageKey('player-lyrics')), findsOneWidget,
        reason: 'Lyrics timing opens the full-screen lyrics');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
    await tester.pump(const Duration(seconds: 15));
  });
}
