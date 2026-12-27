import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aria/main.dart';
import 'package:aria/data/datasources/phone_relay.dart';

/// The TV shell driven by remote keys at 960 × 540 (docs/TV.md §8): the
/// shell choice, initial focus, the rail, D6's Back chain, collection pages,
/// the player, the actions panel and reachability.
void main() {
  late MusicSession s;
  late List<MethodCall> system;

  setUp(() {
    Features.debugUse(Features.only(
        const {Feature.tvInterface, Feature.tvInput},
        formFactor: FormFactor.tv));
    SharedPreferences.setMockInitialValues({
      'intro_version': IntroViewModel.version,
      'whats_new_version': IntroViewModel.whatsNewVersion,
    });
  });
  tearDown(() => Features.debugUse(null));

  Future<void> pumpTv(WidgetTester tester, {bool settle = true}) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    system = [];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      system.add(call);
      return null;
    });
    s = MusicSession(persist: false);
    await tester.runAsync(() => s.ready);
    await tester.pumpWidget(AriaApp(session: s));
    // The intro check reads preferences outside the fake clock.
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump(const Duration(seconds: 1));
    }
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      s.dispose();
      // Let debounced saves and playback timers run out.
      await tester.pump(const Duration(minutes: 1));
    });
  }

  FocusNode? focus() => FocusManager.instance.primaryFocus;

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key,
      [int times = 1]) async {
    for (var i = 0; i < times; i++) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }
  }

  bool focusedInside(Finder finder) {
    final context = focus()?.context;
    if (context == null) return false;
    final element = finder.evaluate().single;
    var found = false;
    context.visitAncestorElements((ancestor) {
      if (ancestor == element) found = true;
      return !found;
    });
    return found || context == element;
  }

  testWidgets('a TV shows the TV shell and focuses the content',
      (tester) async {
    await pumpTv(tester);
    expect(find.byType(TvShell), findsOneWidget);
    expect(find.byType(AppNavigation), findsNothing);
    expect(focus()?.context, isNotNull);
    expect(focusedInside(find.byType(TvHomePage)), isTrue);
  });

  testWidgets('the phone shell stays on a handset', (tester) async {
    Features.debugUse(Features.only(const {Feature.tvInterface}));
    await pumpTv(tester);
    expect(find.byType(TvShell), findsNothing);
    expect(find.byType(AppNavigation), findsOneWidget);
  });

  testWidgets('down reaches a shelf card and select plays it', (tester) async {
    await pumpTv(tester);
    expect(s.playing, isFalse);
    // Hero, chips, then the first shelf.
    for (var i = 0; i < 4 && focus()?.debugLabel?.contains('#') != true; i++) {
      await press(tester, LogicalKeyboardKey.arrowDown);
    }
    expect(focus()?.debugLabel, contains('#0'));
    await press(tester, LogicalKeyboardKey.arrowRight, 2);
    expect(focus()?.debugLabel, endsWith('#2'));
    await press(tester, LogicalKeyboardKey.select);
    expect(s.hasCurrent, isTrue);
    expect(s.queue, isNotEmpty);
  });

  testWidgets('left at the content edge opens the rail; select switches',
      (tester) async {
    await pumpTv(tester);
    await press(tester, LogicalKeyboardKey.arrowLeft, 3);
    expect(focus()?.debugLabel, startsWith('rail-'));
    // The rail grows to show labels while focused.
    expect(find.text('Library'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.arrowUp, 5);
    expect(focus()?.debugLabel, 'rail-Search');
    await press(tester, LogicalKeyboardKey.select);
    expect(s.tab, NavigationViewModel.search);
    expect(find.byType(TvSearchPage), findsOneWidget);
    // Focus moved into the page.
    expect(focusedInside(find.byType(TvSearchPage)), isTrue);
  });

  testWidgets('Back walks content, rail, Home, then exits (D6)',
      (tester) async {
    await pumpTv(tester);
    s.selectTab(NavigationViewModel.library);
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedInside(find.byType(TvShell)), isTrue);
    await press(tester, LogicalKeyboardKey.escape);
    expect(focus()?.debugLabel, 'rail-Library');
    await press(tester, LogicalKeyboardKey.escape);
    expect(s.tab, NavigationViewModel.home);
    expect(focus()?.debugLabel, 'rail-Home');
    expect(system.where((c) => c.method == 'SystemNavigator.pop'), isEmpty);
    await press(tester, LogicalKeyboardKey.escape);
    expect(
        system.where((c) => c.method == 'SystemNavigator.pop'), hasLength(1));
  });

  testWidgets('Back returns a scrolled shelf to its first card first',
      (tester) async {
    await pumpTv(tester);
    for (var i = 0; i < 4 && focus()?.debugLabel?.contains('#') != true; i++) {
      await press(tester, LogicalKeyboardKey.arrowDown);
    }
    final shelf = focus()!.debugLabel!.split('#').first;
    await press(tester, LogicalKeyboardKey.arrowRight, 3);
    await press(tester, LogicalKeyboardKey.escape);
    expect(focus()?.debugLabel, '$shelf#0');
  });

  testWidgets('View all opens the TV collection page; Back returns',
      (tester) async {
    await pumpTv(tester);
    final viewAll = find.text('View all').first;
    await tester.ensureVisible(viewAll);
    await tester.pumpAndSettle();
    final card = tester.widget<TvCard>(
        find.ancestor(of: viewAll, matching: find.byType(TvCard)));
    card.focusNode!.requestFocus();
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.select);
    expect(find.byType(CollectionPage), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-collection-play')), findsOneWidget);
    expect(focusedInside(find.byType(CollectionPage)), isTrue);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.byType(CollectionPage), findsNothing);
    // Focus is back on the card that opened it.
    expect(focus(), card.focusNode);
  });

  testWidgets('Menu opens the actions panel; Back closes it', (tester) async {
    await pumpTv(tester);
    for (var i = 0; i < 4 && focus()?.debugLabel?.contains('#') != true; i++) {
      await press(tester, LogicalKeyboardKey.arrowDown);
    }
    final opener = focus();
    await press(tester, LogicalKeyboardKey.contextMenu);
    expect(find.byType(TvActionList), findsOneWidget);
    expect(find.text('Play next'), findsOneWidget);
    expect(focusedInside(find.byType(TvActionList)), isTrue);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.byType(TvActionList), findsNothing);
    expect(focus(), opener);
  });

  testWidgets('the player opens on play; rewind and the scrubber seek',
      (tester) async {
    await pumpTv(tester);
    s.playCollection(s.homeFeed.quickPickPlaylist);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.info);
    await tester.pumpAndSettle();
    expect(find.byType(NowPlaying), findsOneWidget);
    expect(focus()?.debugLabel, 'tv-play');
    // No live blur on TV GPUs (docs/TV.md T5).
    expect(find.byType(ImageFiltered), findsNothing);
    s.seek(60);
    await press(tester, LogicalKeyboardKey.mediaRewind);
    expect(s.position, 50);
    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(focus()?.context?.widget.key, isNull);
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(s.position, 60);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.byType(NowPlaying), findsNothing);
  });

  /// Breadth-first over the focus graph from the current focus: every key
  /// lands somewhere, and every focusable element on screen at the start is
  /// reached (docs/TV.md §8 reachability).
  Future<void> expectReachable(WidgetTester tester,
      {Set<String> allowMissing = const {}}) async {
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final bounds = Offset.zero & screen;
    final onScreen = <FocusNode, String>{};
    for (final element in find.byType(TvFocusable).evaluate()) {
      final state = element as StatefulElement;
      final widget = state.widget as TvFocusable;
      final box = state.renderObject as RenderBox?;
      if (box == null || !box.attached) continue;
      final rect = box.localToGlobal(Offset.zero) & box.size;
      if (!bounds.overlaps(rect)) continue;
      final focusState = tester.state(find
          .descendant(of: find.byWidget(widget), matching: find.byType(Focus))
          .first);
      final node =
          widget.focusNode ?? (focusState as dynamic).focusNode as FocusNode;
      onScreen[node] = widget.label ?? node.debugLabel ?? '?';
    }
    expect(focus()?.context, isNotNull, reason: 'nothing focused at the start');
    final seen = <FocusNode>{};
    final queue = <FocusNode>[focus()!];
    const keys = [
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowRight,
    ];
    while (queue.isNotEmpty && seen.length < 160) {
      final node = queue.removeAt(0);
      if (!seen.add(node) || node.context == null) continue;
      for (final key in keys) {
        node.requestFocus();
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
        final next = focus();
        if (const bool.fromEnvironment('TV_TRACE')) {
          debugPrint(
              'TRACE ${node.debugLabel ?? node.context?.widget} ${key.keyLabel} -> ${next?.debugLabel ?? next?.context?.widget} ${next?.rect}');
        }
        expect(next?.context, isNotNull,
            reason: 'focus landed on nothing from ${node.debugLabel}');
        if (next != null && !seen.contains(next)) queue.add(next);
      }
    }
    // Tabs that show their page on focus rebuild the content beside them;
    // elements that were replaced meanwhile are checked by their own tests.
    final missing = [
      for (final entry in onScreen.entries)
        if (entry.key.context?.mounted == true &&
            !seen.contains(entry.key) &&
            !allowMissing.contains(entry.value))
          entry.value,
    ];
    expect(missing, isEmpty);
  }

  for (final (tab, name) in [
    (NavigationViewModel.home, 'Home'),
    (NavigationViewModel.search, 'Search'),
    (NavigationViewModel.library, 'Library'),
    (TvShell.settings, 'Settings'),
  ]) {
    testWidgets('every element on $name is reachable with the arrows',
        (tester) async {
      await pumpTv(tester);
      if (tab != NavigationViewModel.home) {
        await press(tester, LogicalKeyboardKey.escape);
        final rail = find.byKey(ValueKey('tv-rail-$name'));
        tester.widget<TvFocusable>(rail).focusNode!.requestFocus();
        await tester.pumpAndSettle();
        await press(tester, LogicalKeyboardKey.select);
      }
      expect(tester.takeException(), isNull);
      await expectReachable(tester);
    });
  }

  testWidgets('the collection page and the player are reachable',
      (tester) async {
    await pumpTv(tester);
    final context = tester.element(find.byType(TvShell));
    final tracks = s.homeFeed.quickPickPlaylist;
    unawaited(openScreen(context,
        CollectionPage(s: s, title: 'Mix', items: tracks, kind: 'Mix')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectReachable(tester);
    await press(tester, LogicalKeyboardKey.escape);
    s.playCollection(tracks);
    unawaited(openPlayer(context, s));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectReachable(tester);
  });

  testWidgets('right from a Library tab or a Settings group enters it',
      (tester) async {
    await pumpTv(tester);
    for (final (name, first) in [
      ('Library', 'library-playlists#0'),
      ('Settings', 'settings-appearance#0'),
    ]) {
      await press(tester, LogicalKeyboardKey.escape);
      tester
          .widget<TvFocusable>(find.byKey(ValueKey('tv-rail-$name')))
          .focusNode!
          .requestFocus();
      await tester.pumpAndSettle();
      await press(tester, LogicalKeyboardKey.select);
      await press(tester, LogicalKeyboardKey.arrowRight);
      expect(focus()?.debugLabel, first);
      await press(tester, LogicalKeyboardKey.escape);
    }
  });

  testWidgets('Explore: up and down change cards, right likes', (tester) async {
    await pumpTv(tester);
    s.selectTab(NavigationViewModel.explore);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final card = s.explore.state.current;
    if (card == null) return; // No preview source in this test session.
    expect(focus()?.debugLabel, 'explore-card');
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(s.likes, contains(card.song.id));
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(s.explore.state.index, 1);
  });

  testWidgets('the TV equalizer steps a band by 0.5 dB', (tester) async {
    await pumpTv(tester);
    final context = tester.element(find.byType(TvShell));
    unawaited(openScreen(context, EqualizerPage(s: s)));
    await tester.pumpAndSettle();
    expect(find.byType(TvEqualizer), findsOneWidget);
    // Initial focus is the first row; down lands on the band below it, and
    // left walks to the first band (the row's edge holds).
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.arrowLeft, 10);
    expect(focusedInside(find.byKey(const ValueKey('tv-eq-band-0'))), isTrue);
    final before = s.bands[0];
    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(s.bands[0], before + TvEqualizer.step);
    await press(tester, LogicalKeyboardKey.arrowDown, 2);
    expect(s.bands[0], before - TvEqualizer.step);
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedInside(find.byKey(const ValueKey('tv-eq-band-1'))), isTrue);
  });

  testWidgets('a settings switch toggles on select', (tester) async {
    await pumpTv(tester);
    await press(tester, LogicalKeyboardKey.escape);
    tester
        .widget<TvFocusable>(find.byKey(const ValueKey('tv-rail-Settings')))
        .focusNode!
        .requestFocus();
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.select);
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focus()?.debugLabel, 'settings-appearance#0');
    final before = s.dynamicTheme;
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    expect(s.dynamicTheme, !before);
    // Interface opens a choice panel; Phone switches shells.
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    expect(find.byType(TvActionList), findsOneWidget);
    await tester.tap(find.text('Phone'));
    await tester.pumpAndSettle();
    expect(s.interfaceMode, InterfaceMode.phone);
    expect(find.byType(TvShell), findsNothing);
    expect(find.byType(AppNavigation), findsOneWidget);
  });

  testWidgets('onboarding on TV starts on Get started', (tester) async {
    SharedPreferences.setMockInitialValues({});
    // The welcome's wall moves for ever: step the clock instead of settling.
    await pumpTv(tester, settle: false);
    Future<void> key(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump(const Duration(seconds: 1));
    }

    expect(find.byType(IntroFlow), findsOneWidget);
    expect(focusedInside(find.byKey(const ValueKey('tv-intro-start'))), isTrue);
    await key(LogicalKeyboardKey.select);
    expect(find.byKey(const ValueKey('tv-intro-continue')), findsOneWidget);
    expect(tester.takeException(), isNull);
    // Back returns to the welcome.
    await key(LogicalKeyboardKey.escape);
    expect(find.byKey(const ValueKey('tv-intro-start')), findsOneWidget);
  });

  testWidgets('the TV keyboard stays open until it closes (flutter#147772)',
      (tester) async {
    await pumpTv(tester);
    await press(tester, LogicalKeyboardKey.escape);
    final rail = find.byKey(const ValueKey('tv-rail-Search'));
    tester.widget<TvFocusable>(rail).focusNode!.requestFocus();
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.select);
    final field = find.byKey(const ValueKey('tv-search-field'));
    expect(focusedInside(field), isTrue);

    await press(tester, LogicalKeyboardKey.select);
    expect(focus()?.debugLabel, 'tv-search-input');
    // The first metrics after asking come before the keyboard animates in;
    // they must not close it.
    tester.binding.handleMetricsChanged();
    await tester.pumpAndSettle();
    expect(focus()?.debugLabel, 'tv-search-input');

    tester.view.viewInsets = const FakeViewPadding(bottom: 40);
    await tester.pumpAndSettle();
    expect(focus()?.debugLabel, 'tv-search-input');
    await tester.enterText(find.byKey(const ValueKey('tv-search-input')), 'ni');
    await tester.pumpAndSettle();
    expect(s.search.state.query, 'ni');

    // Back on the remote hid it: focus returns to the field's tile.
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(focus()?.debugLabel, isNot('tv-search-input'));
    expect(focusedInside(field), isTrue);
  });

  testWidgets('the TV intro searches artists and songs to pick',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await pumpTv(tester, settle: false);
    Future<void> step() => tester.pump(const Duration(seconds: 1));
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await step();
    final search = find.byKey(const ValueKey('tv-intro-search'));
    expect(search, findsOneWidget);

    final song = const MockMusicRepository().tracks.first;
    await tester.enterText(
        find.descendant(
            of: search,
            matching: find.byKey(const ValueKey('tv-search-input'))),
        song.artist);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)));
    await step();
    expect(s.intro.state.query, song.artist);
    final row = find.byKey(ValueKey('tv-intro-song-${song.id}'));
    expect(row, findsOneWidget);
    expect(find.text('Artists'), findsOneWidget);
    final artist = s.intro.state.artistResults.first;
    expect(
        find.byKey(ValueKey('tv-intro-artist-${artist.id}')), findsOneWidget);

    await tester.tap(row);
    await step();
    expect(s.intro.state.pickedSongs.map((p) => p.id), contains(song.id));
    expect(tester.takeException(), isNull);
  });

  testWidgets('send from phone: a backup restores, text searches',
      (tester) async {
    await pumpTv(tester);
    final relay =
        (await tester.runAsync(() => PhoneRelay.start(host: '127.0.0.1')))!;
    final context = tester.element(find.byType(TvShell));
    unawaited(showTvSendFromPhone(context, s, start: () async => relay));
    await tester.pumpAndSettle();
    expect(find.byType(TvQrCode), findsOneWidget);
    expect(find.text(relay.url), findsOneWidget);

    Future<void> send(String text, {bool file = false}) async {
      await tester.runAsync(() async {
        // The test binding fakes HttpClient; the relay is a real server.
        final client =
            HttpOverrides.runWithHttpOverrides(HttpClient.new, _RealHttp());
        final request = await client.postUrl(Uri.parse('${relay.url}/send'));
        request.write(jsonEncode({'text': text, 'file': file}));
        await (await request.close()).drain<void>();
        client.close();
      });
      await tester.pumpAndSettle();
    }

    await send('not a backup', file: true);
    expect(find.text('That file is not a ARIA backup.'), findsOneWidget);

    await send(s.exportLibrary());
    expect(find.byKey(const ValueKey('tv-send-result')), findsOneWidget);
    expect(find.text('That file is not a ARIA backup.'), findsNothing);

    await send('nightcall');
    expect(find.byType(TvSendFromPhone), findsNothing);
    expect(s.tab, NavigationViewModel.search);
    expect(s.search.state.query, 'nightcall');
  });
}

class _RealHttp extends HttpOverrides {}
