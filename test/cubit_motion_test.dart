// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

void main() {
  test('Cubit snapshots cannot be mutated and previous states stay unchanged',
      () async {
    final library = LibraryCubit();
    final before = library.state;
    library.createPlaylist('Late nights');
    library.addPlaylistTrack('Late nights', songs.first);
    expect(before.playlists.contains('Late nights'), false);
    expect(library.state.playlistTracks['Late nights'], ['glass']);
    expect(() => library.state.likes.add('new'), throwsUnsupportedError);
    expect(() => library.state.playlistTracks['Late nights']!.add('after'),
        throwsUnsupportedError);
    final playback = PlaybackCubit();
    final old = playback.state;
    playback.addToQueue(songs[4], next: true);
    expect(old.queue[1], songs[1]);
    expect(playback.state.queue[1], songs[4]);
    expect(() => playback.state.queue.clear(), throwsUnsupportedError);
    await library.close();
    await playback.close();
  });
  testWidgets('progress only rebuilds progress subscribers', (tester) async {
    final session = MusicSession(persist: false);
    var metadata = 0, progress = 0;
    await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Column(children: [
          SessionView(
              session: session,
              aspects: const [SessionAspect.track],
              builder: (_) {
                metadata++;
                return Text(session.current.title);
              }),
          SessionView(
              session: session,
              aspects: const [SessionAspect.progress],
              builder: (_) {
                progress++;
                return Text('${session.position}');
              })
        ])));
    session.play(songs.first);
    await tester.pump();
    metadata = 0;
    progress = 0;
    await tester.pump(const Duration(seconds: 1));
    expect(metadata, 0);
    expect(progress, 1);
    await tester.pumpWidget(const SizedBox());
    await session.close();
  });
  testWidgets(
      'intro moves forward and back, persists completion, and can replay',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final session = MusicSession(persist: false);
    session.intro.replay();
    await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: stillwaveTheme(Brightness.light),
        home: IntroFlow(s: session)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(session.intro.state.page, 1);
    expect(find.text('Keep what moves you.'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous intro page'));
    await tester.pumpAndSettle();
    expect(session.intro.state.page, 0);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(session.intro.state.page, 2);
    await tester.tap(find.text('Start listening'));
    await tester.pumpAndSettle();
    expect(session.intro.state.complete, true);
    expect((await SharedPreferences.getInstance()).getInt('intro_version'),
        IntroCubit.version);
    session.intro.replay();
    await tester.pumpAndSettle();
    expect(session.intro.state.complete, false);
    expect(session.intro.state.page, 0);
    await tester.pumpWidget(const SizedBox());
    await session.close();
  });
  testWidgets('intro skip and transitions respect reduced motion',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final session = MusicSession(persist: false);
    session.intro.replay();
    await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!),
        home: IntroFlow(s: session)));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(IntroFlow));
    expect(motionDuration(context), Duration.zero);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(session.intro.state.page, 1);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(session.intro.state.complete, true);
    await tester.pumpWidget(const SizedBox());
    await session.close();
  });
  testWidgets('tab switching preserves search query and controller',
      (tester) async {
    final session = MusicSession(persist: false);
    await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: stillwaveTheme(Brightness.light),
        home: Shell(state: session)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Lunar');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Lunar');
    expect(session.search.state.query, 'Lunar');
    await tester.pumpWidget(const SizedBox());
    await session.close();
  });
}
