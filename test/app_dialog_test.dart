import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aria/main.dart';

Future<BuildContext> _host(WidgetTester tester,
    {Size size = const Size(390, 844), double textScale = 1}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late BuildContext context;
  await tester.pumpWidget(MaterialApp(
      theme: ariaTheme(Brightness.dark),
      builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!),
      home: Builder(builder: (c) {
        context = c;
        return const Scaffold();
      })));
  return context;
}

void main() {
  testWidgets('confirm returns true only for the named action', (tester) async {
    final context = await _host(tester);
    var result = showConfirmDialog(context,
        title: 'Delete "Mix"?',
        message: 'This removes the playlist.',
        icon: 'trash',
        destructive: true,
        confirmLabel: 'Delete playlist');
    await tester.pumpAndSettle();
    expect(find.text('Delete "Mix"?'), findsOneWidget);
    expect(find.text('This removes the playlist.'), findsOneWidget);
    await tester.tap(find.text('Delete playlist'));
    await tester.pumpAndSettle();
    expect(await result, isTrue);

    result =
        showConfirmDialog(context, title: 'Restore?', confirmLabel: 'Restore');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await result, isFalse);

    result =
        showConfirmDialog(context, title: 'Restore?', confirmLabel: 'Restore');
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10)); // the scrim
    await tester.pumpAndSettle();
    expect(await result, isFalse);
  });

  testWidgets('studio frame: elevated surface, border, sheet radius',
      (tester) async {
    final context = await _host(tester);
    unawaited(showConfirmDialog(context,
        title: 'Remove?',
        confirmLabel: 'Remove',
        icon: 'trash',
        destructive: true));
    await tester.pumpAndSettle();
    final dialog = tester.widget<Dialog>(find.byType(Dialog));
    final studio = context.studio;
    expect(dialog.backgroundColor, studio.surfaceElevated);
    final shape = dialog.shape! as RoundedRectangleBorder;
    expect(shape.side.color, studio.border);
    expect(shape.borderRadius, BorderRadius.circular(Radii.sheet));
    final badge = tester.widget<PhosphorAssetIcon>(find
        .byWidgetPredicate((w) => w is PhosphorAssetIcon && w.name == 'trash'));
    expect(badge.color, studio.negative,
        reason: 'a destructive action marks its badge');
    // The dialog names and scopes its route for screen readers.
    expect(
        find.byWidgetPredicate((w) =>
            w is Semantics &&
            w.properties.scopesRoute == true &&
            w.properties.namesRoute == true &&
            w.properties.label == 'Remove?'),
        findsOneWidget);
  });

  testWidgets('phone actions share the width, ink on the right',
      (tester) async {
    final context = await _host(tester);
    unawaited(showConfirmDialog(context, title: 'Go?', confirmLabel: 'Go'));
    await tester.pumpAndSettle();
    final cancel = tester.getRect(find.widgetWithText(FilledButton, 'Cancel'));
    final go = tester.getRect(find.widgetWithText(FilledButton, 'Go'));
    expect(cancel.top, go.top);
    expect(cancel.width, closeTo(go.width, .5));
    expect(cancel.left, lessThan(go.left));
    expect(go.height, greaterThanOrEqualTo(48));
  });

  testWidgets('long labels and large text stack, primary first',
      (tester) async {
    final context = await _host(tester, textScale: 1.6);
    unawaited(showConfirmDialog(context,
        title: 'Remove all downloads?',
        message: 'This deletes 12 files from this device.',
        confirmLabel: 'Remove all downloads'));
    await tester.pumpAndSettle();
    final cancel = tester.getRect(find.widgetWithText(FilledButton, 'Cancel'));
    final go = tester
        .getRect(find.widgetWithText(FilledButton, 'Remove all downloads'));
    expect(go.bottom, lessThanOrEqualTo(cancel.top));
    expect(go.width, closeTo(cancel.width, .5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a long list scrolls inside the dialog without overflow',
      (tester) async {
    final context = await _host(tester, size: const Size(320, 568));
    unawaited(showAppDialog<void>(
        context: context,
        builder: (c) => AppDialog(
            title: 'Pick one',
            scrollable: false,
            bleed: true,
            content: ListView(shrinkWrap: true, children: [
              for (var i = 0; i < 40; i++) ListTile(title: Text('Row $i')),
            ]),
            secondary: DialogAction.close(c))));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final dialog = tester.getRect(find
        .descendant(of: find.byType(Dialog), matching: find.byType(Material))
        .first);
    expect(dialog.height, lessThanOrEqualTo(568 * .85 + .5));
    expect(find.text('Cancel'), findsOneWidget);
  });
}
