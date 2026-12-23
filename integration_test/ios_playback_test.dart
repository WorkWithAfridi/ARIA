import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:stillwave/main.dart';

// iOS vertical slice (docs/IOS.md Phase 0): real search through the shared
// Kotlin core (StillwaveCore.xcframework over `stillwave/catalog`), stream
// resolution, libmpv playback, pause, seek, next, gapless auto-advance and the
// Now Playing push. Needs network and the core framework
// (./android/gradlew -p native/ios installIosCore).
//
//   flutter test integration_test/ios_playback_test.dart -d <iPhone or simulator>
//
// media_kit's simulator libmpv has no `audiounit` driver, so the test's
// player falls back to libmpv's `null` output there: the whole pipeline runs
// in real time (fetch, demux, decode, seek, gapless) without sound. On a
// device `audiounit` is used. The app itself never falls back to `null`.
// Background and lock-screen behaviour cannot be driven from here; see the
// manual checks in docs/IOS.md.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  initializePlatformRuntime();
  testWidgets('iOS: search, resolve, play, pause, seek, next, gapless',
      (tester) async {
    expect(Features.current.has(Feature.nativeProvider), true);
    expect(Features.current.has(Feature.mpvEngine), true);
    final player = mk.Player(
        configuration: const mk.PlayerConfiguration(
            bufferSize: 64 * 1024 * 1024, title: 'Stillwave'));
    final native = player.platform! as mk.NativePlayer;
    await native.setProperty('ao', 'audiounit,null');
    final engine = MpvAudioEngine(player: player);
    final s = MusicSession(
        persist: false,
        repository: YoutubeMusicRepository(),
        widgets: DesktopPlatform.instance,
        audioEngine: engine);
    var autoTransitions = 0;
    final transitions = engine.autoTransitions.listen((_) => autoTransitions++);
    final clock = Stopwatch()..start();
    void log(String what) =>
        debugPrint('[ios-slice] ${clock.elapsedMilliseconds} ms  $what');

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
        log('libmpv audio filters: ${await LibmpvFilters.probe()}');
        Future<void> logOutput() async => log('libmpv output '
            '${await native.getProperty('current-ao')}, codec '
            '${await native.getProperty('audio-codec-name')}, format '
            '${await native.getProperty('file-format')}');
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

        // What the core resolves here, before the session does it again.
        final candidates = await CatalogPlatform.resolve(songs[0], {}, true);
        expect(candidates, isNotEmpty, reason: 'the core resolves a stream');
        for (final c in candidates) {
          log('  candidate ${c.container}/${c.codec} ${c.bitrate} bps '
              'via ${c.clientName} expires ${c.expiresAt}');
        }

        final integration = WindowsIntegration(s, DesktopPlatform.instance)
          ..start();
        clock.reset();
        s.playCollection(songs);
        await waitFor(() => s.playing && s.position >= 1,
            'first sound (resolve + buffer + play)');
        expect(s.current.id, songs[0].id);
        await logOutput();

        s.toggle();
        await waitFor(() => !s.playing, 'pause');
        final paused = s.position;
        await Future<void>.delayed(const Duration(seconds: 2));
        expect(s.position, paused, reason: 'position holds while paused');
        s.toggle();
        await waitFor(() => s.playing, 'resume');

        s.seek(45);
        await waitFor(() => s.position >= 45 && s.playing, 'seek to 45 s');
        await waitFor(() => s.position >= 48 && s.position < 60 && s.playing,
            'playback continues from the seek point');

        clock.reset();
        s.next();
        await waitFor(
            () => s.current.id == songs[1].id && s.playing && s.position >= 1,
            'manual next plays the second song');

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
