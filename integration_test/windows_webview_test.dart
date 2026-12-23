import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:stillwave/main.dart';

// Windows check: the hidden WebView2 loads a page under the YouTube origin,
// runs a script, and delivers PoTokenBridge calls. Other requests are blocked.
//
//   flutter test integration_test/windows_webview_test.dart -d windows
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  initializePlatformRuntime();
  testWidgets('hidden WebView2 runs a script and reports back', (tester) async {
    final platform = DesktopPlatform.instance;
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.runAsync(() async {
      final events = <Map<String, Object?>>[];
      final sub = platform.webviewEvents.listen(events.add);
      Future<Map<String, Object?>> next(
          bool Function(Map<String, Object?>) test) async {
        final end = DateTime.now().add(const Duration(seconds: 20));
        while (DateTime.now().isBefore(end)) {
          final hit = events.where(test);
          if (hit.isNotEmpty) return hit.first;
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        fail('timed out; saw $events');
      }

      await platform.webview('load', {
        'html': '<!DOCTYPE html><html><body><script>'
            'PoTokenBridge.hello(location.origin, String(typeof fetch));'
            '</script></body></html>',
      });
      final ready = await next((e) => e['type'] == 'ready');
      expect((ready['userAgent'] as String), contains('Edg/'));
      final hello = await next((e) =>
          e['type'] == 'message' && (e['message'] as Map)['name'] == 'hello');
      final args = (hello['message'] as Map)['args'] as List;
      expect(args[0], 'https://www.youtube.com');

      await platform.webview('eval', {
        'script': 'fetch("https://example.com/").then(function(r){'
            'PoTokenBridge.fetched(String(r.status));}).catch(function(e){'
            'PoTokenBridge.fetched("blocked");});'
      });
      final fetched = await next((e) =>
          e['type'] == 'message' && (e['message'] as Map)['name'] == 'fetched');
      // Cross-origin or blocked: the page must not reach the network.
      expect(((fetched['message'] as Map)['args'] as List)[0],
          anyOf('blocked', '403'));

      await platform.webview('close');
      await sub.cancel();
    });
  });
}
