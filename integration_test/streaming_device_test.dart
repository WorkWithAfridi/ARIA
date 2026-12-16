import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:stillwave/main.dart';

// Deliberately separate from deterministic unit tests: requires a connected
// native target and a network connection. Never logs temporary stream URLs.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Skrillex search plays the credited Mind collaboration',
      (tester) async {
    final session = MusicSession.live(persist: false);
    try {
      await tester.pumpWidget(SessionScope(
          session: session,
          child: MaterialApp(
              theme: stillwaveTheme(Brightness.dark),
              home: Shell(state: session))));
      session.selectTab(1);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(find.byType(TextField), 'Skrillex');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      final searchDeadline = DateTime.now().add(const Duration(seconds: 25));
      while (session.search.state.loading &&
          DateTime.now().isBefore(searchDeadline)) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      final track = session.search.state.results
          .firstWhere((song) => song.title.contains('Mind'));
      await tester.pump();
      await tester.ensureVisible(find.text(track.title));
      await tester.tap(find.text(track.title));

      final playDeadline = DateTime.now().add(const Duration(seconds: 30));
      while (DateTime.now().isBefore(playDeadline)) {
        await tester.pump(const Duration(milliseconds: 200));
        if (session.playbackError) fail(session.playbackMessage);
        if (session.current.id == track.id &&
            session.playing &&
            session.position >= 2) return;
      }
      fail('The Mind collaboration did not start playing.');
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await session.close();
    }
  });

  testWidgets('a tapped Home card streams and seeks on Android',
      (tester) async {
    const track = Song(
        'yt:dQw4w9WgXcQ',
        'Never Gonna Give You Up',
        'Rick Astley',
        'Whenever You Need Somebody',
        Colors.black,
        Icons.music_note,
        212,
        coverId: 'after',
        videoId: 'dQw4w9WgXcQ');
    final session = MusicSession.live(persist: false);
    Future<void> waitForPosition(int position) async {
      final deadline = DateTime.now().add(const Duration(seconds: 28));
      while (DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 200));
        if (session.playbackError) fail(session.playbackMessage);
        if (session.playing && session.position >= position) return;
      }
      fail('The native player did not advance to $position seconds.');
    }

    try {
      await tester.pumpWidget(SessionScope(
          session: session,
          child: MaterialApp(
              home: Scaffold(
                  body: HomeTrackStrip(tracks: const [track], s: session)))));
      await tester.tap(find.text(track.title));
      await waitForPosition(2);
      expect(session.current.id, track.id);
      expect(session.queue.map((song) => song.id), [track.id]);
      session.seek(70);
      await waitForPosition(71);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await session.close();
    }
  });

  testWidgets('the Within catalog entry streams when tapped on Android',
      (tester) async {
    const track = Song('yt:iNjGNNoUjkk', 'Within', 'Daft Punk',
        'Random Access Memories', Colors.black, Icons.music_note, 228,
        coverId: 'after', videoId: 'iNjGNNoUjkk');
    final session = MusicSession.live(persist: false);
    try {
      await tester.pumpWidget(SessionScope(
          session: session,
          child: MaterialApp(
              home: Scaffold(
                  body: HomeTrackStrip(tracks: const [track], s: session)))));
      await tester.tap(find.text(track.title));

      final playDeadline = DateTime.now().add(const Duration(seconds: 26));
      while (DateTime.now().isBefore(playDeadline)) {
        await tester.pump(const Duration(milliseconds: 200));
        if (session.playbackError) fail(session.playbackMessage);
        if (session.current.id == track.id &&
            session.playing &&
            session.position >= 2) return;
      }
      fail('The Daft Punk result did not start playing.');
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await session.close();
    }
  });

  testWidgets('live search, playback, pause, seek and queue on Android',
      (tester) async {
    final session = MusicSession.live(persist: false);
    Future<void> waitFor(bool Function() condition, {int seconds = 45}) async {
      final deadline = DateTime.now().add(Duration(seconds: seconds));
      while (!condition() && DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 300));
        if (session.playbackError)
          fail('Playback failed: ${session.playbackMessage}');
      }
      expect(condition(), true,
          reason: 'Timed out waiting for live playback state');
    }

    try {
      await tester.pumpWidget(SessionScope(
          session: session,
          child: MaterialApp(
              theme: stillwaveTheme(Brightness.dark),
              home: Shell(state: session))));
      session.selectTab(1);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(
          find.byType(TextField), 'Set Fire to the Rain Adele');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await waitFor(() => !session.search.state.loading);
      expect(session.search.state.error, isEmpty);
      final results = session.search.state.results;
      expect(results, isNotEmpty);
      final candidates = results
          .where((song) =>
              song.duration > 120 &&
              song.artist.toLowerCase().contains('adele'))
          .take(12)
          .toList();
      expect(candidates, isNotEmpty,
          reason: 'The live search returned no long Adele tracks.');
      final playable = <Song>[];
      for (final candidate in candidates) {
        session.playCollection([candidate]);
        final deadline = DateTime.now().add(const Duration(seconds: 25));
        while (!session.playing &&
            !session.playbackError &&
            DateTime.now().isBefore(deadline)) {
          await tester.pump(const Duration(milliseconds: 300));
        }
        if (session.playing) playable.add(candidate);
        if (playable.length == 2) break;
      }
      expect(playable.length, 2,
          reason:
              'Could not resolve two playable results from live YouTube search.');
      final first = playable.first;
      final second = playable.last;
      session.playFromCollection(first, playable);
      await waitFor(() => session.playing && session.position >= 3,
          seconds: 70);
      expect(session.duration, greaterThan(100));
      expect(find.byType(MiniPlayer), findsOneWidget);
      debugPrint(
          'LIVE_CHECK first=${first.title}; position=${session.position}; duration=${session.duration}');
      session.toggle();
      await waitFor(() => !session.playing);
      final paused = session.position;
      await tester.pump(const Duration(seconds: 2));
      expect((session.position - paused).abs(), lessThanOrEqualTo(1));
      session.seek(30);
      await waitFor(() => session.position >= 29);
      session.toggle();
      await waitFor(() => session.playing && session.position >= 32);
      session.like(first);
      session.createPlaylist('Live verification');
      session.addPlaylistTrack('Live verification', first);
      expect(
          session.tracksForPlaylist('Live verification').single.id, first.id);
      await tester.tap(find.byType(MiniPlayer));
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('Now Playing'), findsOneWidget);
      await tester.tap(find.byTooltip('Open queue'));
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.byType(ReorderableListView), findsOneWidget);
      session.play(second);
      await waitFor(
          () =>
              session.current.id == second.id &&
              session.playing &&
              session.position >= 2,
          seconds: 70);
      debugPrint(
          'LIVE_CHECK second=${second.title}; position=${session.position}; pause/resume/seek/queue passed');
      session.toggle();
      await waitFor(() => !session.playing);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await session.close();
    }
  }, timeout: const Timeout(Duration(minutes: 4)));
}
