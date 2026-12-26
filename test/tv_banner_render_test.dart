import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Renders the Android TV launcher banner (docs/TV.md §5.8): 320 × 180 px,
/// xhdpi, the ARIA monogram and wordmark on the Obsidian background.
///
/// Regenerate after a brand change:
/// `flutter test test/tv_banner_render_test.dart --dart-define=RENDER_TV_BANNER=true`
const _out = 'android/app/src/main/res/drawable-xhdpi/banner_tv.png';

void main() {
  setUpAll(() async {
    await (FontLoader('SpaceGrotesk')
          ..addFont(rootBundle.load('assets/fonts/SpaceGrotesk-Variable.ttf')))
        .load();
  });
  testWidgets('TV banner', (tester) async {
    tester.view.physicalSize = const Size(320, 180);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: const Directionality(
            textDirection: TextDirection.ltr,
            child: ColoredBox(
                color: Color(0xFF0A0A0A),
                child: Center(
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox.square(
                      dimension: 72, child: CustomPaint(painter: _Monogram())),
                  SizedBox(width: 14),
                  Text('ARIA',
                      style: TextStyle(
                          fontFamily: 'SpaceGrotesk',
                          fontSize: 60,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 4,
                          color: Color(0xFFF5F5F5))),
                ]))))));
    expect(tester.takeException(), isNull);
    if (!const bool.fromEnvironment('RENDER_TV_BANNER')) return;
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File(_out)
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(bytes!.buffer.asUint8List());
      image.dispose();
    });
  });
}

/// The launcher monogram (`ic_launcher_foreground.xml`): a ring and a stem on
/// the 1024 artboard, cropped to the 336–728 span that holds them.
class _Monogram extends CustomPainter {
  const _Monogram();

  @override
  void paint(Canvas canvas, Size size) {
    const left = 296.0, span = 472.0;
    final scale = size.width / span;
    canvas
      ..scale(scale)
      ..translate(-left, -left);
    final ink = Paint()..color = const Color(0xFFF5F5F5);
    canvas.drawCircle(const Offset(512, 512), 176,
        Paint()
          ..color = ink.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 80);
    canvas.drawRRect(
        RRect.fromLTRBR(648, 296, 728, 728, const Radius.circular(40)), ink);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
