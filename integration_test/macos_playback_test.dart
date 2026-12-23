import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:stillwave/main.dart';

// macOS vertical slice (docs/MACOS.md M5): real search through the JVM
// sidecar, stream resolution, libmpv playback, pause, seek, next, gapless
// auto-advance and the Now Playing push. Needs network and the development
// sidecar (./android/gradlew -p native/desktop installDist).
//
//   flutter test integration_test/macos_playback_test.dart -d macos
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  initializePlatformRuntime();
  testWidgets('macOS: search, resolve, play, pause, seek, next, gapless',
      (tester) async {
    expect(Features.current.has(Feature.providerSidecar), true);
    expect(Features.current.has(Feature.mpvEngine), true);
    // As MusicSession.live() builds it, with a handle on the engine so the
    // test can see libmpv's own playlist transitions.
    final engine = MpvAudioEngine();
    final s = MusicSession(
        persist: false,
        repository: YoutubeMusicRepository(),
        widgets: DesktopPlatform.instance,
        audioEngine: engine);
    var autoTransitions = 0;
    final transitions = engine.autoTransitions.listen((_) => autoTransitions++);
    final clock = Stopwatch()..start();
    void log(String what) =>
        debugPrint('[macos-slice] ${clock.elapsedMilliseconds} ms  $what');

    Future<void> waitFor(bool Function() condition, String why,
        {int seconds = 60}) async {
      final end = DateTime.now().add(Duration(seconds: seconds));
      while (!condition() && DateTime.now().isBefore(end)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        if (s.playbackError) fail('$why: ${s.playbackMessage}');
      }
      expect(condition(), true, reason: why);
      log(why);
    }

    try {
      await tester.pumpWidget(
          SessionScope(session: s, child: MaterialApp(home: Shell(state: s))));
      await tester.runAsync(() async {
        final found =
            await s.repository.search('Daft Punk Random Access Memories');
        log('search returned ${found.length} songs');
        final songs = found
            .where((song) => song.videoId != null && song.duration > 90)
            .take(3)
            .toList();
        expect(songs.length, greaterThanOrEqualTo(3),
            reason: 'search gives playable songs');
        for (final song in songs) {
          log('  ${song.videoId}  ${song.title} · ${song.artist} (${song.duration} s)');
        }

        final integration = WindowsIntegration(s, DesktopPlatform.instance)
          ..start();
        clock.reset();
        s.playCollection(songs);
        await waitFor(() => s.playing && s.position >= 1,
            'first sound (resolve + buffer + play)');
        expect(s.current.id, songs[0].id);

        s.toggle();
        await waitFor(() => !s.playing, 'pause');
        final paused = s.position;
        await Future<void>.delayed(const Duration(seconds: 2));
        expect(s.position, paused, reason: 'position holds while paused');
        s.toggle();
        await waitFor(() => s.playing, 'resume');

        s.seek(45);
        await waitFor(() => s.position >= 45 && s.playing, 'seek to 45 s');
        // The engine, not just the optimistic UI, must be playing from there.
        await waitFor(() => s.position >= 48 && s.position < 60 && s.playing,
            'playback continues from the seek point');

        clock.reset();
        s.next();
        await waitFor(
            () => s.current.id == songs[1].id && s.playing && s.position >= 1,
            'manual next plays the second song');

        // Gapless: about 8 s into a song the controller resolves the next one
        // and queues it in libmpv. Near the end libmpv moves onto it by itself
        // (an engine auto-transition), with no stop and no new resolve.
        await waitFor(() => s.position >= 11, 'past the pre-resolve point');
        s.seek(songs[1].duration - 10);
        await waitFor(() => s.position >= songs[1].duration - 9,
            'near the end of the second song');
        final before = autoTransitions;
        await waitFor(() => s.current.id == songs[2].id && s.playing,
            'gapless auto-advance to the third song',
            seconds: 45);
        expect(autoTransitions, before + 1,
            reason: 'libmpv rolled into the queued item (gapless)');
        await waitFor(() => s.position >= 2, 'third song plays');

        s.toggle();
        await waitFor(() => !s.playing, 'final pause');
        await integration.dispose();
      });
    } finally {
      await transitions.cancel();
      await tester.pumpWidget(const SizedBox());
      await s.close();
    }
  });
}
