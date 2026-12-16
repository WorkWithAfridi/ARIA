import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

const _remoteSong = Song('remote-art', 'Soft Light', 'Nora Vale', 'Soft Light',
    Colors.black, Icons.music_note, 180,
    videoId: 'remote-art', artworkUrl: 'https://example.com/soft-light.jpg');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('remote artwork stays full-color for $brightness',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
          theme: stillwaveTheme(brightness),
          home:
              Scaffold(body: Center(child: Art(song: _remoteSong, size: 72)))));

      expect(find.byType(ColorFiltered), findsNothing);
      final image = tester.widget<Image>(find.byType(Image));
      expect(image.filterQuality, FilterQuality.medium);
      expect(image.image, isA<NetworkImage>());
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }
}
