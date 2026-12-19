part of '../../app/app.dart';

/// A transient, playable audio source candidate resolved at play time.
class AudioSourceCandidate {
  const AudioSourceCandidate({
    required this.uri,
    required this.container,
    required this.codec,
    required this.bitrate,
    this.headers = const {},
    this.expiresAt,
    this.clientName,
    this.profileId,
    this.videoId,
    this.explicit,
    this.title,
    this.artist,
    this.album,
    this.artworkUrl,
  });

  final Uri uri;
  final String container;
  final String codec;

  /// Bits per second, as reported by the manifest.
  final int bitrate;
  final Map<String, String> headers;
  final DateTime? expiresAt;
  final String? clientName, profileId;
  final String? videoId;
  final bool? explicit;
  final String? title, artist, album, artworkUrl;
}

enum PlaybackStatus { idle, loading, buffering, playing, paused, ended, error }

/// Player events translated into app-owned state.
class PlaybackSnapshot {
  const PlaybackSnapshot({
    required this.generation,
    required this.status,
    this.position = Duration.zero,
    this.duration,
    this.error,
  });

  final int generation;
  final PlaybackStatus status;
  final Duration position;
  final Duration? duration;
  final String? error;
}

abstract interface class PlaybackResolver {
  Future<List<AudioSourceCandidate>> resolve(Song track);
}

abstract interface class RefreshablePlaybackResolver
    implements PlaybackResolver {
  Future<List<AudioSourceCandidate>> resolveFresh(
      Song track, List<AudioSourceCandidate> failedSources);
}

abstract interface class AudioEngine {
  Stream<PlaybackSnapshot> get snapshots;

  /// Loads the first playable candidate and starts playback.
  ///
  /// [generation] tags every emitted snapshot so stale requests can be ignored.
  Future<void> play(
    List<AudioSourceCandidate> sources, {
    required int generation,
  });

  Future<void> pause();
  Future<void> resume();
  Future<void> stop();

  Future<void> seek(Duration position);
  Future<void> dispose();
}

enum EqualizerProcessingStatus { idle, active, bypassed, unavailable }

class AudioEqualizerSettings {
  AudioEqualizerSettings(
      {required this.enabled,
      required Iterable<double> bands,
      this.preampDb = 0,
      this.autoHeadroom = true})
      : bands = List.unmodifiable(bands);
  final bool enabled, autoHeadroom;
  final List<double> bands;
  final double preampDb;
  double get effectivePreampDb => !enabled
      ? 0
      : autoHeadroom
          ? min(preampDb, -bands.fold<double>(0, max))
          : preampDb;
  double get volume => pow(10, effectivePreampDb / 20).toDouble().clamp(0, 1);
  Map<String, Object> toMap() => {
        'enabled': enabled,
        'bands': bands,
        'preampDb': preampDb,
        'autoHeadroom': autoHeadroom
      };
  @override
  bool operator ==(Object other) =>
      other is AudioEqualizerSettings &&
      enabled == other.enabled &&
      preampDb == other.preampDb &&
      autoHeadroom == other.autoHeadroom &&
      listEquals(bands, other.bands);
  @override
  int get hashCode =>
      Object.hash(enabled, preampDb, autoHeadroom, Object.hashAll(bands));
}

abstract interface class EqualizerAudioEngine implements AudioEngine {
  bool get supportsEqualizer;
  Stream<EqualizerProcessingStatus> get equalizerStatuses;
  void updateEqualizer(AudioEqualizerSettings settings);
}

/// An engine that can hold the next track and start it by itself when the
/// current one ends, so there is no silent gap between songs.
abstract interface class GaplessAudioEngine implements AudioEngine {
  /// Queues [source] to play after the current item. [generation] tags its
  /// snapshots once it starts. Replaces any earlier queued item.
  Future<void> enqueueNext(AudioSourceCandidate source,
      {required int generation});

  /// Drops the queued item, if any.
  Future<void> clearNext();

