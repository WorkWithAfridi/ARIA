import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

Widget _shelf() => MaterialApp(
    home: Scaffold(
        body: Center(
            child: SizedBox(
                width: 400,
                height: 100,
                child: ShelfScroller(
                    child: ListView.builder(
                        primary: true,
                        scrollDirection: Axis.horizontal,
                        itemCount: 20,
                        itemBuilder: (_, i) =>
                            SizedBox(width: 120, child: Text('item $i'))))))));

Future<TestGesture> _hover(WidgetTester tester, Offset at) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  addTearDown(mouse.removePointer);
  await mouse.moveTo(at);
  await tester.pump();
  return mouse;
}

void main() {
  tearDown(() {
    Features.debugUse(null);
    InputModality.instance.debugSet(InputKind.touch);
  });

  group('InputModality', () {
    testWidgets('follows the last pointer once attached', (tester) async {
      Features.debugUse(Features.only({Feature.desktopInput}));
      await tester.pumpWidget(const DesktopInputHost(child: SizedBox()));
      expect(InputModality.instance.kind, InputKind.mouse);

      final touch = await tester.createGesture(kind: PointerDeviceKind.touch);
      await touch.down(const Offset(10, 10));
      await touch.up();
      expect(InputModality.instance.kind, InputKind.touch);
      expect(InputModality.pointerFirst, isFalse);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(const Offset(20, 20));
      expect(InputModality.instance.kind, InputKind.mouse);
      expect(InputModality.pointerFirst, isTrue);
      await mouse.removePointer();

      await tester.pumpWidget(const SizedBox());
      expect(InputModality.instance.kind, InputKind.touch);
    });

    test('is touch for everyone without the flag', () {
      Features.debugUse(Features.only({}));
      InputModality.instance.debugSet(InputKind.mouse);
      expect(InputModality.pointerFirst, isFalse);
      expect(touchOrDesktop('Swipe', 'Scroll'), 'Swipe');
    });
  });

  group('ShelfScroller', () {
    testWidgets('shows arrows on hover and pages the shelf', (tester) async {
      Features.debugUse(Features.only({Feature.desktopInput}));
      InputModality.instance.debugSet(InputKind.mouse);
      await tester.pumpWidget(_shelf());
      await tester.pump();
      expect(find.byTooltip('Scroll right'), findsNothing);

      await _hover(tester, tester.getCenter(find.byType(ShelfScroller)));
      await tester.pump();
      expect(find.byTooltip('Scroll left'), findsNothing,
          reason: 'already at the start');
      expect(find.byTooltip('Scroll right'), findsOneWidget);

      await tester.tap(find.byTooltip('Scroll right'));
      await tester.pumpAndSettle();
      expect(find.text('item 0'), findsNothing);
      expect(find.byTooltip('Scroll left'), findsOneWidget);
    });

    testWidgets('lets a mouse drag the shelf', (tester) async {
      Features.debugUse(Features.only({Feature.desktopInput}));
      InputModality.instance.debugSet(InputKind.mouse);
      await tester.pumpWidget(_shelf());
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.down(tester.getCenter(find.text('item 1')));
      await mouse.moveBy(const Offset(-300, 0));
      await mouse.up();
      await tester.pumpAndSettle();
      expect(find.text('item 0'), findsNothing);
    });

    testWidgets('adds nothing on touch or without the flag', (tester) async {
      Features.debugUse(Features.only({Feature.desktopInput}));
      InputModality.instance.debugSet(InputKind.touch);
      await tester.pumpWidget(_shelf());
      await _hover(tester, tester.getCenter(find.byType(ShelfScroller)));
      expect(find.byTooltip('Scroll right'), findsNothing);

      Features.debugUse(Features.only({}));
      InputModality.instance.debugSet(InputKind.mouse);
      await tester.pumpWidget(_shelf());
      await tester.pump();
      expect(find.byTooltip('Scroll right'), findsNothing);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.down(tester.getCenter(find.text('item 1')));
      await mouse.moveBy(const Offset(-300, 0));
      await mouse.up();
      await tester.pumpAndSettle();
      expect(find.text('item 0'), findsOneWidget,
          reason: 'mouse dragging stays off without the flag');
    });
  });

  group('HoverReveal', () {
    Widget host() => MaterialApp(
        home: Scaffold(
            body: Center(
                child: HoverReveal(
                    reveal: const Text('actions'),
                    child: const SizedBox(width: 200, height: 60)))));

    testWidgets('reveals on hover, not on touch', (tester) async {
      Features.debugUse(Features.only({Feature.desktopInput}));
      InputModality.instance.debugSet(InputKind.mouse);
      await tester.pumpWidget(host());
      expect(find.text('actions'), findsNothing);
      await _hover(tester, tester.getCenter(find.byType(HoverReveal)));
      expect(find.text('actions'), findsOneWidget);

      InputModality.instance.debugSet(InputKind.touch);
      await tester.pump();
      expect(find.text('actions'), findsNothing);
    });

    testWidgets('does nothing without the flag', (tester) async {
      Features.debugUse(Features.only({}));
      await tester.pumpWidget(host());
      await _hover(tester, tester.getCenter(find.byType(HoverReveal)));
      expect(find.text('actions'), findsNothing);
    });
  });

  group('theme', () {
    Color? overlay(ThemeData theme, Set<WidgetState> states) =>
        theme.iconButtonTheme.style!.overlayColor!.resolve(states);

    test('buttons show hover and focus only where a pointer is in use', () {
      final phone = stillwaveTheme(Brightness.dark);
      expect(overlay(phone, {WidgetState.hovered}), Colors.transparent);
      expect(overlay(phone, {WidgetState.focused}), Colors.transparent);

      final desktop = stillwaveTheme(Brightness.dark, pointer: true);
      expect(overlay(desktop, {WidgetState.hovered})!.a, greaterThan(0));
      expect(overlay(desktop, {WidgetState.focused})!.a,
          greaterThan(overlay(desktop, {WidgetState.hovered})!.a));
      expect(overlay(desktop, {WidgetState.pressed}), Colors.transparent);
    });
  });
}
