import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

List<String> _ids(String prefix, int count) =>
    [for (var i = 0; i < count; i++) '$prefix$i'];

double _mean(Iterable<double> values) =>
    values.fold<double>(0, (a, b) => a + b) / values.length;

ListeningEvent _listen(String id, int minute,
        {ListeningOutcome outcome = ListeningOutcome.completed,
        bool explore = false}) =>
    ListeningEvent(
        songId: id,
        artistKey: 'artist',
        startedAt: minute * 60000,
        listenedMs: 180000,
        durationMs: 180000,
        outcome: outcome,
        explore: explore);

Song _song(String id, String artist) =>
    Song(id, 'Song $id', artist, 'Album', Colors.black, Icons.music_note, 180,
        videoId: id);

class _OfflineRepository implements MusicRepository {
  _OfflineRepository(this.tracks);
  @override
  final List<Song> tracks;
  @override
  bool get isOnline => false;
  @override
  Future<List<Song>> search(String query) async => const [];
  @override
  void close() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final calm = _ids('calm', 10), loud = _ids('loud', 10);
  TasteTrainingInput twoVibes() => TasteModel.input(
        events: const [],
        playlists: [calm.sublist(0, 6), loud.sublist(0, 6)],
        related: {
          calm[0]: calm.sublist(4),
          calm[1]: calm.sublist(5),
          loud[0]: loud.sublist(4),
          loud[1]: loud.sublist(5),
        },
      );

  test('songs that appear together end up closer than songs that never do', () {
    final model = TasteModel.train(twoVibes());
    final within = [
      for (final a in calm.take(5))
        for (final b in calm.skip(5)) model.similarity(a, b),
      for (final a in loud.take(5))
        for (final b in loud.skip(5)) model.similarity(a, b),
    ];
    final across = [
      for (final a in calm)
        for (final b in loud) model.similarity(a, b),
    ];
    expect(_mean(within), greaterThan(_mean(across) + .3));
  });

  test('a playlist vibe reaches related songs that are not in it', () {
    final model = TasteModel.train(twoVibes());
    final calmVibe = model.centroid({for (final id in calm.take(6)) id: 1});
    final loudVibe = model.centroid({for (final id in loud.take(6)) id: 1});
    for (final id in calm.skip(6)) {
      expect(model.fit(id, calmVibe), greaterThan(model.fit(id, loudVibe)),
          reason: id);
    }
  });

  test('training is deterministic', () {
    final a = TasteModel.train(twoVibes()), b = TasteModel.train(twoVibes());
    for (final id in [...calm, ...loud]) {
      expect(a.vectorOf(id), b.vectorOf(id));
    }
  });

  test('without evidence the model is empty and every fit is zero', () {
    final model = TasteModel.train(TasteModel.input(
        events: const [], playlists: const [], related: const {}));
    expect(model.isEmpty, isTrue);
    expect(model.fit('anything', model.centroid({'anything': 1})), 0);
  });

  test('sessions split on long gaps and ignore skips and Explore clips', () {
    final input = TasteModel.input(
      events: [
        _listen('a', 0),
        _listen('b', 4),
        _listen('skip', 8, outcome: ListeningOutcome.skipped),
        _listen('clip', 9, explore: true),
        _listen('c', 10),
        // More than 30 minutes after c ended: a new session.
        _listen('d', 120),
        _listen('e', 124),
      ],
      playlists: const [],
      related: const {},
    );
    expect(input.sessions, [
      ['a', 'b', 'c'],
      ['d', 'e'],
    ]);
  });

  test('a large input stays bounded', () {
    final related = {
      for (var seed = 0; seed < 60; seed++)
        's$seed': [for (var i = 0; i < 40; i++) 'r${seed * 7 + i}']
    };
    final watch = Stopwatch()..start();
    final model = TasteModel.train(TasteModel.input(
        events: const [], playlists: const [], related: related));
    watch.stop();
    expect(model.size, greaterThan(100));
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
  });

  test('Home offers songs that sound like a playlist', () async {
    final calmSongs = [for (final id in calm) _song(id, 'Calm $id')];
    final loudSongs = [for (final id in loud) _song(id, 'Loud $id')];
    final session = MusicSession(
        persist: false,
        repository: _OfflineRepository([...calmSongs, ...loudSongs]));
    await session.ready;
    // Two overlapping calm playlists tie calm6..calm9 to the first one.
    session.library.createPlaylist('Night drive');
    session.library.addPlaylistTracks('Night drive', calmSongs.take(6));
    session.library.createPlaylist('Late');
    session.library.addPlaylistTracks('Late', calmSongs.skip(3));
    session.library.createPlaylist('Gym');
    session.library.addPlaylistTracks('Gym', loudSongs.take(6));

    final shelves = session.homeFeed.shelves;
    final nightDrive =
        shelves.where((shelf) => shelf.title == 'Sounds like Night drive');
    final late = shelves.where((shelf) => shelf.title == 'Sounds like Late');
    final vibe = [...nightDrive, ...late];
    expect(vibe, isNotEmpty);
    for (final shelf in vibe) {
      expect(shelf.tracks.every((song) => song.id.startsWith('calm')), isTrue,
          reason: shelf.title);
    }
    await session.close();
  });
}
