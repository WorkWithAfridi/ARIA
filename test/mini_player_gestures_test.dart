import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

void main() {
  testWidgets('mini player artwork flies into the player and back',
      (tester) async {
    final session = MusicSession(persist: false);
    session.play(songs.first);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Align(
                alignment: Alignment.bottomCenter,
                child: SizedBox(width: 360, child: MiniPlayer(s: session))))));
    await tester.pump();
    final tag = tester.widget<Hero>(find.byType(Hero)).tag;

    await tester.drag(find.byType(MiniPlayer), const Offset(0, -90));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(tester.widget<Hero>(find.byType(Hero)).tag, tag);
    expect(find.byType(NowPlaying), findsOneWidget);

    await tester.drag(find.byTooltip('View album'), const Offset(0, 100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 380));
    expect(find.byType(NowPlaying), findsNothing);
    expect(tester.widget<Hero>(find.byType(Hero)).tag, tag);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    session.dispose();
    await tester.pump();
  });

  testWidgets('mini player swipes navigate once and open the player',
      (tester) async {
    final session = MusicSession(persist: false);

    session.playCollection(songs.take(3).toList());
    session.play(songs[1]);
    var opened = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Align(
      alignment: Alignment.bottomCenter,
      child: SizedBox(
          width: 360, child: MiniPlayer(s: session, onTap: () => opened++)),
    ))));
    await tester.pump(const Duration(milliseconds: 600));
    final mini = find.byType(MiniPlayer);
    expect(tester.getSize(mini).height, greaterThanOrEqualTo(76));

    await tester.drag(mini, const Offset(-110, 0));
    await tester.pump();
    expect(session.current.id, songs[0].id);
    await tester.drag(mini, const Offset(110, 0));
    await tester.pump();
    expect(session.current.id, songs[1].id);
    await tester.drag(mini, const Offset(0, -90));
    await tester.pump();
    expect(opened, 1);
    expect(session.current.id, songs[1].id);

    await tester.drag(mini, const Offset(0, 60));
    await tester.pump();
    expect(opened, 1);
    await tester.tap(mini);
    await tester.pump();
    expect(opened, 2);
    final playing = session.playing;
    await tester.tap(find.byTooltip(playing ? 'Pause' : 'Play'));
    await tester.pump();
    expect(session.playing, !playing);
    expect(opened, 2);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    session.dispose();
    await tester.pump();
  });
}
