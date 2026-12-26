import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aria/main.dart';

// macOS screen captures of the real app in demo mode (docs/MACOS.md M7).
// Renders Flutter's own layer, so it needs no Screen Recording permission;
// the native title bar and traffic lights are not in these images.
//
//   flutter test integration_test/macos_ui_capture_test.dart -d macos \
//     --dart-define=CAPTURE_DIR=/absolute/folder
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const dir = String.fromEnvironment('CAPTURE_DIR');

  Future<void> capture(WidgetTester tester, String name) async {
    await tester.pump(const Duration(milliseconds: 400));
    if (dir.isEmpty) return;
    final view = tester.binding.renderViews.first;
    final layer = view.debugLayer! as OffsetLayer;
    final size = view.size;
    final image = await tester.runAsync(() => layer.toImage(Offset.zero & size,
        pixelRatio: tester.view.devicePixelRatio));
    final bytes = await tester
        .runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
    await tester.runAsync(() async {
      await Directory(dir).create(recursive: true);
      await File('$dir/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    });
  }

  for (final size in const [Size(1440, 900), Size(1000, 760), Size(640, 800)]) {
    testWidgets('screens at ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
      // In-memory preferences with onboarding done, so nothing real is touched.
      SharedPreferences.setMockInitialValues({
        'welcomed': true,
        'intro_version': 4,
        'whats_new_version': IntroViewModel.whatsNewVersion
      });
      tester.view.physicalSize = size * tester.view.devicePixelRatio;
      addTearDown(tester.view.resetPhysicalSize);
      final s = MusicSession(persist: false);
      addTearDown(s.close);
      await tester.pumpWidget(AriaApp(session: s));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final tag = '${size.width.toInt()}';
      for (final (index, name) in const [
        (0, 'home'),
        (1, 'search'),
        (2, 'library'),
        (3, 'explore'),
      ]) {
        s.selectTab(index);
        await tester.pump(const Duration(milliseconds: 600));
        await capture(tester, '$tag-$name');
      }
      s.selectTab(0);
      s.play(s.repository.tracks.first);
      await tester.pump(const Duration(seconds: 1));
      await capture(tester, '$tag-home-playing');
    });
  }
}
