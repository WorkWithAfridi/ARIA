import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aria/main.dart';

Song _t(String id, String artist) =>
    Song('yt:$id', 'Song $id', artist, '$id album', 180, videoId: id);

class _RadioRepo
    implements MusicRepository, PaginatedRecommendationsRepository {
  _RadioRepo(this.artistOf);
  final String Function(int i) artistOf;
  @override
  bool get isOnline => true;
  @override
  List<Song> get tracks => [];
  @override
  Future<List<Song>> search(String query) async => [];
  @override
  void close() {}
  @override
  Future<RecommendationPage> recommendations(Song seed,
          {String? pageToken}) async =>
      RecommendationPage(
          [for (var i = 0; i < 8; i++) _t('${seed.videoId}-r$i', artistOf(i))]);
}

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

  test('the diversity pass spreads look-alike songs apart', () {
    final model = TasteModel.train(TasteModel.input(
      events: const [],
      playlists: [
        ['a1', 'a2', 'a3', 'a4', 'a5'],
        ['b1', 'b2', 'b3', 'b4', 'b5'],
      ],
      related: const {},
    ));
    Song song(String id) => Song(id, 'Song $id', id, 'Album', 180);
    final ranked = [song('a1'), song('a2'), song('a3'), song('b1')];
    final scores = {'a1': 10.0, 'a2': 9.6, 'a3': 9.2, 'b1': 9.0};
    final spread =
        HomeFeedSession.spreadByTaste(model, ranked, (s) => scores[s.id]!);
    expect(spread.first.id, 'a1');
    expect(spread.indexWhere((s) => s.id == 'b1'), lessThan(3));
    expect(spread.toSet().length, 4);
  });

  test('autoplay plays songs by artists the listener loves sooner', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = _RadioRepo((i) => i == 5 ? 'Loved' : 'Other $i');
    final s = MusicSession(
        persist: false,
        repository: repo,
        clock: () => DateTime(2026, 12, 24, 9));
    await s.ready;
    s.like(_t('loved-hit', 'Loved'));
    final seed = _t('seed', 'Seed');
    s.playFromCollection(seed, [seed]);
    await Future<void>.delayed(Duration.zero);
    final added = s.queue
        .where((x) => s.playback.state.autoplayIds.contains(x.id))
        .toList();
    expect(added, isNotEmpty);
    // The radio had it sixth.
    expect(added.indexWhere((x) => x.artist == 'Loved'), lessThan(3));
    await s.close();
  });

  test('vibe radio mixes the playlist with songs close to it', () async {
    final calm = [for (var i = 0; i < 10; i++) _t('calm$i', 'Calm $i')];
    final loud = [for (var i = 0; i < 6; i++) _t('loud$i', 'Loud $i')];
    final s = MusicSession(
        persist: false, repository: _OfflineRepository([...calm, ...loud]));
    await s.ready;
    s.library.createPlaylist('Night drive');
    s.library.addPlaylistTracks('Night drive', calm.take(6));
    s.library.createPlaylist('Late');
    s.library.addPlaylistTracks('Late', calm.skip(3));
    s.library.createPlaylist('Gym');
    s.library.addPlaylistTracks('Gym', loud);

    expect(s.playVibe('Night drive'), isTrue);
    expect(s.queueSource?.label, 'Vibe · Night drive');
    final ids = s.queue.map((x) => x.id).toSet();
    expect(ids.containsAll(calm.take(6).map((x) => x.id)), isTrue);
    expect(ids.intersection(calm.skip(6).map((x) => x.id).toSet()), isNotEmpty);
    expect(ids.any((id) => id.contains('loud')), isFalse);
    expect(s.playVibe('Missing'), isFalse);
    await s.close();
  });
}
