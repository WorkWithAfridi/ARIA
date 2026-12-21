part of '../../app/app.dart';

/// Filter shapes the pipeline understands. Every engine renders the same
/// shapes (RBJ "Audio EQ Cookbook" biquads), so a curve sounds the same on
/// Android, Windows and, later, macOS. See docs/AUDIO.md.
enum EqFilterType { peak, lowShelf, highShelf, lowPass, highPass }

/// One biquad in the processing chain.
@immutable
class EqFilter {
  const EqFilter(
      {required this.type,
      required this.hz,
      this.gainDb = 0,
      this.q = defaultQ,
      this.enabled = true});

  /// Q of a one-octave peak (the graphic EQ's band width).
  static const defaultQ = 1.4142;
  static const minHz = 20.0, maxHz = 20000.0;
  static const minQ = 0.1, maxQ = 12.0;
  static const maxGainDb = 12.0;

  final EqFilterType type;
  final double hz, gainDb, q;
  final bool enabled;

  /// Pass filters ignore gain; a flat peak or shelf does nothing.
  bool get audible =>
      enabled &&
      (type == EqFilterType.lowPass ||
          type == EqFilterType.highPass ||
          gainDb.abs() >= 0.05);

  EqFilter copyWith(
          {EqFilterType? type,
          double? hz,
          double? gainDb,
          double? q,
          bool? enabled}) =>
      EqFilter(
          type: type ?? this.type,
          hz: (hz ?? this.hz).clamp(minHz, maxHz).toDouble(),
          gainDb: (gainDb ?? this.gainDb).clamp(-maxGainDb, maxGainDb).toDouble(),
          q: (q ?? this.q).clamp(minQ, maxQ).toDouble(),
          enabled: enabled ?? this.enabled);

  Map<String, Object> toMap() => {
        'type': type.name,
        'hz': hz,
        'gainDb': gainDb,
        'q': q,
        if (!enabled) 'enabled': false,
      };

  /// Null for anything malformed; values are clamped to the safe ranges.
  static EqFilter? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final type = EqFilterType.values
        .where((t) => t.name == raw['type'])
        .firstOrNull;
    final hz = raw['hz'], gain = raw['gainDb'] ?? 0, q = raw['q'] ?? defaultQ;
    if (type == null || hz is! num || gain is! num || q is! num) return null;
    if (!hz.isFinite || !gain.isFinite || !q.isFinite) return null;
    return const EqFilter(type: EqFilterType.peak, hz: 1000).copyWith(
        type: type,
        hz: hz.toDouble(),
        gainDb: gain.toDouble(),
        q: q.toDouble(),
        enabled: raw['enabled'] != false);
  }

  @override
  bool operator ==(Object other) =>
      other is EqFilter &&
      other.type == type &&
      other.hz == hz &&
      other.gainDb == gainDb &&
      other.q == q &&
      other.enabled == enabled;
  @override
  int get hashCode => Object.hash(type, hz, gainDb, q, enabled);
}

/// The true magnitude response of a filter chain, from the RBJ formulas the
/// engines use. The EQ screen draws it, automatic headroom reads its peak,
/// and the engine parity tests compare against it.
class EqResponse {
  const EqResponse._();

  /// Engines run at the stream's rate; Opus is always 48 kHz.
  static const sampleRate = 48000.0;

  /// Gain of [filters] at [hz], in dB.
  static double magnitudeDb(Iterable<EqFilter> filters, double hz,
      {double sampleRate = sampleRate}) {
    var total = 0.0;
    for (final f in filters) {
      if (f.audible) total += _filterDb(f, hz, sampleRate);
    }
    return total;
  }

  /// Log-spaced points from 20 Hz to 20 kHz.
  static List<double> grid([int count = 160]) => [
        for (var i = 0; i < count; i++)
          20 * pow(1000, i / (count - 1)).toDouble()
      ];

  /// Highest gain anywhere in the audible range.
  static double peakDb(Iterable<EqFilter> filters) {
    final list = filters.where((f) => f.audible).toList();
    if (list.isEmpty) return 0;
    var peak = double.negativeInfinity;
    for (final hz in grid(240)) {
      peak = max(peak, magnitudeDb(list, hz));
    }
    return peak;
  }

