part of '../../app/app.dart';

class MockMusicRepository implements MusicRepository {
  const MockMusicRepository();
  @override
  List<Song> get tracks => songs;
  @override
  bool get isOnline => false;
  @override
  Future<List<Song>> search(String query, {String category = 'Songs'}) async =>
      tracks
          .where((s) => '${s.title} ${s.artist} ${s.album}'
              .toLowerCase()
              .contains(query.toLowerCase()))
          .toList();
  @override
  void close() {}
}