  /// Generations of queued items the engine started on its own.
  Stream<int> get autoTransitions;
}

abstract interface class PositionedAudioEngine implements AudioEngine {
  Future<void> playAt(
    List<AudioSourceCandidate> sources, {
    required int generation,
    required Duration position,
  });
}

bool _isAac(String codec) {
  final c = codec.toLowerCase();
  return c.contains('mp4a') || c.contains('aac');
}

bool _isOpus(String codec) => codec.toLowerCase().contains('opus');

bool _isMp4(String container) {
  final c = container.toLowerCase();
  return c == 'mp4' || c == 'm4a';
}

bool _isWebm(String container) => container.toLowerCase() == 'webm';

/// Compatibility rank: AAC in MP4 first (works on Android, Linux and iOS),
/// then Opus in WebM (Android/Linux only), then anything else we can attempt.
int _rank(AudioSourceCandidate s) {
  if (_isMp4(s.container) && _isAac(s.codec)) return 0;
  if (_isWebm(s.container) && _isOpus(s.codec)) return 1;
  if (_isAac(s.codec)) return 2;
  return 3;
}

/// Filters and orders real manifest entries for a progressive URL player.
///
/// Signed URLs are never modified except for a harmless fragment that lets
/// just_audio/AVPlayer detect the container type. WebM/Opus is opt-in because
/// Apple's AVPlayer does not decode it.
List<AudioSourceCandidate> selectAudioSources(
  Iterable<AudioSourceCandidate> candidates, {
  bool allowWebm = true,
  bool highQuality = true,
}) {
  final usable = candidates.where((s) {
    if (s.uri.host.isEmpty) return false;
    if (_isMp4(s.container) && _isAac(s.codec)) return true;
    if (_isWebm(s.container) && _isOpus(s.codec)) return allowWebm;
    return false;
  }).toList()
    ..sort((a, b) {
      final byRank = _rank(a).compareTo(_rank(b));
      if (byRank != 0) return byRank;
      return highQuality
          ? b.bitrate.compareTo(a.bitrate)
          : a.bitrate.compareTo(b.bitrate);
    });

  return usable.map((s) {
    final extension = _isMp4(s.container) ? '.m4a' : '.webm';
    return AudioSourceCandidate(
      uri: s.uri.replace(fragment: extension),
      container: s.container,
      codec: s.codec,
      bitrate: s.bitrate,
      headers: s.headers,
      expiresAt: s.expiresAt,
      clientName: s.clientName,
      profileId: s.profileId,
      videoId: s.videoId,
      explicit: s.explicit,
      title: s.title,
      artist: s.artist,
      album: s.album,
      artworkUrl: s.artworkUrl,
    );
  }).toList();
}

/// Turns any error into a short, log-safe reason. URLs, cookies and tokens
/// are never included.
String sanitizeError(Object error) {
  if (error is TimeoutException) return 'Playback timed out';
  if (error is _PlaybackUnavailable) return error.message;
  if (error is ArgumentError) {
    return 'Invalid argument (${error.name ?? 'value'})';
  }
  if (error is StateError) {
    return 'Audio source unavailable';
  }
  final text = error.toString();
  // PlayerException.toString() can contain upstream diagnostic text. Keep only
  // the type and, for player errors, the numeric code added by the caller.
  final match = RegExp(r'code[: ]+(\d+)').firstMatch(text);
  if (match != null) {
    return '${error.runtimeType} code ${match.group(1)}';
  }
  return error.runtimeType.toString();
}

class _PlaybackUnavailable implements Exception {
  const _PlaybackUnavailable(this.message);

  final String message;
}

enum RemoteTransportCommand { next, previous }

abstract interface class RemoteTransportAudioEngine implements AudioEngine {
  Stream<RemoteTransportCommand> get remoteCommands;
  void updateTransport({required bool canNext, required bool canPrevious});
}

/// Stops the old source while retaining a background session during resolution.
abstract interface class TransitionAudioEngine implements AudioEngine {
  Future<void> beginTransition();
}
