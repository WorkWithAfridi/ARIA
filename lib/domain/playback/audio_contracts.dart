part of '../domain.dart';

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
    this.loudnessDb,
    this.sampleRate,
    this.bitDepth,
    this.localFile = false,
    this.providerId,
    this.providerLabel,
    this.matchScore,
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

  /// How much louder than YouTube's reference level the track is mastered,
  /// in dB (positive is louder). Null when the provider did not say.
  final double? loudnessDb;

  /// Hertz and bits per sample, when the source says (local files).
  final int? sampleRate, bitDepth;

  /// A file from the listener's own library, not a download or a stream.
  final bool localFile;

  /// The stream provider that found this source (docs/PROVIDERS.md), and its
  /// name for the stream readout. Null for downloads and local files.
  final String? providerId, providerLabel;

  /// How sure a catalog provider is that this is the same recording (0..1).
  /// Null when the provider plays the song by its own id.
  final double? matchScore;

  /// The same source, tagged with the provider that found it.
  AudioSourceCandidate withProvider(String id, String label,
          {double? matchScore}) =>
      AudioSourceCandidate(
          uri: uri,
          container: container,
          codec: codec,
          bitrate: bitrate,
          headers: headers,
          expiresAt: expiresAt,
          clientName: clientName,
          profileId: profileId,
          videoId: videoId,
          explicit: explicit,
          title: title,
          artist: artist,
          album: album,
          artworkUrl: artworkUrl,
          loudnessDb: loudnessDb,
          sampleRate: sampleRate,
          bitDepth: bitDepth,
          localFile: localFile,
          providerId: id,
          providerLabel: label,
          matchScore: matchScore ?? this.matchScore);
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
    this.outputUnavailable = false,
  });

  final int generation;
  final PlaybackStatus status;
  final Duration position;
  final Duration? duration;
  final String? error;

  /// [error] is about the device's audio output, not the stream: another
  /// source or provider would fail the same way, so none is tried and none
  /// is blamed.
  final bool outputUnavailable;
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

/// An engine with its own output volume. 0 is silent and 1 is full volume.
abstract interface class VolumeAudioEngine implements AudioEngine {
  double get volume;
  Stream<double> get volumes;
  Future<void> setVolume(double volume);
}

abstract interface class ExclusiveAudioEngine implements AudioEngine {
  Future<void> setExclusive(bool value);
}

class AudioEqualizerSettings {
  AudioEqualizerSettings(
      {required this.enabled,
      required Iterable<double> bands,
      this.preampDb = 0,
      this.autoHeadroom = false,
      this.mono = false,
      Iterable<EqFilter>? curve,
      Iterable<EqFilter> correction = const [],
      this.bassDb = 0,
      this.trebleDb = 0,
      this.stereo = const StereoSettings(),
      this.dsp = false})
      : bands = List.unmodifiable(bands),
        curve = curve == null ? null : List.unmodifiable(curve),
        correction = List.unmodifiable(correction);

  /// The user's curve as filters (graphic 15/31 or parametric). Null means the
  /// ten [bands] as one-octave peaks, the layout every engine has always had.
  final List<EqFilter>? curve;

  /// Headphone correction for the current output (AutoEQ), before the curve.
  final List<EqFilter> correction;

  /// Quick tone controls: shelves at 105 Hz and 8 kHz.
  final double bassDb, trebleDb;

  /// Balance, width and crossfeed. Mono stays in [mono] for old snapshots.
  final StereoSettings stereo;

  /// Ask the engine for ARIA's own DSP (Feature.dspEngine) instead of
  /// the platform effects. Engines without it ignore the flag.
  final bool dsp;

  List<EqFilter> get _toneFilters => [
        if (bassDb.abs() >= .05)
          EqFilter(type: EqFilterType.lowShelf, hz: 105, gainDb: bassDb, q: .7071),
        if (trebleDb.abs() >= .05)
          EqFilter(type: EqFilterType.highShelf, hz: 8000, gainDb: trebleDb, q: .7071),
      ];

  /// The user's curve, correction and tone, in processing order. Empty when
  /// the equalizer is off.
  List<EqFilter> get pipeline => !enabled
      ? const []
      : [
          ...correction.where((f) => f.audible),
          ...(curve ??
                  GraphicLayout.ten.filters(bands.length == frequencies.length
                      ? bands
                      : expandBands(bands)))
              .where((f) => f.audible),
          ..._toneFilters,
        ];

  /// Whether only the ten graphic bands are in use (the platform effects can
  /// play that exactly).
  bool get isLegacyCurve =>
      curve == null && correction.isEmpty && _toneFilters.isEmpty;

  /// Ten band gains for engines that only take the fixed layout: the bands
  /// themselves, or the full pipeline sampled at the band centres.
  List<double> get legacyBands => isLegacyCurve
      ? bands
      : GraphicLayout.ten.sample(pipeline, fit: false);

