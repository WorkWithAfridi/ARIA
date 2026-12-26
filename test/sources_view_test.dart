// ignore_for_file: deprecated_member_use
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aria/main.dart';

class _Provider implements StreamProvider {
  _Provider(this.id, this.label, this.kind);
  @override
  final String id, label;
  @override
  final ProviderKind kind;
  @override
  bool get available => true;
  @override
  bool handles(Song song) => true;
  @override
  Future<List<AudioSourceCandidate>> resolve(Song song,
          {List<AudioSourceCandidate> failed = const [],
          bool fresh = false,
          bool allowUnsure = false}) async =>
      const [];
}

class _Matching extends _Provider implements MatchingStreamProvider {
  _Matching(super.id, super.label, super.kind);
  @override
  Future<ProviderMatch?> match(Song song) async =>
      ProviderMatch('x', .6, title: song.title, artist: 'Someone else');
}

MusicSession _session() => MusicSession(persist: false, streamProviders: [
      PipedProvider(),
      _Provider('innertubex', 'YouTube Music', ProviderKind.youtube),
      _Provider('newpipe', 'NewPipe', ProviderKind.youtube),
      _Matching('audius', 'Audius', ProviderKind.catalog),
    ]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final font in const {
      'Inter': 'assets/fonts/InterVariable.ttf',
      'Manrope': 'assets/fonts/ManropeVariable.ttf',
    }.entries) {
      await (FontLoader(font.key)..addFont(rootBundle.load(font.value))).load();
    }
  });

  for (final size in const {
    'phone': Size(390, 844),
    'desktop': Size(1440, 900),
  }.entries) {
    testWidgets('Music sources page at ${size.key}', (tester) async {
      tester.view.physicalSize = size.value;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final s = _session();
      addTearDown(s.dispose);
      s.providers.health.recordFailure('newpipe', forbidden: true);
      final key = GlobalKey();
      await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ariaTheme(Brightness.dark),
          home: RepaintBoundary(key: key, child: SourcesPage(s: s))));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Music sources'), findsWidgets);
      expect(find.textContaining('Needs setup'), findsOneWidget);
      expect(find.textContaining('Paused after errors'), findsOneWidget);
      expect(find.textContaining('May play a different recording'),
          findsOneWidget);
      if (const bool.fromEnvironment('CAPTURE_UI')) {
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final dir = Directory('build/ui-review/dark')
            ..createSync(recursive: true);
          File('${dir.path}/${size.key == 'phone' ? '' : 'desktop-'}sources.png')
              .writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      // Turning a source on and off goes through the view model.
      final audius = find.ancestor(
          of: find.text('Audius'), matching: find.byType(SettingsRow));
      await tester
          .tap(find.descendant(of: audius, matching: find.byType(Switch)));
      await tester.pumpAndSettle();
      expect(s.providers.isEnabled(s.providers.provider('audius')!), isTrue);

      // A source that needs setup opens its settings.
      await tester.tap(find.text('Set up'));
      await tester.pumpAndSettle();
      expect(find.text('API address'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'pipedapi.example');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(s.providers.provider('piped')!.available, isTrue);
    });
  }

  testWidgets('reordering works from the screen reader actions',
      (tester) async {
    final s = _session();
    addTearDown(s.dispose);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(
        theme: ariaTheme(Brightness.dark), home: SourcesPage(s: s)));
    await tester.pumpAndSettle();
    expect(s.providers.orderedIds.first, 'piped');
    final node = tester.getSemantics(find
        .ancestor(of: find.text('Piped'), matching: find.byType(Semantics))
        .first);
    final moveDown = node.getSemanticsData().customSemanticsActionIds!.first;
    tester.binding.pipelineOwner.semanticsOwner!
        .performAction(node.id, SemanticsAction.customAction, moveDown);
    await tester.pumpAndSettle();
    expect(s.providers.orderedIds.take(2), ['innertubex', 'piped']);
    handle.dispose();
  });

  testWidgets('Try another source lists matches with their confidence',
      (tester) async {
    final s = _session();
    addTearDown(s.dispose);
    // Catalog sources start off.
    s.providers.setEnabled('audius', true);
    await tester.pumpWidget(MaterialApp(
        theme: ariaTheme(Brightness.dark),
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () => showSourcePicker(context, s, songs.first),
                    child: const Text('open'))))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Try another source'), findsOneWidget);
    expect(find.text('YouTube Music'), findsOneWidget);
    expect(find.text('The same song'), findsWidgets);
    expect(
        find.textContaining('Might be a different recording'), findsOneWidget);
    expect(find.text('Always use it for this song'), findsOneWidget);
  });
}
