import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:stillwave/main.dart';

// Windows check: real search/resolve through the core sidecar, libmpv playback,
// gapless auto-advance, pause/resume, seek and equalizer. Needs network and a
// built core (android\gradlew.bat -p native\desktop installDist).
//
//   flutter test integration_test/windows_playback_test.dart -d windows
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  initializePlatformRuntime();
  testWidgets('Windows libmpv playback, gapless next, EQ and seek',
      (tester) async {
    final s = MusicSession.live(persist: false);
    const first = Song(
        'yt:dQw4w9WgXcQ',
        'Never Gonna Give You Up',
        'Rick Astley',
        'Whenever You Need Somebody',
        Colors.black,
        Icons.music_note,
        212,
        videoId: 'dQw4w9WgXcQ');
    const second = Song('yt:iNjGNNoUjkk', 'Within', 'Daft Punk',
        'Random Access Memories', Colors.black, Icons.music_note, 228,
        videoId: 'iNjGNNoUjkk');
    Future<void> waitFor(bool Function() condition, [String why = '']) async {
      final end = DateTime.now().add(const Duration(seconds: 60));
      while (!condition() && DateTime.now().isBefore(end)) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        if (s.playbackError) fail(s.playbackMessage);
      }
      expect(condition(), true, reason: why);
    }

    try {
      await tester.pumpWidget(
          SessionScope(session: s, child: MaterialApp(home: Shell(state: s))));
      await tester.runAsync(() async {
        s.playCollection(const [first, second]);
        await waitFor(() => s.playing && s.position >= 2, 'first track plays');
        expect(s.current.id, first.id);

        // System media controls (media flyout, media keys).
        final integration = WindowsIntegration(s, DesktopPlatform.instance)
          ..start();
        await Future<void>.delayed(const Duration(seconds: 6));
        s.selectPreset('Bass');
        await Future<void>.delayed(const Duration(seconds: 2));
        expect(s.playing, true, reason: 'still playing after EQ preset');

        s.toggle();
        await waitFor(() => !s.playing, 'pause');
        s.toggle();
        await waitFor(() => s.playing, 'resume');

        s.seek(60);
        await waitFor(() => s.position >= 60 && s.playing, 'seek');

        // Gapless: jump near the end and let libmpv roll into the queued song.
        s.seek(first.duration - 8);
        await waitFor(() => s.current.id == second.id && s.playing,
            'auto-advance to the second track');
        await waitFor(() => s.position >= 2, 'second track plays');
        await integration.dispose();
      });
    } finally {
      await tester.pumpWidget(const SizedBox());
      await s.close();
    }
  });
}
