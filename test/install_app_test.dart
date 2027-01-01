import 'package:aria/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "Install app" exists in browsers only (docs/WEB_EMBED.md).
void main() {
  const channel = MethodChannel('aria/desktop');
  late List<String> opened;

  setUp(() {
    opened = [];
    SharedPreferences.setMockInitialValues({'welcomed': true, 'whats_new_version': 99});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'openUrl') {
        opened.add((call.arguments as Map)['url'] as String);
      }
      return null;
    });
  });
  tearDown(() {
    Features.debugUse(null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<MusicSession> pump(WidgetTester tester,
      {required bool isWeb,
      required Size size,
      TargetPlatform platform = TargetPlatform.windows}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Features.debugUse(Features.resolve(platform, isWeb: isWeb, preview: false));
    final session = MusicSession(persist: false);
    await tester.pumpWidget(AriaApp(session: session));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    return session;
  }

  Future<void> end(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 13));
  }

  test('only browsers offer it', () {
    for (final platform in TargetPlatform.values) {
      expect(
          Features.resolve(platform, isWeb: true, preview: false)
              .showsInstallApp,
          isTrue);
      expect(Features.resolve(platform, preview: false).showsInstallApp, isFalse,
          reason: '$platform');
    }
  });

  testWidgets('desktop browser: top bar button opens the release page',
      (tester) async {
    await pump(tester, isWeb: true, size: const Size(1280, 800));
    expect(find.byKey(const ValueKey('install-hint')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('install-app')));
    await tester.pump();
    expect(opened, ['https://github.com/WorkWithAfridi/ARIA/releases/latest']);
    await end(tester);
  });

  testWidgets('the button keeps to the right edge as the side panel moves',
      (tester) async {
    await pump(tester, isWeb: true, size: const Size(1440, 900));
    addTearDown(() => desktopController.panelOpen = true);
    final button = find.byKey(const ValueKey('install-app'));
    final bar = find.byType(DesktopTopBar);
    double gap() => tester.getRect(bar).right - tester.getRect(button).right;
    Future<double> settle(bool open) async {
      if (desktopController.panelOpen != open) {
        desktopController.togglePanel(desktopController.panel);
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      return tester.getRect(button).right;
    }

    final closed = await settle(false);
    expect(gap(), lessThanOrEqualTo(24));
    expect(closed, greaterThan(1400));
    final open = await settle(true);
    expect(gap(), lessThanOrEqualTo(24));
    expect(open, lessThan(closed - 200));
    // Closing slides it: on the way it is between the two places.
    desktopController.closePanel();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 125));
    expect(tester.getRect(button).right, greaterThan(open));
    expect(tester.getRect(button).right, lessThan(closed));
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.getRect(button).right, closed);
    await end(tester);
  });

  testWidgets('phone browser: Home row, and dismissing it is remembered',
      (tester) async {
    await pump(tester,
        isWeb: true,
        size: const Size(390, 844),
        platform: TargetPlatform.android);
    final hint = find.byKey(const ValueKey('install-hint'));
    expect(hint, findsOneWidget);
    await tester.tap(find.text('Install'));
    await tester.pump();
    expect(opened, hasLength(1));
    await tester.tap(find.descendant(
        of: hint, matching: find.byTooltip('Dismiss')));
    await tester.pump();
    expect(hint, findsNothing);
    await end(tester);
    await pump(tester,
        isWeb: true,
        size: const Size(390, 844),
        platform: TargetPlatform.android);
    expect(hint, findsNothing);
    await end(tester);
  });

  for (final isWeb in [true, false]) {
    testWidgets('Settings row, web: $isWeb', (tester) async {
      final session =
          await pump(tester, isWeb: isWeb, size: const Size(1280, 1600));
      openSettings(tester.element(find.byType(Shell)), session);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(SettingsPage), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Install app'),
          isWeb ? findsOneWidget : findsNothing);
      expect(find.byKey(const ValueKey('install-app')),
          isWeb ? findsWidgets : findsNothing);
      await end(tester);
    });
  }
}
