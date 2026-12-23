import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:stillwave/main.dart';

// Windows check: the native open dialog shows and a cancel returns null.
// Needs something to close the dialog (a person, or tool/close_dialog.ps1).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  initializePlatformRuntime();
  testWidgets('open dialog cancels to null', (tester) async {
    await tester.runAsync(() async {
      final watch = Stopwatch()..start();
      final path = await const MethodChannel('stillwave/desktop')
          .invokeMethod<String>('pickFile', {'save': false});
      // ignore: avoid_print
      print('dialog returned after ${watch.elapsedMilliseconds} ms');
      expect(path, isNull);
      expect(watch.elapsedMilliseconds, greaterThan(1000),
          reason: 'the dialog was shown until it was closed');
    });
  });
}
