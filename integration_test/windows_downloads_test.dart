import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:stillwave/main.dart';

// Windows check: a real download through the core sidecar. Needs network, a
// built core and (for MP3) STILLWAVE_FFMPEG pointing at ffmpeg.exe.
//
//   flutter test integration_test/windows_downloads_test.dart -d windows
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  initializePlatformRuntime();
  testWidgets('Windows downloads a song and plays it back from disk',
      (tester) async {
    final s = MusicSession.live(persist: false);
    const song = Song('yt:dQw4w9WgXcQ', 'Never Gonna Give You Up',
        'Rick Astley', 'Whenever You Need Somebody', Colors.black,
        Icons.music_note, 212, videoId: 'dQw4w9WgXcQ');
    String? path;
    try {
      await tester.pumpWidget(
          SessionScope(session: s, child: MaterialApp(home: Shell(state: s))));
      await tester.runAsync(() async {
        s.download(song);
        final end = DateTime.now().add(const Duration(seconds: 120));
        while (!s.downloaded.contains(song.id) &&
            DateTime.now().isBefore(end)) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
          final error = s.downloads.state.errors[song.id];
          if (error != null) fail(error);
        }
        expect(s.downloaded.contains(song.id), true);
        path = Uri.parse(s.downloads.state.files[song.id]!).toFilePath();
        expect(File(path!).lengthSync(), greaterThan(100000));

        // It plays from disk without the network.
        s.setOffline(true);
        s.play(song);
        final play = DateTime.now().add(const Duration(seconds: 30));
        while (!(s.playing && s.position >= 2) &&
            DateTime.now().isBefore(play)) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
        expect(s.playing, true);
        expect(s.position, greaterThanOrEqualTo(2));
      });
    } finally {
      if (path != null) {
        try {
          File(path!).deleteSync();
        } catch (_) {}
      }
      await tester.pumpWidget(const SizedBox());
      await s.close();
    }
  });
}
