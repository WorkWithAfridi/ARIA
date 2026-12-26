part of '../../app/app.dart';

String? officialTrackArtwork(String? url) => url?.replaceFirst(
      RegExp(r'=w\d+-h\d+.*$'),
      '=s0',
    );

String? sizedArtworkUrl(String? url, int pixels) => url?.replaceFirst(
      RegExp(r'=s0$'),
      '=w${pixels.clamp(96, 640)}-h${pixels.clamp(96, 640)}-l90-rj',
    );

bool isPlayCountArtist(String value) =>
    RegExp(r'^\s*\d[\d,.]*\s*[MB]\s*(?:plays?|views?|streams?)\s*$',
            caseSensitive: false)
        .hasMatch(value);

/// How good a file is, from what its format says.
enum AudioQuality { lossy, lossless, hiRes }

/// What is known about an audio file's format. Every field may be missing:
/// a device that does not report bit depth leaves it null, and nothing is
/// guessed (docs/AUDIO_HIFI.md §4.7).
@immutable
class AudioFormatInfo {
  const AudioFormatInfo(
      {this.codec = '',
      this.mimeType = '',
      this.bitrate,
      this.sampleRate,
      this.bitDepth});

  /// Short codec name: FLAC, ALAC, WAV, AIFF, MP3, AAC, Opus, Vorbis, or ''.
  final String codec;
  final String mimeType;

  /// Bits per second.
  final int? bitrate;

  /// Hertz.
  final int? sampleRate;
  final int? bitDepth;

  static const _lossless = {'FLAC', 'ALAC', 'WAV', 'AIFF'};

  bool get lossless => _lossless.contains(codec);

  AudioQuality get quality => !lossless
      ? AudioQuality.lossy
      : (bitDepth ?? 0) > 16 || (sampleRate ?? 0) > 48000
          ? AudioQuality.hiRes
          : AudioQuality.lossless;

  /// "Hi-Res", "Lossless" or ''.
  String get badge => switch (quality) {
        AudioQuality.hiRes => 'Hi-Res',
        AudioQuality.lossless => 'Lossless',
        AudioQuality.lossy => '',
      };

  /// "24-bit / 96 kHz", "44.1 kHz" or ''.
  String get resolution {
    final rate = sampleRate;
    final khz = rate == null || rate <= 0
        ? ''
        : '${(rate / 1000).toStringAsFixed(rate % 1000 == 0 ? 0 : 1)} kHz';
    final depth = bitDepth == null || bitDepth! <= 0 ? '' : '$bitDepth-bit';
    return [depth, khz].where((part) => part.isNotEmpty).join(' / ');
  }

  /// The codec from a MIME type and, failing that, a file name.
  static String codecFor(String mimeType, [String name = '']) {
    final mime = mimeType.toLowerCase();
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    if (mime.contains('flac') || ext == 'flac') return 'FLAC';
    if (mime.contains('alac') || ext == 'alac') return 'ALAC';
    if (mime.contains('wav') || ext == 'wav') return 'WAV';
    if (mime.contains('aiff') || ext == 'aif' || ext == 'aiff') return 'AIFF';
    if (mime.contains('mpeg') || ext == 'mp3') return 'MP3';
    if (mime.contains('opus') || ext == 'opus') return 'Opus';
    if (mime.contains('ogg') || mime.contains('vorbis') || ext == 'ogg') {
      return 'Vorbis';
    }
    if (mime.contains('mp4') ||
        mime.contains('aac') ||
        ext == 'm4a' ||
        ext == 'aac') {
      return 'AAC';
    }
    return '';
  }

  Map<String, Object?> toJson() => {
        'codec': codec,
        if (mimeType.isNotEmpty) 'mime': mimeType,
        if (bitrate != null) 'bitrate': bitrate,
        if (sampleRate != null) 'rate': sampleRate,
        if (bitDepth != null) 'bits': bitDepth,
      };

  static int? _positive(Object? value) =>
      value is num && value > 0 ? value.toInt() : null;

  static AudioFormatInfo? tryParse(Object? value) {
    if (value is! Map) return null;
    return AudioFormatInfo(
        codec: value['codec'] as String? ?? '',
        mimeType: value['mime'] as String? ?? '',
        bitrate: _positive(value['bitrate']),
        sampleRate: _positive(value['rate']),
        bitDepth: _positive(value['bits']));
  }

