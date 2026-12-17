import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

void main() {
  testWidgets('seeking lyrics leaves the player scroll position independent',
      (tester) async {
    final page = ScrollController();
    final bucket = PageStorageBucket();
    final lyrics = Future.value(TrackLyrics(
        lines: List.generate(
            80, (i) => LyricLine(Duration(seconds: i * 2), 'Line $i')),
        synced: true));
    var position = 0;
    late StateSetter update;
    Widget player() => MaterialApp(
        home: Scaffold(
            body: PageStorage(
                bucket: bucket,
                child: StatefulBuilder(builder: (context, setState) {
                  update = setState;
                  return CustomScrollView(
                      key: const PageStorageKey('player'),
                      controller: page,
                      slivers: [
                        SliverToBoxAdapter(
                            child: Column(children: [
                          SizedBox(
                              height: 300,
                              child: LyricsPanel(
                                  lyrics: lyrics, position: position)),
                          Slider(
                              value: position.toDouble(),
                              max: 158,
                              onChanged: (value) =>
                                  update(() => position = value.round())),
                          const SizedBox(height: 700),
                        ])),
                      ]);
                }))));

    await tester.pumpWidget(player());
    await tester.pumpAndSettle();
    page.jumpTo(180);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Slider), const Offset(130, 0));
    await tester.pumpAndSettle();
    expect(position, greaterThan(80));
    expect(page.offset, 180);

    page.jumpTo(page.position.maxScrollExtent);
    await tester.pumpAndSettle();
    final bottom = page.offset;
    update(() => position = 8);
    await tester.pumpAndSettle();
    expect(page.offset, bottom);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(player());
    await tester.pumpAndSettle();
    expect(page.offset, bottom);
    await tester.pumpWidget(const SizedBox.shrink());
    page.dispose();
  });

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
