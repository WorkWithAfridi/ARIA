import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aria/main.dart';

double _opacity(WidgetTester tester, String text) => tester
    .widget<Opacity>(find
        .ancestor(of: find.text(text), matching: find.byType(Opacity))
        .first)
    .opacity;

Widget _app(Widget child, {bool reduced = false}) => MaterialApp(
    home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Scaffold(body: child)));

void main() {
  testWidgets('a reveal cascade staggers and settles within the player token',
      (tester) async {
    await tester.pumpWidget(_app(RevealScope(
        child: Column(
            children: revealed([
      const Text('first'),
      const Text('second'),
      const Text('third'),
      const Text('fourth'),
    ])))));
    expect(_opacity(tester, 'first'), 0);
    await tester.pump(const Duration(milliseconds: 60));
    // The first item is on its way before the fourth (84 ms in) starts.
    expect(_opacity(tester, 'first'), greaterThan(0));
    expect(_opacity(tester, 'fourth'), 0);
    await tester.pump(const Duration(milliseconds: StudioMotion.player));
    expect(_opacity(tester, 'first'), 1);
    expect(_opacity(tester, 'fourth'), 1);
  });

  testWidgets('items built after the window appear at once', (tester) async {
    final show = ValueNotifier(false);
    await tester.pumpWidget(_app(RevealScope(
        child: ValueListenableBuilder<bool>(
            valueListenable: show,
            builder: (_, value, __) => Column(
                children: revealed(
                    [const Text('head'), if (value) const Text('late')]))))));
    await tester.pumpAndSettle();
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)));
    show.value = true;
    await tester.pump();
    expect(_opacity(tester, 'late'), 1);
  });

  testWidgets('a new epoch replays the cascade', (tester) async {
    Widget build(Object epoch) => _app(RevealScope(
        epoch: epoch, child: Column(children: revealed([const Text('row')]))));
    await tester.pumpWidget(build(1));
    await tester.pumpAndSettle();
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)));
    await tester.pumpWidget(build(2));
    expect(_opacity(tester, 'row'), 0);
    await tester.pumpAndSettle();
    expect(_opacity(tester, 'row'), 1);
  });

  testWidgets('reduced motion shows every item at once', (tester) async {
    await tester.pumpWidget(_app(
        RevealScope(
            child:
                Column(children: revealed([const Text('a'), const Text('b')]))),
        reduced: true));
    expect(_opacity(tester, 'a'), 1);
    expect(_opacity(tester, 'b'), 1);
  });

  testWidgets('the scope reads reduced motion above a local override',
      (tester) async {
    // Home silences the other primitives below its scope; the cascade still
    // plays because the scope itself sits above that override.
    await tester.pumpWidget(_app(RevealScope(
        child: Builder(
            builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: Column(children: revealed([const Text('shelf')])))))));
    expect(_opacity(tester, 'shelf'), 0);
    await tester.pumpAndSettle();
    expect(_opacity(tester, 'shelf'), 1);
  });

  testWidgets('a header recedes as its list scrolls', (tester) async {
    final controller = ScrollController();
    await tester.pumpWidget(_app(ListView(controller: controller, children: [
      ScrollParallax(
          controller: controller,
          child: const SizedBox(height: 300, child: Text('cover'))),
      for (var i = 0; i < 30; i++) SizedBox(height: 60, child: Text('row $i')),
    ])));
    expect(_opacity(tester, 'cover'), 1);
    controller.jumpTo(160);
    await tester.pump();
    expect(_opacity(tester, 'cover'), lessThan(1));
    controller.dispose();
  });
}
