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
    session.dispose();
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
        // The intro's album wall drifts forever; settle with reduced motion.
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!),
        home: IntroFlow(s: session)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(session.intro.state.page, 1);
    expect(find.text('What’s inside'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(session.intro.state.page, 0);
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(session.intro.state.page, 2);
    await tester.tap(find.text('Nora Vale'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('intro-taste-continue')));
    await tester.pumpAndSettle();
    expect(session.intro.state.page, 3);
    await tester.tap(find.text('Build my home'));
    await tester.pumpAndSettle();
    expect(session.intro.state.complete, true);
    expect((await SharedPreferences.getInstance()).getInt('intro_version'),
        IntroCubit.version);
    expect(session.library.hasSavedCollection('Artist', songs.first.artistId),
        isTrue);
    session.replayIntro();
    await tester.pumpAndSettle();
    expect(session.intro.state.complete, false);
    expect(session.intro.state.page, 0);
    expect(session.intro.state.pickCount, greaterThan(0),
        reason: 'replay keeps earlier picks selected');
    await tester.pumpWidget(const SizedBox());
    session.dispose();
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
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(session.intro.state.page, 1);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(session.intro.state.page, 2);
    expect(session.intro.state.complete, false);
    expect(find.text('Pick a few artists you love'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    session.dispose();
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
    await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false, home: Shell(state: session)));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Lunar');
    await tester.pumpWidget(const SizedBox());
    session.dispose();
  });

  testWidgets('queue clear, add, move and remove rebuild immediately',
      (tester) async {
    final session = MusicSession(persist: false);
    await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: stillwaveTheme(Brightness.light),
        home: QueuePage(s: session)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('You’re all caught up'), findsOneWidget);
    session.addToQueue(songs[2]);
    session.addToQueue(songs[1]);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Queue actions for Afterimage'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play next'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Afterimage')).dy,
        lessThan(tester.getTopLeft(find.text('Lunar Field')).dy));
    await tester.tap(find.byTooltip('Queue actions for Afterimage'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from queue'));
    await tester.pumpAndSettle();
    expect(find.text('Afterimage'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    session.dispose();
  });

  test('legacy playlists receive stable identities without losing contents',
      () async {
    final library = LibraryCubit();
    library.restore({
      'playlists': ['Old mix'],
      'tracks': {
        'Old mix': ['glass', 'after']
      }
    });
    final id = library.state.playlistIds['Old mix'];
    expect(id, isNotNull);
    library.renamePlaylist('Old mix', 'Renamed mix');
    expect(library.state.playlistIds['Renamed mix'], id);
    expect(library.state.playlistTracks['Renamed mix'], ['glass', 'after']);
    await library.close();
  });
}
