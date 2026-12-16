import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

const _nora = Song('remote-a', 'Soft Light', 'Nora Vale', 'Soft Light',
    Colors.black, Icons.music_note, 180,
    videoId: 'remote-a');
const _noraB = Song('remote-b', 'Blue Hour', 'Nora Vale', 'Blue Hour',
    Colors.black, Icons.music_note, 180,
    videoId: 'remote-b');
const _mira = Song('remote-c', 'Open Window', 'Mira Sol', 'Open Window',
    Colors.black, Icons.music_note, 180,
    videoId: 'remote-c');

class _HomeRepository implements MusicRepository {
  final queries = <String>[];
  @override
  List<Song> get tracks => const [_nora, _noraB, _mira];
  @override
  bool get isOnline => true;
  @override
  Future<List<Song>> search(String query) async {
    queries.add(query);
    return tracks;
  }

  @override
  void close() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('first launch uses discovery without fabricated listening history',
      () async {
    final repository = _HomeRepository();
    final session = MusicSession(persist: false, repository: repository);
    await session.ready;

    expect(session.recentTracks, isEmpty);
    expect(session.homeRecommendationTitle, 'Fresh discoveries');
    expect(session.homeDiscoveryQuery, contains('new music'));
    expect(session.quickPicks, isNotEmpty);

    await session.close();
  });

  test('successful play history changes the home recommendation query',
      () async {
    final repository = _HomeRepository();
    final session = MusicSession(persist: false, repository: repository);
    await session.ready;
    session.play(_nora);
    session.play(_nora);
    await session.refreshHome();

    expect(session.playCounts[_nora.id], 2);
    expect(session.recentTracks.first.id, _nora.id);
    expect(
        session.homeRecommendationTitle, 'Because you listened to Nora Vale');
    expect(repository.queries.last, contains('Nora Vale Soft Light'));
    expect(session.quickPicks.first.id, _nora.id);
    expect(
        session.homeRecommendations
            .where((song) => song.artist == 'Nora Vale')
            .length,
        lessThanOrEqualTo(2));
    expect(
        session.quickPicks.where((song) => song.artist == 'Nora Vale').length,
        lessThanOrEqualTo(2));

    await session.close();
  });

  test('recent searches provide discovery context before a listener has plays',
      () async {
    final repository = _HomeRepository();
    final session = MusicSession(persist: false, repository: repository);
    await session.ready;
    session.rememberSearch('dream pop');
    await session.refreshHome();

    expect(session.homeRecommendationTitle, 'Based on your recent searches');
    expect(repository.queries.last, contains('dream pop similar music'));

    await session.close();
  });
}
