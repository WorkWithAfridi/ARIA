// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

void main() {
  test('preferences and collections survive restart', () async {
    SharedPreferences.setMockInitialValues({});
    final s = MusicSession(persist: false);
    if (!s.likes.contains('after')) s.like(songs[1]);
    s.downloads.restore({
      'downloads': ['glass']
    });
    s.setTheme(ThemeMode.dark);
    for (var i = 0; i < 5; i++) s.adjustBand(i, (i + 1).toDouble());
    s.createPlaylist('Night drive');
    s.addPlaylistTrack('Night drive', songs[1]);
    await s.save();
    final restored = MusicSession(persist: false);
    await restored.restore();
    expect(restored.likes.contains('after'), true);
    expect(restored.theme, ThemeMode.dark);
    expect(restored.playlistTracks['Night drive'], ['after']);
    expect(restored.bands, [1, 2, 3, 4, 5, 0, 0, 0, 0, 0]);
    expect(restored.downloaded.contains('glass'), true);
    s.dispose();
    restored.dispose();
  });
  testWidgets('create playlist and add a track', (tester) async {
    final s = MusicSession(persist: false);
    s.selectTab(2);
    await tester.pumpWidget(SessionView(
        session: s,
        builder: (_) => MaterialApp(
            debugShowCheckedModeBanner: false, home: Shell(state: s))));
    await tester.scrollUntilVisible(find.text('Create playlist'), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Create playlist'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Night drive');
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Night drive'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Night drive'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add tracks'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Afterimage'));
    await tester.pumpAndSettle();
    expect(s.playlistTracks['Night drive'], ['after']);
    expect(find.byType(TrackRow), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets('rename, remove and delete playlist through its dialogs',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = MusicSession(persist: false);
    s.createPlaylist('Night drive');
    s.addPlaylistTrack('Night drive', songs[1]);
    await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: stillwaveTheme(Brightness.light),
        home: PlaylistList(s: s)));
    await tester.tap(find.text('Night drive'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit playlist'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Evening rotation');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
        find.text('A playlist with this name already exists'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Midnight drive');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Midnight drive'), findsOneWidget);
    expect(s.playlistTracks['Midnight drive'], ['after']);
    await tester.tap(find.byTooltip('Remove Afterimage from playlist'));
    await tester.pumpAndSettle();
    expect(s.playlistTracks['Midnight drive'], isEmpty);
    await tester.tap(find.byTooltip('Edit playlist'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(s.playlists.contains('Midnight drive'), false);
    expect(find.text('Midnight drive'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });
}
