import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aria/main.dart';

/// The T0 focus spike (docs/TV.md §7): lazy shelves driven by remote keys.
/// Edge cards must be reachable, up/down keep the column, re-entering a
/// shelf restores its last card, select activates on release and a long
/// select opens actions instead.
void main() {
  const shelves = 3, cards = 40;

  late List<String> selected, menus;

  Future<void> pumpHome(WidgetTester tester) async {
    selected = [];
    menus = [];
    // A 1080p TV at xhdpi: the 960 × 540 dp canvas.
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
        theme: ariaTheme(Brightness.dark),
        builder: (context, child) => TvKeyMap(
            child: FocusTraversalGroup(
                policy: TvTraversalPolicy(), child: child!)),
        home: Scaffold(
            body: ListView(children: [
          for (var row = 0; row < shelves; row++)
            TvShelf(
                debugLabel: 'shelf$row',
                itemCount: cards,
                itemBuilder: (context, index, node) => TvFocusable(
                    focusNode: node,
                    autofocus: row == 0 && index == 0,
                    scale: TvTokens.cardFocusScale,
                    onSelect: () => selected.add('r${row}c$index'),
                    onMenu: () => menus.add('r${row}c$index'),
                    child: SizedBox.square(
                        dimension: TvTokens.card,
                        child: Center(child: Text('r${row}c$index'))))),
        ]))));
    await tester.pumpAndSettle();
  }

  String focused() =>
      FocusManager.instance.primaryFocus?.debugLabel ?? '<none>';

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key,
      [int times = 1]) async {
    for (var i = 0; i < times; i++) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }
  }

  testWidgets('starts on the first card', (tester) async {
    await pumpHome(tester);
    expect(focused(), 'shelf0#0');
  });

  testWidgets('right reaches the last, unbuilt card of a lazy shelf',
      (tester) async {
    await pumpHome(tester);
    await press(tester, LogicalKeyboardKey.arrowRight, cards - 1);
    expect(focused(), 'shelf0#${cards - 1}');
    // And back to the start.
    await press(tester, LogicalKeyboardKey.arrowLeft, cards - 1);
    expect(focused(), 'shelf0#0');
  });

  testWidgets('down keeps the column, up restores the remembered card',
      (tester) async {
    await pumpHome(tester);
    await press(tester, LogicalKeyboardKey.arrowRight, 5);
    expect(focused(), 'shelf0#5');
    final column = FocusManager.instance.primaryFocus!.rect.center.dx;

    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), startsWith('shelf1#'));
    final below = FocusManager.instance.primaryFocus!.rect.center.dx;
    expect((below - column).abs(),
        lessThanOrEqualTo((TvTokens.card + TvTokens.cardGap) / 2 + 1),
        reason: 'the card below is in the same column on screen');

    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(focused(), 'shelf0#5', reason: 'the shelf remembers its card');
  });

  testWidgets('every shelf is reachable and the edges hold', (tester) async {
    await pumpHome(tester);
    await press(tester, LogicalKeyboardKey.arrowDown, shelves - 1);
    expect(focused(), startsWith('shelf${shelves - 1}#'));
    // Nothing below the last shelf: focus stays put.
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), startsWith('shelf${shelves - 1}#'));
    await press(tester, LogicalKeyboardKey.arrowUp, shelves - 1);
    expect(focused(), 'shelf0#0');
    // Nothing left of the first card on this screen.
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(focused(), 'shelf0#0');
  });

  testWidgets('select activates on release; a long select opens actions',
      (tester) async {
    await pumpHome(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(selected, isEmpty, reason: 'nothing happens until release');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(selected, ['r0c0']);
    expect(menus, isEmpty);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pump(TvTokens.longSelect + const Duration(milliseconds: 50));
    expect(menus, ['r0c0']);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(selected, ['r0c0'], reason: 'a long select does not also play');
  });

  testWidgets('Menu and gamepad Y open actions; Enter and A activate',
      (tester) async {
    await pumpHome(tester);
    await press(tester, LogicalKeyboardKey.contextMenu);
    await press(tester, LogicalKeyboardKey.gameButtonY);
    expect(menus, ['r0c0', 'r0c0']);
    await press(tester, LogicalKeyboardKey.enter);
    await press(tester, LogicalKeyboardKey.gameButtonA);
    expect(selected, ['r0c0', 'r0c0']);
  });

  testWidgets('the focused card is scaled and outlined', (tester) async {
    await pumpHome(tester);
    final scales = tester
        .widgetList<AnimatedScale>(find.byType(AnimatedScale))
        .map((s) => s.scale)
        .toList();
    expect(scales.where((s) => s == TvTokens.cardFocusScale), hasLength(1));
  });

  testWidgets('a wide element enters the shelf below at its first card',
      (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
        theme: ariaTheme(Brightness.dark),
        builder: (context, child) => TvKeyMap(
            child: FocusTraversalGroup(
                policy: TvTraversalPolicy(), child: child!)),
        home: Scaffold(
            body: Column(children: [
          // A search field spans the screen above the results.
          TvRegion(
              debugLabel: 'field',
              child: TvFocusable(
                  focusNode: FocusNode(debugLabel: 'field'),
                  autofocus: true,
                  onSelect: () {},
                  child: const SizedBox(height: 48, width: double.infinity))),
          TvShelf(
              debugLabel: 'results',
              itemCount: cards,
              itemBuilder: (context, index, node) => TvFocusable(
                  focusNode: node,
                  onSelect: () {},
                  child: const SizedBox.square(dimension: TvTokens.card))),
        ]))));
    await tester.pumpAndSettle();
    expect(focused(), 'field');
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), 'results#0',
        reason: 'not the card under the centre of the field');
  });
}
