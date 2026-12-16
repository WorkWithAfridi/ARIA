part of 'main.dart';

class Song {
  const Song(this.id, this.title, this.artist, this.album, this.color,
      this.icon, this.duration,
      {this.coverId, this.videoId, this.artworkUrl});
  final String id, title, artist, album;
  final Color color;
  final IconData icon;
  final int duration;
  final String? coverId;
  final String? videoId, artworkUrl;
  bool get isStream => videoId != null;
  @override
  bool operator ==(Object other) => other is Song && other.id == id;
  @override
  int get hashCode => id.hashCode;
  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'album': album,
        'duration': duration,
        'videoId': videoId,
        'artworkUrl': artworkUrl
      };
  factory Song.fromJson(Map<String, dynamic> data) {
    final id = data['id'] as String;
    if (data['videoId'] == null) {
      for (final song in songs) {
        if (song.id == id) return song;
      }
    }
    return Song(
        id,
        data['title'] as String,
        data['artist'] as String,
        data['album'] as String? ?? data['title'] as String,
        const Color(0xFF24373B),
        Icons.music_note,
        (data['duration'] as num?)?.toInt() ?? 0,
        videoId: data['videoId'] as String?,
        artworkUrl: data['artworkUrl'] as String?);
  }
  String get artworkId => coverId ?? id;
  String get albumId =>
      isStream ? 'release-$videoId' : album.toLowerCase().replaceAll(' ', '-');
  String get artistId => artist.toLowerCase().replaceAll(' ', '-');
}

const songs = <Song>[
  Song('glass', 'Glass Tides', 'Nora Vale', 'Glass Tides', Color(0xFFBED9D2),
      Icons.album, 224),
  Song('after', 'Afterimage', 'Mira Sol', 'Afterimage', Color(0xFFE9A079),
      Icons.waves, 198),
  Song('lunar', 'Lunar Field', 'Aster North', 'Lunar Field', Color(0xFF24243E),
      Icons.nightlight_round, 246),
  Song('soft', 'Soft Geometry', 'June Sable', 'Soft Geometry',
      Color(0xFFB86C4C), Icons.equalizer, 205),
  Song('high', 'Night Transit', 'Nora Vale', 'Night Transit', Color(0xFF173C44),
      Icons.graphic_eq, 231),
  Song('paper', 'Paper Cities', 'Mira Sol', 'Paper Cities', Color(0xFFB5AA86),
      Icons.circle_outlined, 189),
  Song('blue', 'Blue Hours', 'Nora Vale', 'Blue Hours', Color(0xFF315479),
      Icons.album, 213),
  Song('ember', 'Ember Lines', 'Mira Sol', 'Ember Lines', Color(0xFF61372D),
      Icons.circle, 187),
  Song('quiet', 'Quiet Orbit', 'Aster North', 'Quiet Orbit', Color(0xFF423B51),
      Icons.nightlight, 252),
  Song('salt', 'Salt Air', 'June Sable', 'Salt Air', Color(0xFF9DB8B2),
      Icons.waves, 207),
  Song('distant', 'Distant Rooms', 'Nora Vale', 'Distant Rooms',
      Color(0xFF595B40), Icons.equalizer, 238),
  Song('slow', 'Slow Motion', 'Mira Sol', 'Slow Motion', Color(0xFF454041),
      Icons.circle_outlined, 229),
  Song('glass-water', 'Quiet Water', 'Nora Vale', 'Glass Tides',
      Color(0xFFBED9D2), Icons.album, 191,
      coverId: 'glass'),
  Song('glass-undertow', 'Undertow', 'Nora Vale', 'Glass Tides',
      Color(0xFFBED9D2), Icons.album, 237,
      coverId: 'glass'),
  Song('glass-light', 'First Light', 'Nora Vale', 'Glass Tides',
      Color(0xFFBED9D2), Icons.album, 208,
      coverId: 'glass'),
];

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
  Future<List<DiscoverySection>> homeSections({String query = ''});
}

class MockMusicRepository implements MusicRepository {
  const MockMusicRepository();
  @override
  List<Song> get tracks => songs;
  @override
  bool get isOnline => false;
  @override
  Future<List<Song>> search(String query) async => tracks
      .where((s) => '${s.title} ${s.artist} ${s.album}'
          .toLowerCase()
          .contains(query.toLowerCase()))
      .toList();
  @override
  void close() {}
}

class MusicAlbum {
  const MusicAlbum(this.id, this.title, this.artist, this.trackIds,
      {this.source = songs});
  final List<Song> source;
  final String id, title, artist;
  final List<String> trackIds;
  List<Song> get tracks =>
      source.where((x) => trackIds.contains(x.id)).toList();
}

class MusicArtist {
  const MusicArtist(this.id, this.name, {this.source = songs});
  final List<Song> source;
  final String id, name;
  List<Song> get tracks => source.where((x) => x.artistId == id).toList();
}

List<MusicAlbum> get albums => {for (final x in songs) x.albumId: x}
    .values
    .map((x) => MusicAlbum(x.albumId, x.album, x.artist,
        songs.where((t) => t.albumId == x.albumId).map((t) => t.id).toList()))
    .toList();
List<MusicArtist> get artists => {for (final x in songs) x.artistId: x.artist}
    .entries
    .map((e) => MusicArtist(e.key, e.value))
    .toList();
