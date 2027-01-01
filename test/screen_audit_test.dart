// ignore_for_file: deprecated_member_use
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aria/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/fonts/InterVariable.ttf'));
    await loader.load();
    for (final font in const {
      'Manrope': 'assets/fonts/ManropeVariable.ttf',
      'SpaceGrotesk': 'assets/fonts/SpaceGrotesk-Variable.ttf'
    }.entries) {
      await (FontLoader(font.key)..addFont(rootBundle.load(font.value))).load();
    }
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    // Material icon font is also available directly in the SDK for test rasterization.
  });
  final sizes = <String, Size>{
    'small-phone': const Size(320, 568),
    'phone': const Size(390, 844),
    'foldable': const Size(673, 841),
    'tablet': const Size(1024, 768),
    'desktop': const Size(1440, 900),
    'tv': const Size(1920, 1080)
  };
  for (final size in sizes.entries) {
    for (final dark in [false, true]) {
      testWidgets('all screens ${size.key} ${dark ? 'dark' : 'light'}',
          (tester) async {
        tester.view.physicalSize = size.value;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final s = MusicSession(persist: false);
        s.downloads.restore({
          'downloads': ['glass']
        });
        final pages = <String, Widget>{
          'home': Shell(state: s),
          'intro': IntroFlow(s: s),
          'splash': SplashPage(s: s),
          'albums': CollectionPage(s: s, title: 'Albums', items: songs),
          'album': CollectionPage(
              s: s,
              title: songs.first.album,
              items: albums.first.tracks,
              kind: 'Album'),
          'artists': CollectionPage(s: s, title: 'Artists', items: songs),
          'artist': CollectionPage(
              s: s,
              title: 'Nora Vale',
              items: songs.where((x) => x.artist == 'Nora Vale').toList(),
              kind: 'Artist'),
          'favorites': CollectionPage(
              s: s, title: 'Favorites', items: const [], kind: 'Favorites'),
          'playlists': PlaylistList(s: s),
          'playlist': CollectionPage(
              s: s,
              title: 'Evening rotation',
              items: const [],
              kind: 'Playlist'),
          'downloads': CollectionPage(
              s: s, title: 'Downloads', items: const [], kind: 'Downloads'),
          'offline-library': CollectionPage(
              s: s,
              title: 'Offline library',
              items: const [],
              kind: 'Offline library'),
          'now-playing': NowPlaying(s: s),
          'queue': QueuePage(s: s),
          'equalizer': EqualizerPage(s: s),
          'presets': PresetsPage(s: s),
          'audio-output': DevicesPage(s: s),
          'appearance': AppearancePage(s: s),
          'playback-preferences': PlaybackPreferences(s: s),
          'system-status': StatusPage(s: s),
          'settings': SettingsPage(s: s),
          'widgets': WidgetsPage(s: s),
          'hidden-music': HiddenRecommendationsPage(s: s),
          'your-taste': TastePage(s: s),
          'backup': LibraryBackupPage(s: s),
          'no-internet': SystemStatePage(s: s, type: 'No internet'),
          'unsupported-audio':
              SystemStatePage(s: s, type: 'Feature unavailable'),
        };
        for (final page in pages.entries) {
          final key = GlobalKey();
          await tester.pumpWidget(MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ariaTheme(dark ? Brightness.dark : Brightness.light),
              home: RepaintBoundary(key: key, child: page.value)));
          await settle(tester);
          expect(tester.takeException(), isNull,
              reason: '${page.key} at ${size.key}');
          if (page.key == 'home' && size.value.width >= 900)
            expect(find.text('Quick picks'), findsOneWidget);
          if (const bool.fromEnvironment('CAPTURE_UI') &&
              (size.key == 'phone' || size.key == 'desktop')) {
            await captureUi(tester, key,
                size.key == 'phone' ? page.key : 'desktop-${page.key}', dark);
          }
          await tester.pumpWidget(const SizedBox());
        }
        for (final tab in [1, 2, 3]) {
          s.selectTab(tab);
          final key = GlobalKey();
          await tester.pumpWidget(MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ariaTheme(dark ? Brightness.dark : Brightness.light),
              home: RepaintBoundary(key: key, child: Shell(state: s))));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull,
              reason: 'tab $tab at ${size.key}');
          if (const bool.fromEnvironment('CAPTURE_UI') &&
              (size.key == 'phone' || size.key == 'desktop'))
            await captureUi(
                tester,
                key,
                '${size.key == 'phone' ? '' : 'desktop-'}${[
                  '',
                  'search',
                  'library',
                  'explore'
                ][tab]}',
                dark);
          await tester.pumpWidget(const SizedBox());
        }
        s.failPlayback();
        final errorKey = GlobalKey();
        await tester.pumpWidget(MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ariaTheme(dark ? Brightness.dark : Brightness.light),
            home: RepaintBoundary(key: errorKey, child: NowPlaying(s: s))));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (const bool.fromEnvironment('CAPTURE_UI') &&
            (size.key == 'phone' || size.key == 'desktop'))
          await captureUi(tester, errorKey,
              '${size.key == 'phone' ? '' : 'desktop-'}playback-failed', dark);
        await tester.pumpWidget(const SizedBox());
        s.dispose();
      });
    }
  }
  testWidgets(
      'like to library, theme across routes, preset and output journeys',
      (tester) async {
    final s = MusicSession(persist: false);
    await tester.pumpWidget(SessionView(
        session: s,
        builder: (_) => MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ariaTheme(Brightness.light),
            darkTheme: ariaTheme(Brightness.dark),
            themeMode: s.theme,
            home: Shell(state: s))));
    await tester.tap(find.byType(MiniPlayer));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Unlike track'));
    await tester.pump();
    expect(s.likes.contains('glass'), false);
    await tester.tap(find.byTooltip('Like track'));
    await tester.pump();
    expect(s.likes.contains('glass'), true);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Liked Songs'));
    await tester.pumpAndSettle();
    expect(find.text('Glass Tides'), findsWidgets);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(s.theme, ThemeMode.dark);
    expect(Theme.of(tester.element(find.text('Theme'))).brightness,
        Brightness.dark);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Equalizer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Flat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bass'));
    await tester.pumpAndSettle();
    expect(s.bands.first, 8);
    await tester.drag(find.byType(Slider).first, const Offset(40, 0));
    await tester.pumpAndSettle();
    expect(s.preset, 'Custom');
    await tester.scrollUntilVisible(find.text('Save preset'), 150);
    await tester.tap(find.text('Save preset'));
    await tester.pumpAndSettle();
    expect(s.customBands, s.bands);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Audio output'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bluetooth headphones'));
    await tester.pumpAndSettle();
    expect(s.device, 'Bluetooth headphones');
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });
  testWidgets('track sheet download to offline library and artist route',
      (tester) async {
    final s = MusicSession(persist: false);
    await tester.pumpWidget(SessionView(
        session: s,
        builder: (_) => MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ariaTheme(Brightness.light),
            home: Shell(state: s))));
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Glass Tides');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Actions for Glass Tides').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Download'), 200,
        scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Download'));
    await tester.pump();
    expect(s.downloading.containsKey('glass'), true);
    await tester.pump(const Duration(seconds: 3));
    expect(s.downloaded.contains('glass'), true);
    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Offline library'), 150,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Offline library'));
    await tester.pumpAndSettle();
    expect(find.byType(TrackRow), findsOneWidget);
    await tester.tap(find.byTooltip('Actions for Glass Tides'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Go to artist'));
    await tester.pumpAndSettle();
    expect(find.text('Top songs'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });
  testWidgets('splash and onboarding finish without overflow', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final s = MusicSession(persist: false);
    await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ariaTheme(Brightness.light),
        // The welcome wall drifts forever; settle with reduced motion.
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!),
        home: EntryPage(s: s)));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
    expect(find.text('All your music.\nTuned to you.'), findsOneWidget);
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.text('Pick a few artists you love'), findsOneWidget);
    await tester.tap(find.text('Nora Vale'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Build my home'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsWidgets);
    expect(tester.takeException(), isNull);
    // Home's artwork colours time out after 12 s; let that timer finish.
    await tester.pump(const Duration(seconds: 13));
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });
  testWidgets('visual states and track actions remain usable', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = MusicSession(persist: false);
    s.selectTab(1);
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: SessionView(
            session: s,
            builder: (_) => MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: ariaTheme(Brightness.light),
                home: Shell(state: s)))));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Glass Tides');
    await tester.pumpAndSettle();
    if (const bool.fromEnvironment('CAPTURE_UI'))
      await captureUi(tester, key, 'search-results', false);
    await tester.tap(find.byTooltip('Actions for Glass Tides'));
    await tester.pumpAndSettle();
    if (const bool.fromEnvironment('CAPTURE_UI'))
      await captureUi(tester, key, 'track-menu', false);
    await tester.tap(find.text('Go to album'));
    await tester.pumpAndSettle();
    expect(find.byType(TrackRow), findsNWidgets(4));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Nothing matches this');
    await tester.pumpAndSettle();
    expect(find.text('No results'), findsOneWidget);
    if (const bool.fromEnvironment('CAPTURE_UI'))
      await captureUi(tester, key, 'search-empty', false);
    s.setOffline(true);
    s.selectTab(0);
    await tester.pumpAndSettle();
    expect(find.text('No music saved yet'), findsOneWidget);
    if (const bool.fromEnvironment('CAPTURE_UI'))
      await captureUi(tester, key, 'offline-empty', false);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });
}

/// Settles a page; onboarding keeps a slow ambient animation running, so a
/// bounded pump stands in when the frame never goes idle.
Future<void> settle(WidgetTester tester) async {
  try {
    await tester.pumpAndSettle(
        const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 5));
  } on FlutterError {
    await tester.pump(const Duration(seconds: 1));
  }
}

Future<void> captureUi(
    WidgetTester tester, GlobalKey key, String name, bool dark) async {
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory('build/ui-review/${dark ? 'dark' : 'light'}')
      ..createSync(recursive: true);
    File('${dir.path}/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
  });
}
