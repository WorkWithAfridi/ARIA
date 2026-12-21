part of '../../app/app.dart';

/// Builds the libmpv settings for the equalizer, preamp, loudness
/// normalization and mono downmix.
///
/// The bundled audio-only libmpv ships a minimal FFmpeg that has the
/// `equalizer` filter but not `volume`, `pan` or a limiter (checked with a
/// probe on Windows). So the ten bands are one `lavfi` graph in `af`, the
/// total gain goes through mpv's own `volume` property ([outputVolume]), and
/// mono uses `audio-channels`. Pure and platform-free, so it is unit-tested
/// without libmpv.
class AfChain {
  const AfChain._();

  /// Gain below which a band is treated as flat.
  static const _flat = 0.05;

  /// Highest software volume libmpv is told to allow, in percent. The
  /// largest boost is +6 dB (x2).
  static const volumeMaxPercent = 200.0;

  /// The total gain applied around the equalizer: preamp (with automatic
  /// headroom) plus the track's loudness normalization.
  static double gainDb(AudioEqualizerSettings s, double? loudnessDb) {
    final preamp = s.enabled ? s.effectivePreampDb : 0.0;
    final normalize = s.normalize
        ? AudioEqualizerSettings.normalizationGainDb(loudnessDb)
        : 0.0;
    return preamp + normalize;
  }

  /// libmpv `volume` in percent for a user volume of [volume] (0 to 1).
  static double outputVolume(
          AudioEqualizerSettings s, double? loudnessDb, double volume) =>
      (volume.clamp(0.0, 1.0) *
              100 *
              pow(10, gainDb(s, loudnessDb) / 20).toDouble())
          .clamp(0.0, volumeMaxPercent);

  /// The `af` value for the band filters of [s]. Empty means no filtering.
  static String build(AudioEqualizerSettings s) {
    if (!s.enabled) return '';
    final filters = <String>[];
    final count =
        min(s.bands.length, AudioEqualizerSettings.frequencies.length);
    for (var i = 0; i < count; i++) {
      final gain = s.bands[i];
      if (gain.abs() < _flat) continue;
      filters.add('equalizer=f=${_n(AudioEqualizerSettings.frequencies[i])}'
          ':t=o:w=1:g=${_n(gain)}');
    }
    return filters.isEmpty ? '' : '@stillwave:lavfi=[${filters.join(',')}]';
  }

  /// libmpv `audio-channels` for [s].
  static String channels(AudioEqualizerSettings s) =>
      s.mono ? 'mono' : 'auto-safe';

  /// Whether anything is being processed.
  static bool isActive(AudioEqualizerSettings s, double? loudnessDb) =>
      build(s).isNotEmpty || gainDb(s, loudnessDb).abs() >= _flat || s.mono;

  static String _n(double v) {
    final text = v.toStringAsFixed(2);
    return text.contains('.')
        ? text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
        : text;
  }
}