  @override
  bool operator ==(Object other) =>
      other is AudioFormatInfo &&
      other.codec == codec &&
      other.mimeType == mimeType &&
      other.bitrate == bitrate &&
      other.sampleRate == sampleRate &&
      other.bitDepth == bitDepth;
  @override
  int get hashCode =>
      Object.hash(codec, mimeType, bitrate, sampleRate, bitDepth);
}

/// Parsed credits per song: songs are immutable, so the parse runs once.
final _artistCredits = Expando<List<ArtistCredit>>('artistCredits');

class Song {
  const Song(this.id, this.title, this.artist, this.album, this.color,
      this.icon, this.duration,
      {this.localUri,
      this.localAlbumId,
      this.trackNumber,
      this.format,
      this.coverId,
      this.videoId,
      this.artworkUrl,
      this.providerAlbumId,
      this.providerArtistId,
      this.providerArtists = const [],
      this.providerPlaylistId,
      this.providerPlaylistName,
      this.explicit = false,
      this.musicVideoType});
  final String id, title, artist, album;
  final Color color;
  final IconData icon;
  final int duration;
  final String? coverId;
  final String? videoId, artworkUrl;
  final String? providerAlbumId,
      providerArtistId,
      providerPlaylistId,
      providerPlaylistName,
      musicVideoType;
  final bool explicit;

  /// Every artist the provider credits, each with its own id when it has
  /// one (YouTube Music sends one run per artist). Empty when the provider
  /// sent only a joined name, as older saved songs did.
  final List<ArtistCredit> providerArtists;

  /// Every artist on this song, leads first: the provider's credits merged
  /// with what the artist and title strings say ("feat.", "&", " x " …).
  /// See [ArtistCredits].
  List<ArtistCredit> get artistCredits => _artistCredits[this] ??=
      ArtistCredits.parse(
          artist: artist,
          title: title,
          provided: providerArtists,
          primaryId: providerArtistId);

  /// A file on this device (a MediaStore `content://` URI), for songs from
  /// the local library. Null for streams and demo songs.
  final String? localUri;

  /// MediaStore's album id, for local songs: it groups an album's files even
  /// when two artists use the same album title.
  final String? localAlbumId;

  /// Disc × 1000 + track number from the file's tags, for album order.
  final int? trackNumber;

  /// The file's format, for local songs.
  final AudioFormatInfo? format;
  bool get isStream => videoId != null;
  bool get isLocal => localUri != null;

  /// Where a local song comes from, for its row: "Hi-Res", "Lossless", the
  /// codec, or "On this device". Empty for streams.
  String get localLabel {
    if (!isLocal) return '';
    final info = format;
    if (info == null) return 'On this device';
    if (info.badge.isNotEmpty) return info.badge;
    return info.codec.isNotEmpty ? info.codec : 'On this device';
  }

