import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aria/main.dart';

/// Rows that scroll sideways run edge to edge, with the page gutter as
/// padding inside them (docs/design/DESIGN_SYSTEM.md, D14), on every
/// platform's layout.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => Features.debugUse(null));

  const phones = {
    'small phone': Size(320, 640),
    'phone': Size(390, 844),
    'foldable': Size(673, 841),
  };
  const desktops = {
    'window': Size(1440, 900),
    'small window': Size(1000, 700),
  };
  final layouts = <(TargetPlatform, String, Size)>[
    for (final platform in [TargetPlatform.android, TargetPlatform.iOS])
      for (final size in phones.entries) (platform, size.key, size.value),
    for (final platform in [TargetPlatform.windows, TargetPlatform.macOS])
      for (final size in desktops.entries) (platform, size.key, size.value),
  ];
  const tabs = {
    'Home': NavigationViewModel.home,
    'Search': NavigationViewModel.search,
    'Library': NavigationViewModel.library,
  };

  for (final (platform, sizeName, size) in layouts) {
    for (final tab in tabs.entries) {
      testWidgets(
          '${tab.key} rows run edge to edge on ${platform.name}, $sizeName',
          (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final features = Features.resolve(platform, preview: false);
        Features.debugUse(features);
        final desktop = features.has(Feature.desktopShell);
        if (desktop) DesktopController.instance.closePanel();
        final s = MusicSession(persist: false);
        await s.ready;
        s.selectTab(tab.value);
        await tester.pumpWidget(SessionScope(
            session: s,
            child: MaterialApp(
                theme: ariaTheme(Brightness.dark,
                    pointer: desktop,
                    compact: features.has(Feature.desktopCompact)),
                home: desktop
                    ? DesktopInputHost(child: Shell(state: s))
                    : Shell(state: s))));
        await tester.pump(const Duration(seconds: 2));

        // The frame's content area and gutter, for the page on screen.
        final frame = find.byType(FrameGutter);
        expect(frame, findsOneWidget, reason: 'the page is edge to edge');
        final gutter = tester.widget<FrameGutter>(frame).gutter;
        final area = _rect(frame.evaluate().single);

        // The page's rows: not the search field's own line, not the mini
        // player's swipe area.
        final rows = find.descendant(
            of: frame,
            matching: find.byWidgetPredicate((widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.right));
        var checked = 0;
        for (final element in rows.evaluate()) {
          if (element.findAncestorWidgetOfExactType<EditableText>() != null) {
            continue;
          }
          final rect = _rect(element);
          if (rect.bottom <= area.top || rect.top >= area.bottom) continue;
          checked++;
          expect(rect.left, closeTo(area.left, .5),
              reason: 'a sideways row starts at the content edge');
          expect(rect.right, closeTo(area.right, .5),
              reason: 'a sideways row ends at the content edge');
          expect(_rowPadding(tester, element), gutter,
              reason: 'the gutter is padding inside the row');
        }
        if (!desktop || tab.value == NavigationViewModel.home) {
          expect(checked, greaterThan(0),
              reason: '${tab.key} shows at least one sideways row');
        }

        // Ordinary blocks still sit on the gutter.
        for (final title in find
            .descendant(of: frame, matching: find.byType(SectionTitle))
            .evaluate()
            .take(4)) {
          final left = _rect(title).left;
          if (left < area.left || left >= area.right) continue;
          expect(left, closeTo(area.left + gutter, .5),
              reason: 'section titles on the gutter');
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        s.dispose();
        await tester.pump(const Duration(seconds: 15));
      });
    }
  }

  testWidgets('the Equalizer chip rows run edge to edge on a phone',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Features.debugUse(Features.resolve(TargetPlatform.android, preview: false));
    final s = MusicSession(persist: false);
    await tester.pumpWidget(MaterialApp(
        theme: ariaTheme(Brightness.dark), home: EqualizerPage(s: s)));
    await tester.pump(const Duration(seconds: 1));
    final rows = find.byWidgetPredicate((widget) =>
        widget is Scrollable && widget.axisDirection == AxisDirection.right);
    expect(rows, findsWidgets);
    for (final element in rows.evaluate()) {
      final rect = _rect(element);
      expect(rect.left, closeTo(0, .5));
      expect(rect.right, closeTo(390, .5));
      expect(_rowPadding(tester, element), 16);
    }
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
    await tester.pump(const Duration(seconds: 15));
  });

  test('a page gutter is paid once', () {
    expect(guttered([const SizedBox(), const ChipWrap(children: [])]),
        [isA<Gutter>(), isA<ChipWrap>()]);
  });
}

Rect _rect(Element element) {
  final box = element.renderObject! as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// The left padding of the scroll view that owns [row].
double? _rowPadding(WidgetTester tester, Element row) {
  final owner = find
      .ancestor(
          of: find.byWidget(row.widget),
          matching: find.byWidgetPredicate(
              (w) => w is BoxScrollView || w is SingleChildScrollView))
      .first;
  final widget = tester.widget(owner);
  final padding = widget is BoxScrollView
      ? widget.padding
      : (widget as SingleChildScrollView).padding;
  return (padding as EdgeInsets?)?.left;
}
