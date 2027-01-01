import 'dart:math';

/// A Beta(α, β) estimate of how often a source's songs land. Thompson
/// sampling draws from it, so good sources get more slots and weak ones
/// still get tried.
class ArmStats {
  ArmStats({this.alpha = 1, this.beta = 1, int? updatedAt})
      : updatedAt = updatedAt ?? 0;
  double alpha, beta;
  int updatedAt;

  static const halfLifeDays = 14.0;

  double get mean => alpha / (alpha + beta);

  /// Pulls old evidence back toward the uniform prior.
  void decayTo(int nowMs) {
    if (updatedAt <= 0) {
      updatedAt = nowMs;
      return;
    }
    final days = (nowMs - updatedAt) / Duration.millisecondsPerDay;
    if (days <= 0) return;
    final keep = pow(0.5, days / halfLifeDays).toDouble();
    alpha = 1 + (alpha - 1) * keep;
    beta = 1 + (beta - 1) * keep;
    updatedAt = nowMs;
  }

  void reward(double value, int nowMs) {
    decayTo(nowMs);
    final r = value.clamp(0.0, 1.0);
    alpha += r;
    beta += 1 - r;
  }

  double sample(Random random) {
    final x = _gamma(alpha, random), y = _gamma(beta, random);
    return x + y == 0 ? .5 : x / (x + y);
  }

  // Marsaglia–Tsang; shape < 1 uses the boost trick.
  static double _gamma(double shape, Random random) {
    if (shape < 1) {
      return _gamma(shape + 1, random) * pow(random.nextDouble(), 1 / shape);
    }
    final d = shape - 1 / 3, c = 1 / sqrt(9 * d);
    while (true) {
      double x, v;
      do {
        // Box–Muller normal.
        final u1 = max(random.nextDouble(), 1e-12), u2 = random.nextDouble();
        x = sqrt(-2 * log(u1)) * cos(2 * pi * u2);
        v = 1 + c * x;
      } while (v <= 0);
      v = v * v * v;
      final u = random.nextDouble();
      if (u < 1 - .0331 * x * x * x * x) return d * v;
      if (log(u) < .5 * x * x + d * (1 - v + log(v))) return d * v;
    }
  }

  Map<String, Object?> toJson() => {'a': alpha, 'b': beta, 't': updatedAt};

  static ArmStats? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final a = raw['a'], b = raw['b'];
    if (a is! num || b is! num || a < 1 || b < 1) return null;
    return ArmStats(
        alpha: a.toDouble(),
        beta: b.toDouble(),
        updatedAt: (raw['t'] as num?)?.toInt());
  }

  /// The arm with the highest draw.
  static String? pick(
      Map<String, ArmStats> stats, Iterable<String> arms, Random random) {
    String? best;
    var bestDraw = -1.0;
    for (final arm in arms) {
      final draw = (stats[arm] ?? ArmStats()).sample(random);
      if (draw > bestDraw) {
        bestDraw = draw;
        best = arm;
      }
    }
    return best;
  }
}
