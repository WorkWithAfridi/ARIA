import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:stillwave/main.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Android search and generated playlists page beyond previews',
      (tester) async {
    final repository = YoutubeMusicRepository();
    final search = SearchViewModel(repository: repository);
    GeneratedPlaylistViewModel? mix;
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    try {
      await tester.runAsync(() async {
        search.category('Songs');
        await search.submit('Daft Punk');
        expect(search.state.error, isEmpty);
        expect(search.state.results.length, greaterThanOrEqualTo(20));
        final firstCount = search.state.items.length;
        expect(search.state.nextPageToken, isNotNull);
        await search.loadMore();
        expect(search.state.error, isEmpty);
        expect(search.state.items.length, greaterThan(firstCount));
        mix = GeneratedPlaylistViewModel(
            repository, [search.state.results.first]);
        await mix!.loadMore(fillInitial: true);
        expect(mix!.state.error, isEmpty);
        expect(mix!.state.tracks, hasLength(30));
        await mix!.loadMore();
        expect(mix!.state.error, isEmpty);
        expect(mix!.state.tracks.length, greaterThan(30));
        expect(mix!.state.tracks.map((song) => song.videoId).toSet().length,
            mix!.state.tracks.length);
      });
    } finally {
      await mix?.close();
      await search.close();
      repository.close();
    }
  });
}