  /// Demo songs ship their artwork in `assets/artwork`.
  bool get hasBundledArtwork => !isStream && !isLocal;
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
        'artworkUrl': artworkUrl,
        'providerAlbumId': providerAlbumId,
        'providerArtistId': providerArtistId,
        if (providerArtists.isNotEmpty)
          'artists': [for (final credit in providerArtists) credit.toJson()],
        'providerPlaylistId': providerPlaylistId,
        'providerPlaylistName': providerPlaylistName,
        'explicit': explicit,
        'musicVideoType': musicVideoType,
        if (localUri != null) 'localUri': localUri,
        if (localAlbumId != null) 'localAlbumId': localAlbumId,
        if (trackNumber != null) 'track': trackNumber,
        if (format != null) 'format': format!.toJson(),
      };

  /// Builds a song from a catalog row (search, browse or collection result).
  /// Returns null when the row has no playable id or title.
  static Song? fromRow(Map<Object?, Object?> row) {
    final videoId = row['videoId'] as String? ?? row['id'] as String?;
    final title = row['title'] as String?;
    if (videoId == null || title == null) return null;
    return Song(
      'yt:$videoId',
      title,
      row['artist'] as String? ?? 'Unknown artist',
      row['album'] as String? ?? title,
      const Color(0xFF24373B),
      Icons.music_note,
      (row['duration'] as num?)?.toInt() ?? 0,
      videoId: videoId,
      artworkUrl: officialTrackArtwork(row['artworkUrl'] as String?),
      providerAlbumId: row['albumId'] as String?,
      providerArtistId: row['artistId'] as String?,
      providerArtists: ArtistCredit.listFromJson(row['artists']),
      providerPlaylistId: row['providerPlaylistId'] as String?,
      providerPlaylistName: row['providerPlaylistName'] as String?,
      explicit: row['explicit'] as bool? ?? false,
      musicVideoType: row['musicVideoType'] as String?,
    );
  }

  factory Song.fromJson(Map<String, dynamic> data) {
    final id = data['id'] as String;
    final localUri = data['localUri'] as String?;
    if (data['videoId'] == null && localUri == null) {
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
        artworkUrl: officialTrackArtwork(data['artworkUrl'] as String?),
        providerAlbumId: data['providerAlbumId'] as String?,
        providerArtistId: data['providerArtistId'] as String?,
        providerArtists: ArtistCredit.listFromJson(data['artists']),
        providerPlaylistId: data['providerPlaylistId'] as String?,
        providerPlaylistName: data['providerPlaylistName'] as String?,
        explicit: data['explicit'] as bool? ?? false,
        musicVideoType: data['musicVideoType'] as String?,
        localUri: localUri,
        localAlbumId: data['localAlbumId'] as String?,
        trackNumber: (data['track'] as num?)?.toInt(),
        format: AudioFormatInfo.tryParse(data['format']));
  }

  /// This song with [url] as its artwork (a local file's cover).
  Song withArtwork(String url) =>
      Song.fromJson({...toJson(), 'artworkUrl': url});

  /// Builds a song from a MediaStore row (`aria/library` scan). Returns null
  /// when the row has no id or URI.
  static Song? fromLocalRow(Map<Object?, Object?> row) {
    final id = row['id'];
    final uri = row['uri'] as String?;
    if (id == null || uri == null || uri.isEmpty) return null;
    String text(Object? value) => value is String ? value.trim() : '';
    final name = text(row['name']);
    var title = text(row['title']);
    if (title.isEmpty) {
      title =
          name.contains('.') ? name.substring(0, name.lastIndexOf('.')) : name;
    }
    if (title.isEmpty) return null;
    var artist = text(row['artist']);
    if (artist.isEmpty || artist == '<unknown>') artist = 'Unknown artist';
    final album = text(row['album']);
    final mime = text(row['mime']);
    int? positive(Object? value) =>
        value is num && value > 0 ? value.toInt() : null;
    return Song(
      'local:$id',
      title,
      artist,
      album.isEmpty ? title : album,
      const Color(0xFF24373B),
      Icons.music_note,
      ((positive(row['durationMs']) ?? 0) / 1000).round(),
      localUri: uri,
      localAlbumId: switch (row['albumId']) {
        final String value when value.isNotEmpty && value != '0' => value,
        _ => null,
      },
      trackNumber: positive(row['track']),
      format: AudioFormatInfo(
          codec: AudioFormatInfo.codecFor(mime, name),
          mimeType: mime,
          bitrate: positive(row['bitrate']),
          sampleRate: positive(row['sampleRate']),
          bitDepth: positive(row['bitDepth'])),
    );
  }

  String get artworkId => coverId ?? id;
  String get albumId =>
      providerAlbumId ??
      (isStream
          ? 'release-$videoId'
          : localAlbumId != null
              ? 'local-album:$localAlbumId'
              : album.toLowerCase().replaceAll(' ', '-'));
  String get artistId =>
      providerArtistId ?? artist.toLowerCase().replaceAll(' ', '-');
}

/// How a listen ended, used to learn from skips as well as full plays.
enum ListeningOutcome { completed, partial, skipped }

/// One finished listen. Events carry the artist key so scoring never has to
/// resolve a track that has since left the catalog.
@immutable
class ListeningEvent {
  const ListeningEvent({
    required this.songId,
    required this.artistKey,
    required this.startedAt,
    required this.listenedMs,
    required this.durationMs,
    required this.outcome,
    this.autoplay = false,
    this.explore = false,
  });

  final String songId, artistKey;

  /// The app picked this song (autoplay) rather than the listener.
  final bool autoplay;

  /// A short Explore preview, not a chosen play: it counts for less.
  final bool explore;

  /// Milliseconds since the Unix epoch when playback began.
  final int startedAt;
  final int listenedMs, durationMs;
  final ListeningOutcome outcome;

  /// Completed and partial listens count as real plays; skips do not.
  bool get qualified => outcome != ListeningOutcome.skipped;

  Map<String, dynamic> toJson() => {
        'id': songId,
        'artist': artistKey,
        'at': startedAt,
        'ms': listenedMs,
        'dur': durationMs,
        'o': outcome.index,
        if (autoplay) 'auto': true,
        if (explore) 'x': true,
      };