  /// Normalised biquad coefficients `[b0, b1, b2, a1, a2]` for [f].
  static List<double> coefficients(EqFilter f, double sampleRate) {
    final w0 = 2 * pi * min(f.hz, sampleRate * .49) / sampleRate;
    final cosW = cos(w0), sinW = sin(w0);
    final alpha = sinW / (2 * f.q);
    final a = pow(10, f.gainDb / 40).toDouble();
    late double b0, b1, b2, a0, a1, a2;
    switch (f.type) {
      case EqFilterType.peak:
        b0 = 1 + alpha * a;
        b1 = -2 * cosW;
        b2 = 1 - alpha * a;
        a0 = 1 + alpha / a;
        a1 = -2 * cosW;
        a2 = 1 - alpha / a;
      case EqFilterType.lowShelf:
        final s = 2 * sqrt(a) * alpha;
        b0 = a * ((a + 1) - (a - 1) * cosW + s);
        b1 = 2 * a * ((a - 1) - (a + 1) * cosW);
        b2 = a * ((a + 1) - (a - 1) * cosW - s);
        a0 = (a + 1) + (a - 1) * cosW + s;
        a1 = -2 * ((a - 1) + (a + 1) * cosW);
        a2 = (a + 1) + (a - 1) * cosW - s;
      case EqFilterType.highShelf:
        final s = 2 * sqrt(a) * alpha;
        b0 = a * ((a + 1) + (a - 1) * cosW + s);
        b1 = -2 * a * ((a - 1) + (a + 1) * cosW);
        b2 = a * ((a + 1) + (a - 1) * cosW - s);
        a0 = (a + 1) - (a - 1) * cosW + s;
        a1 = 2 * ((a - 1) - (a + 1) * cosW);
        a2 = (a + 1) - (a - 1) * cosW - s;
      case EqFilterType.lowPass:
        b0 = (1 - cosW) / 2;
        b1 = 1 - cosW;
        b2 = (1 - cosW) / 2;
        a0 = 1 + alpha;
        a1 = -2 * cosW;
        a2 = 1 - alpha;
      case EqFilterType.highPass:
        b0 = (1 + cosW) / 2;
        b1 = -(1 + cosW);
        b2 = (1 + cosW) / 2;
        a0 = 1 + alpha;
        a1 = -2 * cosW;
        a2 = 1 - alpha;
    }
    return [b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0];
  }

  static double _filterDb(EqFilter f, double hz, double sampleRate) {
    final c = coefficients(f, sampleRate);
    final w = 2 * pi * hz / sampleRate;
    // |H(e^jw)|^2 with z = e^jw.
    final cw = cos(w), c2w = cos(2 * w), sw = sin(w), s2w = sin(2 * w);
    final nr = c[0] + c[1] * cw + c[2] * c2w;
    final ni = -(c[1] * sw + c[2] * s2w);
    final dr = 1 + c[3] * cw + c[4] * c2w;
    final di = -(c[3] * sw + c[4] * s2w);
    final mag2 = (nr * nr + ni * ni) / max(1e-30, dr * dr + di * di);
    return 10 * log(max(mag2, 1e-30)) / ln10;
  }
}

/// The Equalizer APO / AutoEQ text format:
///
/// ```
/// Preamp: -6.2 dB
/// Filter 1: ON PK Fc 105 Hz Gain 3.2 dB Q 0.70
/// Filter 2: ON LSC Fc 105 Hz Gain 5.5 dB Q 0.71
/// ```
class ParametricEqText {
  const ParametricEqText._();

  static const _codes = {
    'PK': EqFilterType.peak,
    'PEQ': EqFilterType.peak,
    'LS': EqFilterType.lowShelf,
    'LSC': EqFilterType.lowShelf,
    'HS': EqFilterType.highShelf,
    'HSC': EqFilterType.highShelf,
    'LP': EqFilterType.lowPass,
    'LPQ': EqFilterType.lowPass,
    'HP': EqFilterType.highPass,
    'HPQ': EqFilterType.highPass,
  };

  static String _code(EqFilterType type) => switch (type) {
        EqFilterType.peak => 'PK',
        EqFilterType.lowShelf => 'LSC',
        EqFilterType.highShelf => 'HSC',
        EqFilterType.lowPass => 'LPQ',
        EqFilterType.highPass => 'HPQ',
      };

  /// Filters and preamp from [text]. Unknown lines are skipped; returns null
  /// when nothing usable was found.
  static ({List<EqFilter> filters, double preampDb})? parse(String text,
      {int maxFilters = 32}) {
    final filters = <EqFilter>[];
    var preamp = 0.0;
    final preampLine =
        RegExp(r'^\s*Preamp\s*:\s*(-?[\d.]+)\s*dB', caseSensitive: false);
    final filterLine = RegExp(
        r'^\s*Filter\s*\d*\s*:\s*(ON|OFF)\s+([A-Z]+)\s+Fc\s+([\d.]+)\s*Hz'
        r'(?:\s+Gain\s+(-?[\d.]+)\s*dB)?(?:\s+Q\s+([\d.]+))?',
        caseSensitive: false);
    for (final line in const LineSplitter().convert(text)) {
      final p = preampLine.firstMatch(line);
      if (p != null) {
        preamp = double.tryParse(p.group(1)!) ?? 0;
        continue;
      }
      final m = filterLine.firstMatch(line);
      if (m == null || filters.length >= maxFilters) continue;
      final type = _codes[m.group(2)!.toUpperCase()];
      final hz = double.tryParse(m.group(3)!);
      if (type == null || hz == null) continue;
      filters.add(const EqFilter(type: EqFilterType.peak, hz: 1000).copyWith(
          type: type,
          hz: hz,
          gainDb: double.tryParse(m.group(4) ?? '') ?? 0,
          q: double.tryParse(m.group(5) ?? '') ??
              (type == EqFilterType.peak ? EqFilter.defaultQ : .7071),
          enabled: m.group(1)!.toUpperCase() == 'ON'));
    }
    if (filters.isEmpty) return null;
    return (filters: filters, preampDb: preamp.clamp(-24.0, 12.0).toDouble());
  }

