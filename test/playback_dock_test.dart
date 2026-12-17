import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

void main() {
  for (final width in [320.0, 390.0, 1200.0]) {
    for (final scale in [1.0, 1.6]) {
      for (final detail in [false, true]) {
        testWidgets('dock $width text $scale detail $detail', (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPadding);
          final s = MusicSession(persist: false);
          await tester.pumpWidget(MaterialApp(
              theme: stillwaveTheme(Brightness.dark),
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!),
              home: detail
                  ? CollectionPage(
                      s: s, title: 'Album', kind: 'Album', items: songs)
                  : Shell(state: s)));
          await tester.pumpAndSettle();
          final player = tester.getRect(find.byType(MiniPlayer));
          final scroll = detail
              ? find.byType(ListView).first
              : find.byKey(const PageStorageKey('home-scroll'));
          expect(tester.getRect(scroll).bottom, lessThanOrEqualTo(player.top));
          if (width < 760) {
            final navigation = tester.getRect(find.byType(NavigationBar));
            // App-bar/status-bar insets must not become blank padding above tabs.
            expect(navigation.height, closeTo(64, .1));
            expect(navigation.top - player.bottom, closeTo(8, .1));
            expect(navigation.bottom, closeTo(820, .1));
          } else {
            expect(find.byType(NavigationRail), findsOneWidget);
            expect(player.bottom, closeTo(812, .1));
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          s.dispose();
        });
      }
    }
  }
}
