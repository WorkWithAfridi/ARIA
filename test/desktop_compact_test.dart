import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

const _desktop = {
  Feature.desktopShell,
  Feature.desktopInput,
  Feature.desktopMenus,
  Feature.desktopExplore,
  Feature.desktopPlayer,
  Feature.desktopLayouts,
};

Future<MusicSession> _pumpShell(WidgetTester tester, Size size,
    {Set<Feature> features = const {
      ..._desktop,
      Feature.desktopCompact
    }}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  Features.debugUse(Features.only(features));
  DesktopController.instance.closePanel();
  final s = MusicSession(persist: false);
  await tester.pumpWidget(SessionScope(
      session: s,
      child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: stillwaveTheme(Brightness.dark,
              pointer: true,
              compact: features.contains(Feature.desktopCompact)),
          home: DesktopInputHost(child: Shell(state: s)))));
  await tester.pumpAndSettle();
  return s;
}

Future<void> _finish(WidgetTester tester, MusicSession s) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 13));
  s.dispose();
}

void main() {
  tearDown(() => Features.debugUse(null));

  group('tokens', () {
    test('the phone set is used unless the flag is on', () {
      Features.debugUse(Features.only(const {}));
      expect(DesktopTokens.enabled, isFalse);
      expect(PhosphorAssetIcon.resolve(20), 20);
      expect(PhosphorAssetIcon.resolve(null), 24);
      Features.debugUse(Features.only(const {Feature.desktopCompact}));
      expect(DesktopTokens.enabled, isTrue);
      // Four fifths of the phone size, and 16 for the standard icon.
      expect(PhosphorAssetIcon.resolve(20), 16);
      expect(PhosphorAssetIcon.resolve(null), 16);
      expect(PhosphorAssetIcon.resolve(20, fixed: true), 20);
    });

    test('compact is smaller than comfortable, which is smaller than phone',
        () {
      expect(DesktopTokens.compact.rowHeight,
          lessThan(DesktopTokens.comfortable.rowHeight));
      expect(DesktopTokens.compact.railWidth, 64);
      expect(DesktopTokens.compact.barHeight, 72);
      expect(DesktopTokens.compact.rowHeight, 52);
    });

    test('cards fill the width in whole columns, never fewer than two', () {
      const t = DesktopTokens.compact;
      expect(t.gridColumns(100), 2);
      expect(t.gridColumns(1200), greaterThan(t.gridColumns(700)));
      expect(t.gridColumns(1300) * 176 + (t.gridColumns(1300) - 1) * t.gridGap,
          lessThanOrEqualTo(1300 + t.gridGap));
    });

    test('desktopCompact ships on Windows, macOS has it at preview', () {
      for (final platform in TargetPlatform.values) {
        final features = Features.resolve(platform, preview: true);
        expect(
            features.has(Feature.desktopCompact),
            platform == TargetPlatform.windows ||
                platform == TargetPlatform.macOS,
            reason: '$platform');
        expect(
            Features.resolve(platform, preview: false)
                .has(Feature.desktopCompact),
            platform == TargetPlatform.windows,
            reason: '$platform shipped');
      }
    });
  });

  group('shell', () {
    testWidgets('the rail is 64 px wide with icons only and tooltips',
        (tester) async {
      final s = await _pumpShell(tester, const Size(1440, 900));
      final rail = find.byType(CompactRail);
      expect(rail, findsOneWidget);
      expect(tester.getSize(rail).width, 64);
      expect(
          find.descendant(of: rail, matching: find.byType(Text)), findsNothing);
      expect(find.byTooltip('Home  Ctrl+1'), findsOneWidget);
      expect(find.byTooltip('Library  Ctrl+3'), findsOneWidget);
      expect(find.byTooltip('Settings'), findsOneWidget);
      await _finish(tester, s);
    });

    testWidgets('the now playing bar is 72 px high', (tester) async {
      final s = await _pumpShell(tester, const Size(1440, 900));
      expect(tester.getSize(find.byType(NowPlayingBar)).height, 72);
      await _finish(tester, s);
    });

    testWidgets('typing in the top bar opens Search with that query',
        (tester) async {
      final s = await _pumpShell(tester, const Size(1440, 900));
      final field = find.descendant(
          of: find.byType(GlobalSearchField), matching: find.byType(TextField));
      expect(field, findsOneWidget);
      await tester.enterText(field, 'nora');
      await tester.pump(const Duration(milliseconds: 400));
      expect(s.tab, NavigationViewModel.search);
      expect(s.search.state.query, 'nora');
      await _finish(tester, s);
    });

    testWidgets('typing in the top bar keeps working from a pushed page',
        (tester) async {
      final s = await _pumpShell(tester, const Size(1440, 900));
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      nav.push(MaterialPageRoute<void>(builder: (_) => PlaylistList(s: s)));
      await tester.pumpAndSettle();
      final field = find.descendant(
          of: find.byType(GlobalSearchField), matching: find.byType(TextField));
      await tester.tap(field);
      await tester.pumpAndSettle();
      // The page is left and the tab's field has the keyboard.
      expect(s.tab, NavigationViewModel.search);
      expect(find.byType(GlobalSearchField), findsOneWidget);
      tester.testTextInput.updateEditingValue(const TextEditingValue(
          text: 'no', selection: TextSelection.collapsed(offset: 2)));
      await tester.pumpAndSettle();
      expect(s.search.state.query, 'no');
      await _finish(tester, s);
    });

    testWidgets('a pinned collection appears on the rail and unpins',
        (tester) async {
      final s = await _pumpShell(tester, const Size(1440, 900));
      final id = s.libraryFeed.shortcuts.first.id;
      expect(find.byKey(ValueKey('rail-pin-$id')), findsNothing);
      s.libraryBrowse.togglePin(id);
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('rail-pin-$id')), findsOneWidget);
      expect(s.libraryBrowse.toJson()['pinned'], [id]);
      s.libraryBrowse.togglePin(id);
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('rail-pin-$id')), findsNothing);
      await _finish(tester, s);
    });

    testWidgets('without the flag the rail keeps its labels', (tester) async {
      final s =
          await _pumpShell(tester, const Size(1440, 900), features: _desktop);
      expect(find.byType(CompactRail), findsNothing);
      expect(find.byType(GlobalSearchField), findsNothing);
      await _finish(tester, s);
    });
  });

  group('remaining pages', () {
    Future<NavigatorState> open(
        WidgetTester tester, Widget Function() page) async {
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      nav.push(MaterialPageRoute<void>(builder: (_) => page()));
      await tester.pumpAndSettle();
      return nav;
    }

    testWidgets('a section page keeps the top bar and rail', (tester) async {
      final s = await _pumpShell(tester, const Size(1440, 900));
      await open(tester, () => PlaylistList(s: s));
      expect(find.byType(DesktopTopBar), findsWidgets);
      expect(find.byTooltip('Back (Alt+←)'), findsWidgets);
      expect(find.text('Playlists'), findsWidgets);
      await _finish(tester, s);
    });

    testWidgets('the rail marks the tool page that is showing', (tester) async {
      final s = await _pumpShell(tester, const Size(1440, 900));
      await open(tester, () => SettingsPage(s: s));
      expect(tester.widget<CompactRail>(find.byType(CompactRail).last).mark,
          'settings');
      await _finish(tester, s);
    });

    testWidgets('a Settings sub-page opens in the right pane', (tester) async {
      final s = await _pumpShell(tester, const Size(1440, 900));
      await open(tester, () => SettingsPage(s: s));
      await tester.tap(find.text('Playback preferences'));
      await tester.pumpAndSettle();
      expect(find.byType(PlaybackPreferences), findsOneWidget);
      // The group list is still there beside the page.
      expect(find.byKey(const ValueKey('settings-group-Your experience')),
          findsOneWidget);
      // Back closes the page and stays in Settings.
      await tester.tap(find.byTooltip('Back (Alt+←)').last);
      await tester.pumpAndSettle();
      expect(find.byType(PlaybackPreferences), findsNothing);
      expect(find.byType(SettingsPage), findsOneWidget);
      await _finish(tester, s);
    });

    testWidgets('the side panel has Playing, Queue and Lyrics tabs',
        (tester) async {
      final s = await _pumpShell(tester, const Size(1440, 900));
      DesktopController.instance.togglePanel(DesktopPanel.queue);
      await tester.pumpAndSettle();
      expect(find.text('Lyrics'), findsOneWidget);
      expect(find.textContaining('Queue'), findsWidgets);
      await tester.tap(find.text('Lyrics'));
      await tester.pumpAndSettle();
      expect(DesktopController.instance.panel, DesktopPanel.lyrics);
      DesktopController.instance.closePanel();
      await _finish(tester, s);
    });

    testWidgets('adding to a playlist uses the compact dialog', (tester) async {
      final s = await _pumpShell(tester, const Size(1440, 900));
      final ctx = tester.element(find.byType(Shell));
      showPlaylistPicker(ctx, s, s.availableTracks.first);
      await tester.pumpAndSettle();
      expect(find.byType(DesktopDialog), findsOneWidget);
      expect(find.text('New playlist'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(DesktopDialog), findsNothing);
      await _finish(tester, s);
    });

    testWidgets('the presets dialog applies a preset', (tester) async {
      final s = await _pumpShell(tester, const Size(1440, 900));
      final ctx = tester.element(find.byType(Shell));
      unawaited(showPresetsDialog(ctx, s));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bass'));
      await tester.pumpAndSettle();
      expect(s.equalizer.state.preset, 'Bass');
      expect(find.byType(DesktopDialog), findsNothing);
      await _finish(tester, s);
    });
  });

  group('equalizer', () {
    Future<MusicSession> pumpEq(WidgetTester tester, Size size) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Features.debugUse(Features.only(const {
        ..._desktop,
        Feature.desktopCompact,
        Feature.equalizer,
        Feature.parametricEq,
        Feature.headphoneCorrection,
      }));
      DesktopController.instance.closePanel();
      final s = MusicSession(persist: false);
      await tester.pumpWidget(SessionScope(
          session: s,
          child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme:
                  stillwaveTheme(Brightness.dark, pointer: true, compact: true),
              home: DesktopInputHost(child: EqualizerPage(s: s)))));
      await tester.pump(const Duration(seconds: 2));
      return s;
    }

    Offset trackCentre(WidgetTester tester, Finder fader) =>
        tester.getTopLeft(fader) +
        Offset(tester.getSize(fader).width / 2, 18 + 84);

    testWidgets('lays out at 1280x760 with five faders and the toolbar',
        (tester) async {
      final s = await pumpEq(tester, const Size(1280, 760));
      expect(tester.takeException(), isNull);
      expect(find.byType(EqFader), findsNWidgets(5));
      expect(find.text('Hold to compare'), findsOneWidget);
      expect(find.byTooltip('Save preset'), findsOneWidget);
      await _finish(tester, s);
    });

    testWidgets('the wheel moves a fader by half a decibel', (tester) async {
      final s = await pumpEq(tester, const Size(1280, 760));
      final fader = find.byType(EqFader).first;
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester
          .sendEventToBinding(pointer.hover(trackCentre(tester, fader)));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, -20)));
      await tester.pump();
      expect(s.equalizer.state.bands[0], 0.5);
      expect(s.equalizer.state.bands[1], 0.5);
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 20)));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 20)));
      await tester.pump();
      expect(s.equalizer.state.bands[0], -0.5);
      await _finish(tester, s);
    });

    testWidgets('arrow keys, Page Up and Backspace edit the focused fader',
        (tester) async {
      final s = await pumpEq(tester, const Size(1280, 760));
      await tester.tapAt(trackCentre(tester, find.byType(EqFader).first));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(s.equalizer.state.bands[0], 0.5);
      await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
      await tester.pump();
      expect(s.equalizer.state.bands[0], 3.5);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(s.equalizer.state.bands[0], 0);
      await _finish(tester, s);
    });

    testWidgets('a disabled equalizer ignores the faders', (tester) async {
      final s = await pumpEq(tester, const Size(1280, 760));
      s.setEq(false);
      await tester.pump();
      final fader = find.byType(EqFader).first;
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester
          .sendEventToBinding(pointer.hover(trackCentre(tester, fader)));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, -20)));
      await tester.pump();
      expect(s.equalizer.state.bands[0], 0);
      await _finish(tester, s);
    });

    testWidgets('the parametric mode shows a table of filters', (tester) async {
      final s = await pumpEq(tester, const Size(1280, 760));
      await tester.tap(find.text('Parametric'));
      await tester.pump();
      expect(find.byType(EqParametricTable), findsOneWidget);
      expect(find.text('Add filter'), findsOneWidget);
      await tester.tap(find.text('Add filter'));
      await tester.pump();
      expect(s.equalizer.state.parametric, hasLength(1));
      expect(find.byTooltip('Remove filter 1'), findsOneWidget);
      // Typing a frequency commits on Enter.
      final fields = find.descendant(
          of: find.byType(EqParametricTable), matching: find.byType(TextField));
      await tester.enterText(fields.first, '2k');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(s.equalizer.state.parametric.first.hz, 2000);
      await _finish(tester, s);
    });

    testWidgets('it lays out below 1100 px without overflow', (tester) async {
      final s = await pumpEq(tester, const Size(900, 700));
      expect(tester.takeException(), isNull);
      await _finish(tester, s);
    });
  });
}
