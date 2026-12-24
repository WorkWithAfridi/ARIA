part of '../../app/app.dart';

/// What a pasted link points at (docs/TASTE_ENGINE.md, section 5).
enum PlaylistImportKind {
  youtubePlaylist('YouTube playlist'),
  youtubeAlbum('YouTube Music album'),
  youtubeMix('YouTube mix'),
  spotifyPlaylist('Spotify playlist'),
  spotifyAlbum('Spotify album');

  const PlaylistImportKind(this.label);
  final String label;

  bool get isYouTube => this == youtubePlaylist || this == youtubeAlbum;
  bool get isSpotify => this == spotifyPlaylist || this == spotifyAlbum;
}

/// A playlist or album link the importer understands.
@immutable
class PlaylistImportLink {
  const PlaylistImportLink(this.kind, this.id, this.url);
  final PlaylistImportKind kind;
  final String id, url;

  static final _youtubeHosts =
      RegExp(r'^(?:www\.|m\.|music\.)?(?:youtube\.com|youtube-nocookie\.com)$');
  static final _bareYouTubeId =
      RegExp(r'^(?:VL)?((?:PL|OLAK5uy_|UU|FL)[A-Za-z0-9_-]{10,})$');
  static final _spotifyUri =
      RegExp(r'^spotify:(playlist|album):([A-Za-z0-9]{10,})$');
  static final _spotifyId = RegExp(r'^[A-Za-z0-9]{10,}$');

  /// Reads a pasted link, URI or bare playlist id. Null when it is not one.
  static PlaylistImportLink? parse(String text) {
    final input = text.trim().split(RegExp(r'\s+')).firstWhere(
        (part) => part.contains('youtu') || part.contains('spotify'),
        orElse: () => text.trim());
    if (input.isEmpty) return null;
    final uri = _spotifyUri.firstMatch(input);
    if (uri != null) {
      return PlaylistImportLink(
          uri.group(1) == 'album'
              ? PlaylistImportKind.spotifyAlbum
              : PlaylistImportKind.spotifyPlaylist,
          uri.group(2)!,
          'https://open.spotify.com/${uri.group(1)}/${uri.group(2)}');
    }
    final bare = _bareYouTubeId.firstMatch(input);
    if (bare != null) {
      final id = bare.group(1)!;
      return PlaylistImportLink(PlaylistImportKind.youtubePlaylist, id,
          'https://music.youtube.com/playlist?list=$id');
    }
    final parsed = Uri.tryParse(input.contains('://')
        ? input
        : 'https://${input.replaceFirst(RegExp(r'^/+'), '')}');
    if (parsed == null || parsed.host.isEmpty) return null;
    final host = parsed.host.toLowerCase();
    final segments =
        parsed.pathSegments.where((part) => part.isNotEmpty).toList();
    if (host == 'open.spotify.com' || host == 'play.spotify.com') {
      for (var i = 0; i < segments.length - 1; i++) {
        final type = segments[i];
        final id = segments[i + 1];
        if ((type == 'playlist' || type == 'album') &&
            _spotifyId.hasMatch(id)) {
          return PlaylistImportLink(
              type == 'album'
                  ? PlaylistImportKind.spotifyAlbum
                  : PlaylistImportKind.spotifyPlaylist,
              id,
              'https://open.spotify.com/$type/$id');
        }
      }
      return null;
    }
    if (!_youtubeHosts.hasMatch(host) && host != 'youtu.be') return null;
    if (segments.length >= 2 && segments.first == 'browse') {
      final browseId = segments[1];
      if (browseId.startsWith('MPREb_')) {
        return PlaylistImportLink(PlaylistImportKind.youtubeAlbum, browseId,
            'https://music.youtube.com/browse/$browseId');
      }
      final match = _bareYouTubeId.firstMatch(browseId);
      if (match != null) {
        final id = match.group(1)!;
        return PlaylistImportLink(PlaylistImportKind.youtubePlaylist, id,
            'https://music.youtube.com/playlist?list=$id');
      }
      return null;
    }
    final list = parsed.queryParameters['list']?.trim() ?? '';
    if (list.isEmpty) return null;
    // Mixes (RD…) are generated per listener and cannot be loaded as a page.
    if (list.startsWith('RD')) {
      return PlaylistImportLink(PlaylistImportKind.youtubeMix, list, input);
    }
    final id = list.startsWith('VL') ? list.substring(2) : list;
    return PlaylistImportLink(PlaylistImportKind.youtubePlaylist, id,
        'https://music.youtube.com/playlist?list=$id');
  }
}

enum PlaylistImportStatus { idle, loading, done, failed }

@immutable
class PlaylistImportState {
  const PlaylistImportState({
    this.status = PlaylistImportStatus.idle,
    this.link,
    this.title = '',
    this.found = 0,
    this.playlist,
    this.partial = false,
    this.error = '',
  });
  final PlaylistImportStatus status;
  final PlaylistImportLink? link;

