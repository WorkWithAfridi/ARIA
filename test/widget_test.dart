// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aria/main.dart';

void main() {
  test('playback, likes, seeking and queue share state', () {
    final s = MusicSession(persist: false);
    s.play(songs[1]);
    expect(s.current.id, 'after');
    s.seek(80);
    expect(s.position, 80);
    final wasLiked = s.likes.contains('after');
    s.like(songs[1]);
    expect(s.likes.contains('after'), !wasLiked);
    s.toggle();
    expect(s.playing, false);
    s.next();
    expect(s.current.id, 'lunar');
    s.dispose();
  });
  testWidgets('timer advances, repeats and downloads complete', (tester) async {
    final s = MusicSession(persist: false);
    s.play(songs.first);
    await tester.pump(const Duration(seconds: 2));
    expect(s.position, 2);
    s.setRepeat(true);
    s.seek(s.current.duration - 1);
    await tester.pump(const Duration(seconds: 1));
    expect(s.position, 0);
    s.download(songs.first);
    await tester.pump(const Duration(seconds: 3));
    expect(s.downloaded.contains('glass'), true);
    s.dispose();
  });
  testWidgets('search, player and queue navigation', (tester) async {
    // A phone, where the mini player floats over the tabs.
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = MusicSession(persist: false);
    await tester.pumpWidget(SessionView(
        session: s,
        builder: (context) => MaterialApp(
            debugShowCheckedModeBanner: false, home: Shell(state: s))));
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Afterimage');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TrackRow).first);
    await tester.pump();
    expect(s.current.id, 'after');
    s.addToQueue(songs[2]);
    await tester.tap(find.byType(MiniPlayer));
    await tester.pumpAndSettle();
    expect(find.text('Now Playing'), findsOneWidget);
    await tester.tap(find.text('Queue'));
    await tester.pumpAndSettle();
    expect(find.byType(ReorderableListView), findsOneWidget);
    await tester.tap(find.text('Lunar Field'));
    await tester.pump();
    expect(s.current.id, 'lunar');
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });
  for (final size in [
    const Size(390, 844),
    const Size(320, 568),
    const Size(1200, 800)
  ]) {
    testWidgets('player and EQ fit $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final s = MusicSession(persist: false);
      await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false, home: NowPlaying(s: s)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false, home: EqualizerPage(s: s)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });
  }
}
