part of '../../app/app.dart';

/// How a download is saved. [original] keeps the streamed Opus or AAC and
/// only rewrites the container with tags; [mp3] re-encodes.
enum DownloadFormat { original, mp3 }

@immutable
class DownloadsState {
  DownloadsState(
      {Set<String>? completed,
      Map<String, double>? progress,
      Map<String, String>? files,
      Map<String, String>? errors,
      Map<String, String>? stages,
      this.format = DownloadFormat.original})
      : completed = Set.unmodifiable(completed ?? const {}),
        progress = Map.unmodifiable(progress ?? const {}),
        files = Map.unmodifiable(files ?? const {}),
        errors = Map.unmodifiable(errors ?? const {}),
        stages = Map.unmodifiable(stages ?? const {});
  final Set<String> completed;
  final Map<String, double> progress;
  final Map<String, String> files, errors, stages;
  final DownloadFormat format;
  DownloadsState copyWith(
          {Set<String>? completed,
          Map<String, double>? progress,
          Map<String, String>? files,
          Map<String, String>? errors,
          Map<String, String>? stages,
          DownloadFormat? format}) =>
      DownloadsState(
          format: format ?? this.format,
          completed: completed ?? this.completed,
          progress: progress ?? this.progress,
          files: files ?? this.files,
          errors: errors ?? this.errors,
          stages: stages ?? this.stages);
}

class DownloadsViewModel extends Cubit<DownloadsState> {
  DownloadsViewModel() : super(DownloadsState()) {
    _channel.onProgress((data) {
      if (isClosed) return;
      final id = data['id'] as String;
      if (state.progress.containsKey(id)) {
        emit(state.copyWith(stages: {
          ...state.stages,
          id: data['stage'] as String? ?? 'downloading'
        }, progress: {
          ...state.progress,
          id: (data['progress'] as num).toDouble().clamp(0, .99)
        }));
      }
    });
  }
  static DownloadsChannel? _platform;

  /// The channel that saves files: Android's native service, or Dart file
  /// I/O with ffmpeg on desktop.
  static DownloadsChannel get _channel => _platform ??=
      Features.current.has(Feature.desktopDownloads)
          ? DesktopDownloads()
          : const MethodChannelDownloads();

  /// Replaces the channel; tests only.
  static void debugUseChannel(DownloadsChannel? channel) => _platform = channel;

  /// The format sent to the platform. Without `originalDownloads` every
  /// download is the original MP3 at 192 kbps.
  DownloadFormat get format => Features.current.has(Feature.originalDownloads)
      ? state.format
      : DownloadFormat.mp3;

  void setFormat(DownloadFormat value) => emit(state.copyWith(format: value));

  Map<String, Object> get persisted => {'downloadFormat': state.format.name};

