import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:stillwave/main.dart';

// Native/network check. The host sends Home and media-next after BACKGROUND_READY.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Android background playback and external queue controls',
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
    Future<void> waitFor(bool Function() condition) async {
      final end = DateTime.now().add(const Duration(seconds: 55));
      while (!condition() && DateTime.now().isBefore(end)) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        if (s.playbackError) fail(s.playbackMessage);
      }
      expect(condition(), true);
    }

    try {
      await tester.pumpWidget(
          SessionScope(session: s, child: MaterialApp(home: Shell(state: s))));
      s.playCollection(const [first, second]);
      await tester.runAsync(() async {
        await waitFor(() => s.playing && s.position >= 2);
        s.selectPreset('Bass');
        final initial = s.position;
        // ignore: avoid_print
        print('BACKGROUND_READY');
        await waitFor(
            () => s.current.id == second.id && s.playing && s.position >= 2);
        expect(initial, greaterThanOrEqualTo(2));
        // ignore: avoid_print
        print('BACKGROUND_NEXT_CONFIRMED');
        await waitFor(() => !s.playing);
        // ignore: avoid_print
        print('BACKGROUND_PAUSE_CONFIRMED');
        await waitFor(() => s.playing);
        // ignore: avoid_print
        print('BACKGROUND_RESUME_CONFIRMED');
        await Future<void>.delayed(const Duration(seconds: 4));
      });
    } finally {
      await tester.pumpWidget(const SizedBox());
      await s.close();
    }
  });
}
