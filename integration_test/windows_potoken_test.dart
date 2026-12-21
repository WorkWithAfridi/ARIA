import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:stillwave/main.dart';

// Windows check: BotGuard runs in the hidden WebView2 and the core mints a real
// PoToken pair. Needs network, the core and the WebView2 runtime.
//
//   flutter test integration_test/windows_potoken_test.dart -d windows
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  initializePlatformRuntime();
  streamsMain();
  testWidgets('mints a PoToken through the hidden WebView2', (tester) async {
    final transport = installProviderSidecar()!;
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.runAsync(() async {
      final first = await transport.invokeMapMethod<String, Object?>(
          'diagnostics.potoken', {'videoId': 'dQw4w9WgXcQ'});
      // ignore: avoid_print
      print('first mint: $first');
      expect(first!['ok'], true, reason: '${first['error']}');
      expect(first['playerTokenLength'] as int, greaterThan(40));
      expect(first['streamTokenLength'] as int, greaterThan(40));

      // A second song reuses the minter and the session token, so it is fast.
      final second = await transport.invokeMapMethod<String, Object?>(
          'diagnostics.potoken', {'videoId': 'kJQP7kiw5Fk'});
      // ignore: avoid_print
      print('second mint: $second');
      expect(second!['ok'], true, reason: '${second['error']}');
      await transport.close();
    });
  });
}

// Streams from clients that need a PoToken, read through the loopback server.
// Reading past the first megabyte matters: a stream with a bad token is cut
// off there.
void streamsMain() {
  testWidgets('tokenized and SABR streams deliver real audio', (tester) async {
    final transport = installProviderSidecar()!;
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.runAsync(() async {
      final modes = <Map<String, Object?>>[
        {'sabrFirst': true},
        {'client': 'WEB_REMIX'},
        {'client': 'WEB_REMIX_SABR'},
        {'client': 'WEB_SABR'},
        {'client': 'WEB_CREATOR'},
      ];
      var delivered = 0;
      for (final mode in modes) {
        List<Map>? candidates;
        try {
          candidates = await transport.invokeListMethod<Map>('resolve',
              {'videoId': 'dQw4w9WgXcQ', 'highQuality': true, ...mode});
        } catch (error) {
          // ignore: avoid_print
          print('$mode -> resolve failed: $error');
        }
        for (final candidate in candidates ?? const <Map>[]) {
          final url = candidate['url'] as String;
          // A SABR placeholder (`sabr://`) is not something to open.
          if (!url.startsWith('http')) continue;
          final client = HttpClient();
          try {
            final request = await client.getUrl(Uri.parse(url));
            request.headers.set('Range', 'bytes=1500000-1800000');
            final response = await request.close().timeout(const Duration(seconds: 40));
            var bytes = 0;
            await for (final chunk in response) {
              bytes += chunk.length;
            }
            // ignore: avoid_print
            print('$mode -> ${candidate['clientName']} sabr=${candidate['sabr']} '
                'status=${response.statusCode} bytes=$bytes');
            if ((response.statusCode == 206 || response.statusCode == 200) && bytes > 100000) {
              delivered++;
            }
          } finally {
            client.close();
          }
        }
      }
      expect(delivered, greaterThan(0));
      await transport.close();
    });
  });
}
