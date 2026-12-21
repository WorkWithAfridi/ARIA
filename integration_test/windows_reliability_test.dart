import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:stillwave/main.dart';

// Windows check: how many different songs actually start. Searches a spread
// of genres and languages and plays the first hit of each for two seconds.
// Needs network and the core. Prints one line per song.
//
//   flutter test integration_test/windows_reliability_test.dart -d windows
const _queries = [
  'Taylor Swift Anti-Hero',
  'Arijit Singh Tum Hi Ho',
  'Kendrick Lamar HUMBLE',
  'Hans Zimmer Time',
  'BTS Dynamite',
  'Bad Bunny Titi Me Pregunto',
  'Metallica Nothing Else Matters',
  'Lofi hip hop radio beats',
  'Beethoven Moonlight Sonata',
  'Burna Boy Last Last',
  'Fairuz Nassam Alayna El Hawa',
  'Queen Bohemian Rhapsody',
];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  initializePlatformRuntime();
  testWidgets('a spread of songs starts playing', (tester) async {
    final s = MusicSession.live(persist: false);
    var ok = 0;
    final failures = <String>[];
    try {
      await tester.pumpWidget(
          SessionScope(session: s, child: MaterialApp(home: Shell(state: s))));
      await tester.runAsync(() async {
        for (final query in _queries) {
          final results = await s.repository.search(query);
          if (results.isEmpty) {
            failures.add('$query: no results');
            continue;
          }
          final song = results.first;
          s.play(song);
          final end = DateTime.now().add(const Duration(seconds: 45));
          while (!(s.playing && s.position >= 2) &&
              !s.playbackError &&
              DateTime.now().isBefore(end)) {
            await Future<void>.delayed(const Duration(milliseconds: 250));
          }
          final played = s.playing && s.position >= 2;
          // ignore: avoid_print
          print('${played ? 'OK  ' : 'FAIL'} $query -> ${song.title} / '
              '${song.artist}${played ? '' : ' (${s.playbackMessage})'}');
          if (played) {
            ok++;
          } else {
            failures.add('$query: ${s.playbackMessage}');
          }
        }
      });
      // ignore: avoid_print
      print('played $ok of ${_queries.length}');
      expect(ok, greaterThanOrEqualTo(_queries.length - 1),
          reason: failures.join('\n'));
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 13));
      s.dispose();
    }
  });
}
