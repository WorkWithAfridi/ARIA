import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

Widget _host(void Function(BuildContext) open) => MaterialApp(
    home: Builder(
        builder: (context) => Scaffold(
            body: Center(
                child: TextButton(
                    onPressed: () => open(context),
                    child: const Text('open'))))));

Future<void> _open(WidgetTester tester) async {
  await tester.pumpWidget(_host((context) => showAdaptiveSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => const ListTile(title: Text('Sheet body')))));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() {
    Features.debugUse(null);
    InputModality.instance.debugSet(InputKind.touch);
  });

  void size(WidgetTester tester, Size value) {
    tester.view.physicalSize = value;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('a mouse on a wide window gets a dialog that Esc closes',
      (tester) async {
    size(tester, const Size(1200, 800));
    Features.debugUse(
        Features.only({Feature.desktopInput, Feature.desktopMenus}));
    InputModality.instance.debugSet(InputKind.mouse);
    await _open(tester);
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Sheet body'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('touch, narrow windows and phones keep the bottom sheet',
      (tester) async {
    size(tester, const Size(1200, 800));
    Features.debugUse(
        Features.only({Feature.desktopInput, Feature.desktopMenus}));
    InputModality.instance.debugSet(InputKind.touch);
    await _open(tester);
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    InputModality.instance.debugSet(InputKind.mouse);
    size(tester, const Size(500, 800));
    await _open(tester);
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    size(tester, const Size(1200, 800));
    Features.debugUse(Features.only({}));
    await _open(tester);
    expect(find.byType(BottomSheet), findsOneWidget);
  });
}