  /// Stereo settings with [mono] folded in.
  StereoSettings get stereoOut => stereo.copyWith(mono: mono);

  /// Band centres in Hz. Older snapshots stored five bands at
  /// [legacyFrequencies]; [expandBands] maps them onto these.
  static const frequencies = <double>[
    31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000
  ];
  static const legacyFrequencies = <double>[60, 230, 1000, 4000, 16000];
  static const maxPreampDb = 6.0;

  /// Gain at [hz], interpolated on a log-frequency scale between the bands.
  /// Works for either band layout.
  static double gainAt(List<double> bands, double hz) {
    if (bands.isEmpty) return 0;
    final centres =
        bands.length == legacyFrequencies.length ? legacyFrequencies : frequencies;
    if (bands.length != centres.length) return 0;
    if (hz <= centres.first) return bands.first;
    if (hz >= centres.last) return bands.last;
    for (var i = 1; i < centres.length; i++) {
      if (hz > centres[i]) continue;
      final t = (log(hz) - log(centres[i - 1])) /
          (log(centres[i]) - log(centres[i - 1]));
      return bands[i - 1] + (bands[i] - bands[i - 1]) * t;
    }
    return bands.last;
  }

  /// Ten bands from a legacy five-band curve, rounded to 0.5 dB.
  static List<double> expandBands(List<double> five) => [
        for (final hz in frequencies)
          (gainAt(five, hz) * 2).roundToDouble() / 2
      ];

  final bool enabled, autoHeadroom, mono;
  final List<double> bands;
  final double preampDb;
  /// Preamp after automatic headroom. Headroom follows the peak of the real
  /// response, so overlapping boosts cannot clip either.
  double get effectivePreampDb => !enabled
      ? 0
      : autoHeadroom
          ? min(preampDb,
              -max(bands.fold<double>(0, max), EqResponse.peakDb(pipeline)))
          : preampDb;
  double get volume => pow(10, effectivePreampDb / 20).toDouble().clamp(0, 1);
  /// What the engines receive. `bands` stays the ten-band layout older
  /// native code reads; `filters`, `stereo` and `dsp` feed the new DSP.
  Map<String, Object> toMap() => {
        'enabled': enabled,
        'bands': legacyBands,
        'preampDb': preampDb,
        'autoHeadroom': autoHeadroom,
        'mono': mono,
        'filters': [for (final f in pipeline) f.toMap()],
        'effectivePreampDb': effectivePreampDb,
        'stereo': stereoOut.toMap(),
        'dsp': dsp,
      };
  @override
  bool operator ==(Object other) =>
      other is AudioEqualizerSettings &&
      enabled == other.enabled &&
      preampDb == other.preampDb &&
      autoHeadroom == other.autoHeadroom &&
      mono == other.mono &&
      const ListEquality().equals(bands, other.bands) &&
      const ListEquality().equals(curve, other.curve) &&
      const ListEquality().equals(correction, other.correction) &&
      bassDb == other.bassDb &&
      trebleDb == other.trebleDb &&
      stereo == other.stereo &&
      dsp == other.dsp;
  @override
  int get hashCode => Object.hash(
      enabled,
      preampDb,
      autoHeadroom,
      mono,
      Object.hashAll(bands),
      curve == null ? null : Object.hashAll(curve!),
      Object.hashAll(correction),
      bassDb,
      trebleDb,
      stereo,
      dsp);
}

/// Where audio is currently going, for per-output EQ presets.
@immutable
class AudioOutputDevice {
  const AudioOutputDevice(this.kind, [this.name = '']);

  /// One of `speaker`, `wired`, `bluetooth`, `usb` or `other`.
  final String kind;
  final String name;

  /// Stable id for remembering a preset: Bluetooth and USB devices are told
  /// apart by name, other outputs by kind.
  String get key =>
      (kind == 'bluetooth' || kind == 'usb') && name.isNotEmpty
          ? '$kind:$name'
          : kind;

  String get label => switch (kind) {
        'speaker' => 'This device',
        'wired' => 'Wired headphones',
        'bluetooth' => name.isEmpty ? 'Bluetooth' : name,
        'usb' => name.isEmpty ? 'USB audio' : name,
        _ => name.isEmpty ? 'Audio output' : name,
      };

  @override
  bool operator ==(Object other) =>
      other is AudioOutputDevice && other.kind == kind && other.name == name;
  @override
  int get hashCode => Object.hash(kind, name);
}

/// An engine that reports the active audio output.
abstract interface class OutputAwareAudioEngine implements AudioEngine {
  Stream<AudioOutputDevice> get outputs;
}

/// One place audio can be sent to.
@immutable
class AudioDeviceChoice {
  const AudioDeviceChoice(this.id, this.label);

  /// `auto` follows the system default.
  final String id;
  final String label;

  static const auto = AudioDeviceChoice('auto', 'System default');

