import '../contracts/downloads_gateway.dart';
import '../../domain/domain.dart';

class LocalPlaybackResolver
    implements
        RefreshablePlaybackResolver,
        BackgroundPlaybackResolver,
        PlaybackOutcomeListener,
        SourceStatusReporter {
  LocalPlaybackResolver(this.remote, this.downloads, this.offline,
      {this.localTags});

  /// Reads a local file's tags: ReplayGain and missing format fields.
  final Future<AudioTags?> Function(Song song)? localTags;
  final bool Function() offline;
  final PlaybackResolver remote;
  final DownloadedTracks downloads;
  @override
  Future<List<AudioSourceCandidate>> resolveFresh(
      Song song, List<AudioSourceCandidate> failedSources) async {
    if (song.isLocal || downloads.hasFile(song.id) || offline())
      return resolve(song);
    final provider = remote;
    return provider is RefreshablePlaybackResolver
        ? provider.resolveFresh(song, failedSources)
        : provider.resolve(song);
  }

  PlaybackOutcomeListener? get _outcomes {
    final provider = remote;
    return provider is PlaybackOutcomeListener
        ? provider as PlaybackOutcomeListener
        : null;
  }

  @override
  Future<List<AudioSourceCandidate>> resolveInBackground(Song song) {
    final provider = remote;
    if (song.isLocal ||
        downloads.hasFile(song.id) ||
        offline() ||
        provider is! BackgroundPlaybackResolver) {
      return resolve(song);
    }
    return provider.resolveInBackground(song);
  }

  @override
  void playbackSucceeded(Song song, AudioSourceCandidate source) =>
      _outcomes?.playbackSucceeded(song, source);

  @override
  void playbackFailed(Song song, AudioSourceCandidate source, String reason) =>
      _outcomes?.playbackFailed(song, source, reason);

  @override
  int get playbackRetries => _outcomes?.playbackRetries ?? 1;

  @override
  set onStatus(void Function(Song song, String note)? callback) {
    final provider = remote;
    if (provider is SourceStatusReporter) {
      (provider as SourceStatusReporter).onStatus = callback;
    }
  }

  /// A file from the listener's library plays from its MediaStore URI,
  /// the route downloads take (docs/AUDIO_HIFI.md H4a).
  static AudioSourceCandidate localSource(Song song, [AudioTags? tags]) {
    final format = song.format ?? const AudioFormatInfo();
    final codec = format.codec.isNotEmpty ? format.codec : tags?.codec ?? '';
    return AudioSourceCandidate(
        uri: Uri.parse(song.localUri!),
        container: '',
        codec: codec,
        bitrate: format.bitrate ?? tags?.bitrate ?? 0,
        sampleRate: format.sampleRate ?? tags?.sampleRate,
        bitDepth: format.bitDepth ?? tags?.bitDepth,
        loudnessDb: tags?.loudnessDb,
        localFile: true,
        title: song.title,
        artist: song.artist,
        album: song.album,
        artworkUrl: song.artworkUrl);
  }

  @override
  Future<List<AudioSourceCandidate>> resolve(Song song) async {
    if (song.isLocal) {
      final read = localTags;
      return [localSource(song, read == null ? null : await read(song))];
    }
    final file =
        downloads.hasFile(song.id) ? await downloads.findFile(song.id) : null;
    if (file != null) {
      return [
        AudioSourceCandidate(
            uri: Uri.parse(file),
            container: '',
            codec: '',
            bitrate: 0,
            title: song.title,
            artist: song.artist,
            album: song.album,
            artworkUrl: song.artworkUrl)
      ];
    }
    if (offline())
      throw StateError(
          'This file is no longer on your device. Download it again when online.');
    return remote.resolve(song);
  }
}
