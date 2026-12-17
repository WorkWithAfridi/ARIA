import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

void main() {
  testWidgets('synced lyrics center the current line when opened mid-track',
      (tester) async {
    final lines = List.generate(
        80, (index) => LyricLine(Duration(seconds: index * 2), 'Line $index'));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SizedBox(
                height: 300,
                child: LyricsPanel(
                    lyrics:
                        Future.value(TrackLyrics(lines: lines, synced: true)),
                    position: 70)))));
    await tester.pumpAndSettle();

    final activeLine = find.text('Line 35');
    expect(activeLine, findsOneWidget);
    final centerY = tester.getCenter(activeLine).dy;
    expect(centerY, closeTo(150, 40));
  });
}
