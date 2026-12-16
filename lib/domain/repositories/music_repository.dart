part of '../../app/app.dart';

abstract class MusicRepository {
  List<Song> get tracks;
  bool get isOnline;
  Future<List<Song>> search(String query);
  void close();
}

class DiscoverySection {
  DiscoverySection(this.id, this.title, Iterable<Song> tracks)
      : tracks = List.unmodifiable(tracks);
  final String id, title;
  final List<Song> tracks;
}

abstract interface class HomeDiscoveryRepository {
  Future<List<DiscoverySection>> homeSections(
      {String query = '', bool personalized = false});
}