  Future<void> _queue = Future.value();
  final _cancelled = <String>{};
  Future<void> toggle(Song song,
      [PlaybackResolver? resolver, bool wifiOnly = false]) async {
    if (isClosed) return;
    if (state.progress.containsKey(song.id)) {
      _cancelled.add(song.id);
      await _channel.invokeMethod<void>('cancel', {'id': song.id});
      return;
    }
    if (state.files.containsKey(song.id)) {
      final removed = await _channel
          .invokeMethod<bool>('delete', {'uri': state.files[song.id]});
      if (removed == true ||
          await _channel.invokeMethod<bool>(
                  'exists', {'uri': state.files[song.id]}) !=
              true)
        emit(state.copyWith(
            files: {...state.files}..remove(song.id),
            completed: {...state.completed}..remove(song.id)));
      return;
    }
    if (!Features.current.has(Feature.downloads) || resolver == null) {
      emit(state.copyWith(errors: {
        ...state.errors,
        song.id: 'Downloads are supported on Android.'
      }));
      return;
    }
    _cancelled.remove(song.id);
    emit(state.copyWith(
        progress: {...state.progress, song.id: 0},
        errors: {...state.errors}..remove(song.id)));
    try {
      final previous = _queue;
      final gate = Completer<void>();
      _queue = gate.future;
      await previous;
      try {
        if (_cancelled.contains(song.id)) return;
        var sources = await resolver.resolve(song);
        var direct = sources
            .where((source) =>
                source.uri.scheme == 'https' ||
                source.uri.scheme == 'aria-sabr')
            .toList();
        if (direct.isEmpty &&
            resolver is YoutubeMusicRepository &&
            song.videoId != null) {
          sources = await resolver._resolveVideo(song.videoId!, {});
          direct = sources
              .where((source) =>
                  source.uri.scheme == 'https' ||
                  source.uri.scheme == 'aria-sabr')
              .toList();
        }
        if (_cancelled.contains(song.id)) return;
        if (direct.isEmpty)
          throw StateError(
              'No downloadable audio source is available. Try again later.');
        final source = direct.first;
        final uri = await _channel.invokeMethod<String>('download', {
          'id': song.id,
          'url': source.uri.toString(),
          'headers': source.headers,
          'title': song.title,
          'artist': song.artist,
          'album': song.album,
          'container': source.container,
          'duration': song.duration,
          'wifiOnly': wifiOnly,
          'format': format.name,
          'mp3Bitrate': Features.current.has(Feature.originalDownloads)
              ? '320k'
              : '192k',
        });
        if (uri != null)
          emit(state.copyWith(
              files: {...state.files, song.id: uri},
              completed: {...state.completed, song.id}));
      } finally {
        gate.complete();
      }
    } catch (error) {
      if (!_cancelled.contains(song.id))
        emit(state.copyWith(errors: {
          ...state.errors,
          song.id: error is PlatformException
              ? error.message ?? 'Download failed. Tap to retry.'
              : 'Download failed. Tap to retry.'
        }));
    } finally {
      _cancelled.remove(song.id);
      if (!isClosed)
        emit(state.copyWith(
            progress: {...state.progress}..remove(song.id),
            stages: {...state.stages}..remove(song.id)));
    }
  }

  @override
  Future<void> close() async {
    for (final id in state.progress.keys) {
      _cancelled.add(id);
      await _channel.invokeMethod<void>('cancel', {'id': id});
    }
    await _queue;
    return super.close();
  }

  /// Size in bytes of each downloaded file, by song id. Empty when the
  /// platform cannot report it.
  Future<Map<String, int>> fileSizes() async {
    final sizes = <String, int>{};
    for (final entry in state.files.entries) {
      try {
        final size = await _channel.invokeMethod<int>('size', {'uri': entry.value});
        if (size != null && size > 0) sizes[entry.key] = size;
      } catch (_) {
        return sizes;
      }
    }
    return sizes;
  }

  void forget(String id) => emit(state.copyWith(
      files: {...state.files}..remove(id),
      completed: {...state.completed}..remove(id)));

  Future<void> restore(Map<String, dynamic> data) async {
    final stored = Map<String, String>.from(data['downloadFiles'] ?? {});
    final files = <String, String>{};
    for (final entry in stored.entries) {
      if (await _channel.invokeMethod<bool>('exists', {'uri': entry.value}) ==
          true) files[entry.key] = entry.value;
    }
    final format = DownloadFormat.values
        .where((value) => value.name == data['downloadFormat'])
        .firstOrNull;
    emit(state.copyWith(
        files: files, completed: files.keys.toSet(), format: format));
  }
}

typedef DownloadsCubit = DownloadsViewModel;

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
  final DownloadsViewModel downloads;
  @override
  Future<List<AudioSourceCandidate>> resolveFresh(
      Song song, List<AudioSourceCandidate> failedSources) async {
    if (song.isLocal || downloads.state.files.containsKey(song.id) || offline())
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
        downloads.state.files.containsKey(song.id) ||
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
    final file = downloads.state.files[song.id];
    if (file != null) {
      if (await DownloadsViewModel._channel
              .invokeMethod<bool>('exists', {'uri': file}) ==
          true) {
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
      downloads.forget(song.id);
    }
    if (offline())
      throw StateError(
          'This file is no longer on your device. Download it again when online.');
    return remote.resolve(song);
  }
}
