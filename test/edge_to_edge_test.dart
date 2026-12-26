import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aria/main.dart';

/// Rows that scroll sideways run edge to edge, with the page gutter as
/// padding inside them (docs/design/DESIGN_SYSTEM.md, D14).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const sizes = {
    'small phone': Size(320, 640),
    'phone': Size(390, 844),
    'foldable': Size(673, 841),
  };
  const tabs = {
    'Home': NavigationViewModel.home,
    'Search': NavigationViewModel.search,
    'Library': NavigationViewModel.library,
  };

  for (final size in sizes.entries) {
    for (final tab in tabs.entries) {
      testWidgets('${tab.key} rows run edge to edge on a ${size.key}',
          (tester) async {
        tester.view.physicalSize = size.value;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final s = MusicSession(persist: false);
        await s.ready;
        s.selectTab(tab.value);
        await tester.pumpWidget(MaterialApp(
            theme: ariaTheme(Brightness.dark), home: Shell(state: s)));
        await tester.pump(const Duration(seconds: 2));

        final width = size.value.width;
        // The page's rows, not the mini player's swipe area.
        final rows = find.descendant(
            of: find.byType(AnimatedTabStack),
            matching: find.byWidgetPredicate((widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.right));
        var checked = 0;
        for (final element in rows.evaluate()) {
          // A text field scrolls its own line; it is not a row.
          if (element.findAncestorWidgetOfExactType<EditableText>() != null) {
            continue;
          }
          final box = element.renderObject! as RenderBox;
          if (!box.hasSize || !box.attached) continue;
          final rect = box.localToGlobal(Offset.zero) & box.size;
          // Off-stage tabs and rows scrolled out of view are not checked.
          if (rect.bottom <= 0 || rect.top >= size.value.height) continue;
          checked++;
          expect(rect.left, closeTo(0, .5),
              reason: 'a sideways row starts at the screen edge');
          expect(rect.right, closeTo(width, .5),
              reason: 'a sideways row ends at the screen edge');
          expect(_rowPadding(tester, element), 16,
              reason: 'the gutter is padding inside the row');
        }
        expect(checked, greaterThan(0),
            reason: '${tab.key} shows at least one sideways row');

        // Ordinary blocks still sit on the gutter.
        for (final title in find.byType(SectionTitle).evaluate().take(4)) {
          final box = title.renderObject! as RenderBox;
          final left = box.localToGlobal(Offset.zero).dx;
          if (left < 0 || left >= width) continue;
          expect(left, closeTo(16, .5), reason: 'section titles on the gutter');
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        s.dispose();
        await tester.pump(const Duration(seconds: 15));
      });
    }
  }

  test('a page gutter is paid once', () {
    expect(guttered([const SizedBox(), const ChipWrap(children: [])]),
        [isA<Gutter>(), isA<ChipWrap>()]);
  });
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