  static ListeningEvent? tryParse(Object? value) {
    if (value is! Map) return null;
    final id = value['id'], artist = value['artist'], at = value['at'];
    final outcome = value['o'];
    if (id is! String ||
        id.isEmpty ||
        artist is! String ||
        at is! num ||
        outcome is! int ||
        outcome < 0 ||
        outcome >= ListeningOutcome.values.length) return null;
    return ListeningEvent(
        songId: id,
        artistKey: artist,
        startedAt: at.toInt(),
        listenedMs: (value['ms'] as num?)?.toInt() ?? 0,
        durationMs: (value['dur'] as num?)?.toInt() ?? 0,
        autoplay: value['auto'] == true,
        explore: value['x'] == true,
        outcome: ListeningOutcome.values[outcome]);
  }
}

/// Stable lowercase artist identity shared by listening events, hidden
/// artists and Home ranking. Empty when the provider gave no artist.
String homeArtistKey(Song song) =>
    (song.artist.trim().isEmpty ? song.providerArtistId ?? '' : song.artist)
        .trim()
        .toLowerCase();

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

class SearchHit {
  const SearchHit({
    required this.kind,
    required this.id,
    required this.title,
    this.subtitle = '',
    this.sectionTitle = '',
    this.artworkUrl,
    this.song,
    this.topResult = false,
  });

  final String kind, id, title, subtitle, sectionTitle;
  final String? artworkUrl;
  final Song? song;

  /// The provider marked this as the best match for the query.
  final bool topResult;

  factory SearchHit.fromMap(Map<Object?, Object?> row) {
    final category = (row['searchCategory'] as String? ?? '').toLowerCase();
    final kind =
        category == 'profiles' ? 'profile' : row['kind'] as String? ?? 'song';
    final title = row['title'] as String? ?? '';
    final song = kind == 'song' ? Song.fromRow(row) : null;
    return SearchHit(
      kind: kind,
      id: row['id'] as String? ?? row['videoId'] as String? ?? title,
      title: title,
      sectionTitle: row['sectionTitle'] as String? ?? '',
      subtitle: row['subtitle'] as String? ??
          row['artist'] as String? ??
          row['album'] as String? ??
          '',
      artworkUrl: row['artworkUrl'] as String?,
      song: song,
      topResult: row['topResult'] == true,
    );
  }
}

class SearchSuggestionData {
  const SearchSuggestionData({this.queries = const [], this.tracks = const []});
  final List<String> queries;
  final List<Song> tracks;
}

class SearchItemsPage {
  const SearchItemsPage({this.items = const [], this.nextPageToken});
  final List<SearchHit> items;
  final String? nextPageToken;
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

class CollectionPreview {
  CollectionPreview(
      {required this.id,
      required this.kind,
      required this.title,
      required this.hint,
      required this.familiar,
      this.providerId,
      this.artworkUrl,
      this.coverTrack,
      Iterable<Song> tracks = const []})
      : tracks = List.unmodifiable(tracks);
  final String id, kind, title, hint;
  final String? providerId, artworkUrl;
  final bool familiar;
  final List<Song> tracks;

  /// A chosen cover song (local playlists); otherwise the first track.
  final Song? coverTrack;
}

class SavedCollection {
  const SavedCollection({
    required this.kind,
    required this.providerId,
    required this.title,
    this.subtitle = '',
    this.artworkUrl,
  });

  final String kind, providerId, title, subtitle;
  final String? artworkUrl;

  String get id => '$kind:$providerId';

  Map<String, dynamic> toJson() => {
        'kind': kind,
        'providerId': providerId,
        'title': title,
        'subtitle': subtitle,
        'artworkUrl': artworkUrl,
      };

  factory SavedCollection.fromJson(Map<String, dynamic> json) =>
      SavedCollection(
        kind: json['kind'] as String? ?? 'Playlist',
        providerId: json['providerId'] as String? ?? '',
        title: json['title'] as String? ?? '',
        subtitle: json['subtitle'] as String? ?? '',
        artworkUrl: json['artworkUrl'] as String?,
      );
}

/// True for the artist names providers or older saves use when no real artist
/// is known. Never shown as a real artist and never used as a taste signal.
bool isPlaceholderArtist(String name) {
  final key = name.trim().toLowerCase();
  return key == 'unknown artist' || key == 'youtube music';
}