  /// The source's own title, once known.
  final String title;

  /// Playable songs loaded so far.
  final int found;

  /// The local playlist created by a finished import.
  final String? playlist;

  /// True when paging stopped early; the playlist holds what loaded.
  final bool partial;
  final String error;

  bool get loading => status == PlaylistImportStatus.loading;
}

/// Imports a playlist or album link into a new local playlist. Owned by
/// [MusicSession], so an import keeps going when its dialog is closed.
class PlaylistImportViewModel extends Cubit<PlaylistImportState> {
  PlaylistImportViewModel({
    required this.load,
    required this.create,
    DateTime Function()? clock,
  })  : _clock = clock ?? DateTime.now,
        super(const PlaylistImportState());

  /// Loads one page of a provider collection ([ProviderCollectionRepository]).
  final Future<ProviderCollectionPage?> Function(String kind, String id,
      {String? pageToken}) load;

  /// Creates the local playlist and returns its final name.
  final String Function(String title, List<Song> songs, PlaylistSource source)
      create;
  final DateTime Function() _clock;
  int _generation = 0;

  static const maxSongs = 5000;
  static const maxPages = 200;
  static const pageTimeout = Duration(seconds: 30);

  /// Why [link] cannot be imported, or null when it can.
  static String? unsupportedReason(PlaylistImportLink link) =>
      switch (link.kind) {
        PlaylistImportKind.youtubeMix =>
          'YouTube mixes are made for each listener and can\'t be imported. '
              'Save the mix as a playlist on YouTube, then paste that link.',
        PlaylistImportKind.spotifyPlaylist ||
        PlaylistImportKind.spotifyAlbum =>
          'Spotify import is coming soon. For now, paste a YouTube or '
              'YouTube Music link.',
        _ => null,
      };

  Future<void> start(String text) async {
    if (state.loading) return;
    final link = PlaylistImportLink.parse(text);
    if (link == null) {
      emit(const PlaylistImportState(
          status: PlaylistImportStatus.failed,
          error: 'Paste a link to a YouTube or YouTube Music playlist.'));
      return;
    }
    final reason = unsupportedReason(link);
    if (reason != null) {
      emit(PlaylistImportState(
          status: PlaylistImportStatus.failed, link: link, error: reason));
      return;
    }
    final generation = ++_generation;
    final kind =
        link.kind == PlaylistImportKind.youtubeAlbum ? 'album' : 'playlist';
    emit(PlaylistImportState(status: PlaylistImportStatus.loading, link: link));
    final songs = <String, Song>{};
    var title = '';
    var partial = false;
    String? token;
    try {
      for (var page = 0; page < maxPages; page++) {
        ProviderCollectionPage? result;
        try {
          result =
              await load(kind, link.id, pageToken: token).timeout(pageTimeout);
        } catch (_) {
          if (page == 0) rethrow;
          partial = true;
          break;
        }
        if (generation != _generation || isClosed) return;
        if (result == null) {
          if (page == 0) throw StateError('unavailable');
          partial = true;
          break;
        }
        if (page == 0) title = result.title.trim();
        for (final song in result.tracks) {
          final playable = song.isStream &&
              song.videoId?.trim().isNotEmpty == true &&
              song.title.trim().isNotEmpty;
          if (playable) songs.putIfAbsent(song.id, () => song);
        }
        emit(PlaylistImportState(
            status: PlaylistImportStatus.loading,
            link: link,
            title: title,
            found: songs.length));
        token = result.nextPageToken;
        if (token == null || token.isEmpty || songs.length >= maxSongs) break;
      }
    } catch (_) {
      if (generation != _generation || isClosed) return;
      emit(PlaylistImportState(
          status: PlaylistImportStatus.failed,
          link: link,
          error:
              'Couldn\'t load this ${kind == 'album' ? 'album' : 'playlist'}. '
              'Check that it is public or unlisted, then try again.'));
      return;
    }
    if (generation != _generation || isClosed) return;
    final list = songs.values.take(maxSongs).toList();
    if (list.isEmpty) {
      emit(PlaylistImportState(
          status: PlaylistImportStatus.failed,
          link: link,
          title: title,
          error: 'This ${kind == 'album' ? 'album' : 'playlist'} has no songs '
              'that can be played.'));
      return;
    }
    final name = create(
        title,
        list,
        PlaylistSource(
            kind: link.kind.name,
            id: link.id,
            url: link.url,
            importedAt: _clock().millisecondsSinceEpoch,
            total: list.length));
    emit(PlaylistImportState(
        status: PlaylistImportStatus.done,
        link: link,
        title: title,
        found: list.length,
        playlist: name,
        partial: partial));
  }

  /// Stops a running import; nothing is created.
  void cancel() {
    _generation++;
    if (!isClosed) emit(const PlaylistImportState());
  }

  /// Clears a finished or failed import so the dialog starts fresh.
  void reset() {
    if (!state.loading && !isClosed) emit(const PlaylistImportState());
  }
}