  /// Best-effort kind for per-output presets, read from the device name.
  AudioOutputDevice get output {
    if (id == 'auto') return const AudioOutputDevice('speaker');
    final text = label.toLowerCase();
    if (text.contains('bluetooth') || text.contains('buds') ||
        text.contains('airpods')) {
      return AudioOutputDevice('bluetooth', label);
    }
    if (text.contains('usb')) return AudioOutputDevice('usb', label);
    if (text.contains('headphone') || text.contains('headset') ||
        text.contains('earphone')) {
      return const AudioOutputDevice('wired');
    }
    if (text.contains('speaker')) return const AudioOutputDevice('speaker');
    return AudioOutputDevice('other', label);
  }

  @override
  bool operator ==(Object other) =>
      other is AudioDeviceChoice && other.id == id && other.label == label;
  @override
  int get hashCode => Object.hash(id, label);
}

/// An engine that lets the listener pick where audio goes (desktop).
abstract interface class AudioDeviceAudioEngine implements AudioEngine {
  /// Always starts with [AudioDeviceChoice.auto].
  List<AudioDeviceChoice> get audioDevices;
  String get selectedAudioDevice;

  /// Fires when devices appear or disappear or the selection changes.
  Stream<void> get audioDeviceChanges;

  /// Unknown ids fall back to `auto`.
  Future<void> selectAudioDevice(String id);
}

/// An engine that can show what is playing: a live spectrum of the
/// processed audio (docs/AUDIO.md A6).
abstract interface class SpectrumAudioEngine implements AudioEngine {
  /// Magnitudes in dBFS, log-spaced 20 Hz to 20 kHz, or null when nothing is
  /// playing. Calling it turns the tap on.
  Future<List<double>?> spectrum();

  /// Turns the tap off (the EQ screen closed).
  Future<void> stopSpectrum();
}

/// An engine that knows whether the current network is metered (mobile data),
/// for the Auto streaming quality.
abstract interface class NetworkAwareAudioEngine implements AudioEngine {
  Future<bool> isMetered();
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
/// Apple's AVPlayer does not decode it. With [preferOpus] (and WebM allowed)
/// Opus ranks first in high quality: it is the higher-fidelity stream.
List<AudioSourceCandidate> selectAudioSources(
  Iterable<AudioSourceCandidate> candidates, {
  bool allowWebm = true,
  bool highQuality = true,
  bool preferOpus = false,
}) {
  int rank(AudioSourceCandidate s) {
    final r = _rank(s);
    if (!preferOpus || !allowWebm || !highQuality) return r;
    return r == 1 ? -1 : r;
  }

  final usable = candidates.where((s) {
    if (s.uri.host.isEmpty) return false;
    if (_isMp4(s.container) && _isAac(s.codec)) return true;
    if (_isWebm(s.container) && _isOpus(s.codec)) return allowWebm;
    return false;
  }).toList()
    ..sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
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

/// A short, user-facing description of a stream: codec, bitrate and how it
/// is delivered, e.g. "Opus · 160 kbps · WebM · SABR". Missing parts are
/// left out rather than guessed.
String describeStream(AudioSourceCandidate source) {
  final codec = source.codec.toLowerCase();
  final format = AudioFormatInfo(
      codec: AudioFormatInfo.codecFor(codec),
      sampleRate: source.sampleRate,
      bitDepth: source.bitDepth);
  final parts = <String>[
    if (codec.contains('opus'))
      'Opus'
    else if (codec.startsWith('mp4a') || codec.contains('aac'))
      'AAC'
    else if (codec.contains('mp3') || codec.contains('mpeg'))
      'MP3'
    else if (codec.contains('flac'))
      'FLAC'
    else if (codec.isNotEmpty && codec != 'unknown')
      source.codec,
    if (format.resolution.isNotEmpty)
      format.resolution
    else if (source.bitrate > 0)
      '${(source.bitrate / 1000).round()} kbps',
    format.badge,
    switch (source.container.toLowerCase()) {
      'webm' => 'WebM',
      'mp4' || 'm4a' => 'MP4',
      'ogg' => 'Ogg',
      _ => '',
    },
    if (source.uri.scheme == 'aria-sabr')
      'SABR'
    else if (source.localFile)
      'On this device'
    else if (source.uri.scheme == 'file' || source.uri.scheme == 'content')
      'Downloaded',
    // The primary provider goes unnamed; any other says where it plays from.
    if (source.providerLabel != null && source.providerId != 'innertubex')
      source.providerLabel!,
  ];
  return parts.where((part) => part.isNotEmpty).join(' · ');
}

/// Turns any error into a short, log-safe reason. URLs, cookies and tokens
/// are never included.
String sanitizeError(Object error) {
  if (error is TimeoutException) return 'Playback timed out';
  if (error is PlaybackUnavailable) return error.message;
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

class PlaybackUnavailable implements Exception {
  const PlaybackUnavailable(this.message);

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
