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

  /// The total gain applied around the equalizer: the preamp, with
  /// automatic headroom. Tracks play at their own level (no normalization).
  static double gainDb(AudioEqualizerSettings s) =>
      s.enabled ? s.effectivePreampDb : 0.0;

  /// libmpv `volume` in percent for a user volume of [volume] (0 to 1).
  ///
  /// Without a limiter in the chain ([limiter] false, as with the stock
  /// libmpv) the gain never goes above 0 dB: mpv's software volume past 100%
  /// clips. Quiet tracks then stay quiet instead of distorting.
  static double outputVolume(
          AudioEqualizerSettings s, double volume,
          {bool limiter = false}) =>
      (volume.clamp(0.0, 1.0) *
              100 *
              pow(10, min(gainDb(s), limiter ? 6.0 : 0.0) / 20)
                  .toDouble())
          .clamp(0.0, volumeMaxPercent);

  /// The `af` value for [s]. Empty means no filtering.
  ///
  /// [filters] are the FFmpeg audio filters the bundled libmpv has
  /// ([LibmpvFilters.probe]). The stock media_kit build has only
  /// `equalizer`, so shelves and pass filters are then approximated by a
  /// fitted 1/3-octave peak curve, and crossfeed, width, balance and the
  /// limiter are left out. A fuller libmpv (docs/AUDIO.md A3) renders the
  /// pipeline exactly. Ten-band settings keep the original octave chain.
  static String build(AudioEqualizerSettings s,
      {Set<String> filters = const {'equalizer'}}) {
    if (!s.enabled) return '';
    final parts = <String>[];
    if (s.isLegacyCurve) {
      final count =
          min(s.bands.length, AudioEqualizerSettings.frequencies.length);
      for (var i = 0; i < count; i++) {
        final gain = s.bands[i];
        if (gain.abs() < _flat) continue;
        parts.add('equalizer=f=${_n(AudioEqualizerSettings.frequencies[i])}'
            ':t=o:w=1:g=${_n(gain)}');
      }
    } else {
      final pipeline = s.pipeline;
      final exact = pipeline.every((f) => filters.contains(_filterName(f.type)));
      final rendered = exact
          ? pipeline
          : [
              for (final f in GraphicLayout.thirtyOne.filters(
                  GraphicLayout.thirtyOne.sample(pipeline)))
                if (f.audible) f
            ];
      for (final f in rendered) {
        parts.add(_filter(f));
      }
    }
    final stereo = s.stereo;
    if (stereo.crossfeed >= .005 && filters.contains('crossfeed')) {
      parts.add('crossfeed=strength=${_n(stereo.crossfeed * .8)}');
    }
    if ((stereo.width - 1).abs() >= .005 && filters.contains('extrastereo')) {
      parts.add('extrastereo=m=${_n(stereo.width)}:c=0');
    }
    if (stereo.balance.abs() >= .005 && filters.contains('stereotools')) {
      parts.add('stereotools=balance_out=${_n(stereo.balance)}');
    }
    if (parts.isNotEmpty && filters.contains('alimiter')) {
      // -1 dBFS ceiling, 2 ms attack, no automatic makeup gain.
      parts.add('alimiter=limit=0.891:attack=2:release=60:level=disabled');
    }
    return parts.isEmpty ? '' : '@stillwave:lavfi=[${parts.join(',')}]';
  }

  /// Whether [build] renders [s] exactly with [filters] (no approximation,
  /// nothing left out).
  static bool exact(AudioEqualizerSettings s, Set<String> filters) {
    if (!s.enabled || s.isLegacyCurve && s.stereo.neutral) return true;
    final stereo = s.stereo;
    return s.pipeline.every((f) => filters.contains(_filterName(f.type))) &&
        (stereo.crossfeed < .005 || filters.contains('crossfeed')) &&
        ((stereo.width - 1).abs() < .005 || filters.contains('extrastereo')) &&
        (stereo.balance.abs() < .005 || filters.contains('stereotools'));
  }

  static String _filterName(EqFilterType type) => switch (type) {
        EqFilterType.peak => 'equalizer',
        EqFilterType.lowShelf => 'lowshelf',
        EqFilterType.highShelf => 'highshelf',
        EqFilterType.lowPass => 'lowpass',
        EqFilterType.highPass => 'highpass',
      };

  static String _filter(EqFilter f) {
    final base = '${_filterName(f.type)}=f=${_n(f.hz)}:t=q:w=${_n(f.q)}';
    return switch (f.type) {
      EqFilterType.lowPass || EqFilterType.highPass => base,
      _ => '$base:g=${_n(f.gainDb)}',
    };
  }

  /// libmpv `audio-channels` for [s].
  static String channels(AudioEqualizerSettings s) =>
      s.mono ? 'mono' : 'auto-safe';

  /// Whether anything is being processed.
  static bool isActive(AudioEqualizerSettings s,
          {Set<String> filters = const {'equalizer'}}) =>
      build(s, filters: filters).isNotEmpty ||
      gainDb(s).abs() >= _flat ||
      s.mono;

  static String _n(double v) {
    final text = v.toStringAsFixed(2);
    return text.contains('.')
        ? text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
        : text;
  }
}

/// Finds which FFmpeg audio filters a libmpv build contains, by looking for
/// their registered names in the library file. Cheap (one read at start-up)
/// and needs no playback. Shared by Windows and, later, macOS.
class LibmpvFilters {
  const LibmpvFilters._();

  static const wanted = [
    'equalizer',
    'lowshelf',
    'highshelf',
    'lowpass',
    'highpass',
    'alimiter',
    'crossfeed',
    'extrastereo',
    'stereotools',
  ];

  /// Filters found in [bytes] (the library file).
  static Set<String> scan(List<int> bytes) {
    final text = latin1.decode(bytes, allowInvalid: true);
    return {
      for (final name in wanted)
        if (RegExp('\\x00$name\\x00').hasMatch(text) ||
            RegExp('[^a-z_]$name[^a-z_]').hasMatch(text))
          name
    };
  }

  static Set<String>? _cached;

  /// Probes the libmpv (or, in a macOS bundle, libavfilter) of the running app. Falls back to the
  /// stock set when the file cannot be read.
  static Future<Set<String>> probe() async {
    final cached = _cached;
    if (cached != null) return cached;
    var found = const {'equalizer'};
    try {
      final dir = io.File(io.Platform.resolvedExecutable).parent.path;
      final sep = io.Platform.pathSeparator;
      for (final name in [
        'libmpv-2.dll',
        // macOS app bundle: the FFmpeg filters live in libavfilter.
        '..${sep}Frameworks${sep}Avfilter.framework${sep}Avfilter',
        // iOS app bundle: Frameworks sits next to the executable.
        'Frameworks${sep}Avfilter.framework${sep}Avfilter',
        'libmpv.2.dylib',
        'libmpv.so.2',
      ]) {
        final file = io.File('$dir$sep$name');
        if (await file.exists()) {
          found = {'equalizer', ...scan(await file.readAsBytes())};
          break;
        }
      }
    } catch (_) {}
    return _cached = found;
  }
}
