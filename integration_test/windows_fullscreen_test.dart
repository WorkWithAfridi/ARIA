import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Native full screen fills the monitor and restores the window',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    await tester.pump(const Duration(seconds: 1));

    final view = View.of(tester.element(find.byType(MaterialApp)));
    final original = view.physicalSize;
    final monitor = view.display.size;
    const channel = MethodChannel('stillwave/windows');

    Future<void> waitForSize(bool Function(Size) matches) async {
      for (var attempt = 0; attempt < 30; attempt++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (matches(view.physicalSize)) return;
      }
      fail('Window ${view.physicalSize}, before $original, monitor $monitor');
    }

    try {
      await channel.invokeMethod<void>('toggleFullscreen');
      await waitForSize((size) => size == monitor);
    } finally {
      await channel.invokeMethod<void>('toggleFullscreen');
      await waitForSize((size) => size == original);
    }
  });
}