  static String format(List<EqFilter> filters, {double preampDb = 0}) {
    String n(double v, int digits) => v.toStringAsFixed(digits);
    return [
      'Preamp: ${n(preampDb, 1)} dB',
      for (final (i, f) in filters.indexed)
        'Filter ${i + 1}: ${f.enabled ? 'ON' : 'OFF'} ${_code(f.type)} '
            'Fc ${n(f.hz, 0)} Hz Gain ${n(f.gainDb, 1)} dB Q ${n(f.q, 2)}',
    ].join('\n');
  }
}

/// Graphic EQ layouts. Ten bands is the stored legacy layout; 15 and 31 use
/// ISO centres and narrower peaks.
enum GraphicLayout {
  ten(<double>[31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000], 1.4142),
  fifteen(<double>[
    25, 40, 63, 100, 160, 250, 400, 630, 1000, 1600, 2500, 4000, 6300,
    10000, 16000
  ], 2.1452),
  thirtyOne(<double>[
    20, 25, 31.5, 40, 50, 63, 80, 100, 125, 160, 200, 250, 315, 400, 500,
    630, 800, 1000, 1250, 1600, 2000, 2500, 3150, 4000, 5000, 6300, 8000,
    10000, 12500, 16000, 20000
  ], 4.3185);

  const GraphicLayout(this.centres, this.q);
  final List<double> centres;

  /// Peak Q for 1, 2/3 and 1/3 octave bands.
  final double q;

  List<EqFilter> filters(List<double> gains) => [
        for (var i = 0; i < min(gains.length, centres.length); i++)
          EqFilter(type: EqFilterType.peak, hz: centres[i], gainDb: gains[i], q: q)
      ];

  /// The gains that reproduce [curve] at this layout's centres (used when
  /// switching layouts, so the sound carries over). Neighbouring peaks
  /// overlap, so the gains are refined until the combined response matches
  /// the target at every centre, not just set to it.
  ///
  /// With [fit] off the gains are the curve read at each centre, which is
  /// what band-region equalizers (Android's DynamicsProcessing) need.
  List<double> sample(Iterable<EqFilter> curve, {bool fit = true}) {
    final source = curve.toList();
    final target = [for (final hz in centres) EqResponse.magnitudeDb(source, hz)];
    var gains = [
      for (final g in target)
        g.clamp(-EqFilter.maxGainDb, EqFilter.maxGainDb).toDouble()
    ];
    for (var pass = 0; fit && pass < 24; pass++) {
      final heard = filters(gains);
      gains = [
        for (var i = 0; i < centres.length; i++)
          (gains[i] + .6 * (target[i] - EqResponse.magnitudeDb(heard, centres[i])))
              .clamp(-EqFilter.maxGainDb, EqFilter.maxGainDb)
              .toDouble()
      ];
    }
    return [for (final g in gains) (g * 10).roundToDouble() / 10];
  }
}

/// Stereo processing after the EQ. Defaults leave the signal untouched.
@immutable
class StereoSettings {
  const StereoSettings(
      {this.balance = 0, this.width = 1, this.crossfeed = 0, this.mono = false});

  /// −1 (left) to 1 (right).
  final double balance;

  /// 0 (mono) to 2 (wide); 1 is unchanged.
  final double width;

  /// 0 (off) to 1 (strong): blends a low-passed copy of each channel into the
  /// other, so hard-panned mixes tire headphone listeners less.
  final double crossfeed;
  final bool mono;

  bool get neutral =>
      !mono && balance.abs() < .005 && (width - 1).abs() < .005 && crossfeed < .005;

  StereoSettings copyWith(
          {double? balance, double? width, double? crossfeed, bool? mono}) =>
      StereoSettings(
          balance: (balance ?? this.balance).clamp(-1.0, 1.0).toDouble(),
          width: (width ?? this.width).clamp(0.0, 2.0).toDouble(),
          crossfeed: (crossfeed ?? this.crossfeed).clamp(0.0, 1.0).toDouble(),
          mono: mono ?? this.mono);

  Map<String, Object> toMap() => {
        'balance': balance,
        'width': width,
        'crossfeed': crossfeed,
        'mono': mono,
      };

  @override
  bool operator ==(Object other) =>
      other is StereoSettings &&
      other.balance == balance &&
      other.width == width &&
      other.crossfeed == crossfeed &&
      other.mono == mono;
  @override
  int get hashCode => Object.hash(balance, width, crossfeed, mono);
}
