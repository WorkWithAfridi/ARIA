part of '../app.dart';

/// What the ranker knows about one suggestion (docs/TASTE_ENGINE.md, T2).
/// Every value is in 0..1 so the weights stay comparable.
abstract final class RankFeature {
  static const bias = 0;

  /// Cosine with the listener's long-term taste vector (clamped at 0).
  static const tasteFit = 1;

  /// Cosine with the latest listening session.
  static const sessionFit = 2;

  /// How strongly the provider's related lists vouch for it.
  static const related = 3;

  /// The provider names the artist as similar to what the listener plays.
  static const similarArtist = 4;

  /// Decayed affinity for the artist.
  static const artistAffinity = 5;

  /// Recent skips of the artist.
  static const skipPressure = 6;

  /// The artist is played at this time of day.
  static const daypart = 7;

  /// Shown on Home in the last three days.
  static const shownBefore = 8;

  /// From a provider shelf (charts, new music, moods).
  static const provider = 9;

  /// The taste model has learned a vector for it.
  static const known = 10;

  static const count = 11;
}

/// A suggestion Home put on screen, waiting for the listener's reaction.
@immutable
class HomeImpression {
  const HomeImpression(this.songId, this.shownAt, this.features);
  final String songId;
  final int shownAt;
  final List<double> features;

  Map<String, Object?> toJson() => {'id': songId, 't': shownAt, 'x': features};

  static HomeImpression? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'], at = raw['t'], x = raw['x'];
    if (id is! String || at is! num || x is! List) return null;
    if (x.length != RankFeature.count || x.any((v) => v is! num)) return null;
    return HomeImpression(
        id, at.toInt(), [for (final v in x) (v as num).toDouble()]);
  }
}

/// Logistic regression trained on the device from what the listener does
/// with Home's suggestions: played through, skipped, or ignored.
///
/// It starts with every weight at zero, so a new install ranks exactly as the
/// hand-tuned scores do, and moves only as real reactions arrive. The bias
/// learns the base rate and is left out of [adjustment], so it never shifts
/// every song at once. Pure and cheap: one dot product per song.
class TasteRanker {
  TasteRanker({List<double>? weights, this.updates = 0})
      : weights = weights != null && weights.length == RankFeature.count
            ? List<double>.of(weights)
            : List<double>.filled(RankFeature.count, 0);

  /// Bump when the feature list changes; older weights are then dropped.
  static const version = 1;
  static const learningRate = .08;
  static const l2 = .002;
  static const maxWeight = 4.0;

  /// The most the learned part can add to or take from a song's score.
  static const maxAdjustment = 24.0;

  /// Labels for each kind of reaction.
  static const completedLabel = 1.0, partialLabel = .6, skippedLabel = 0.0;

  /// A suggestion shown for [ignoredAfter] and never played is a weak "no".
  static const ignoredLabel = 0.0, ignoredWeight = .15;
  static const ignoredAfter = Duration(days: 2);

  /// Impressions kept while waiting for a reaction.
  static const maxImpressions = 300;

  final List<double> weights;
  int updates;

  double _dot(List<double> x, {bool withBias = true}) {
    var sum = 0.0;
    for (var i = withBias ? 0 : 1; i < RankFeature.count; i++) {
      sum += weights[i] * x[i];
    }
    return sum;
  }

  static double _sigmoid(double z) => 1 / (1 + exp(-z.clamp(-30.0, 30.0)));

  /// Probability that the listener plays this suggestion through.
  double predict(List<double> x) => _sigmoid(_dot(x));

  /// Score points to add for [x]: what the listener has taught the ranker,
  /// without the base rate. Zero until it has learned something.
  double adjustment(List<double> x) {
    final z = _dot(x, withBias: false);
    return z == 0 ? 0 : maxAdjustment * (2 * _sigmoid(z) - 1);
  }

  /// One SGD step on a labelled example.
  void learn(List<double> x, double label, {double weight = 1}) {
    if (x.length != RankFeature.count) return;
    final error = label - predict(x);
    for (var i = 0; i < RankFeature.count; i++) {
      final decay = i == RankFeature.bias ? 0 : l2 * weights[i];
      weights[i] = (weights[i] + learningRate * weight * (error * x[i] - decay))
          .clamp(-maxWeight, maxWeight);
    }
    updates++;
  }

  static double labelFor(ListeningOutcome outcome) => switch (outcome) {
        ListeningOutcome.completed => completedLabel,
        ListeningOutcome.partial => partialLabel,
        ListeningOutcome.skipped => skippedLabel,
      };

  Map<String, Object?> toJson() => {'v': version, 'w': weights, 'n': updates};

  static TasteRanker fromJson(Object? raw) {
    if (raw is! Map || raw['v'] != version) return TasteRanker();
    final w = raw['w'];
    if (w is! List ||
        w.length != RankFeature.count ||
        w.any((v) => v is! num)) {
      return TasteRanker();
    }
    return TasteRanker(
        weights: [for (final v in w) (v as num).toDouble()],
        updates: (raw['n'] as num?)?.toInt() ?? 0);
  }
}

/// Keeps Home's impressions and teaches [TasteRanker] from listening events.
class HomeLearning {
  HomeLearning({TasteRanker? ranker}) : ranker = ranker ?? TasteRanker();

  TasteRanker ranker;

  /// Waiting impressions by song id (the first time each was shown).
  final Map<String, HomeImpression> impressions = {};

  /// Events at or before this time have been used.
  int learnedUpTo = 0;

  /// Records what Home shows; a song already waiting keeps its first time.
  void show(Map<String, List<double>> shown, int now) {
    shown.forEach((id, x) =>
        impressions.putIfAbsent(id, () => HomeImpression(id, now, x)));
    if (impressions.length > TasteRanker.maxImpressions) {
      final oldest = impressions.values.toList()
        ..sort((a, b) => a.shownAt.compareTo(b.shownAt));
      for (final old
          in oldest.take(impressions.length - TasteRanker.maxImpressions)) {
        impressions.remove(old.songId);
      }
    }
  }

  /// Learns from new events and from suggestions left unplayed. Returns true
  /// when the ranker changed.
  bool learn(Iterable<ListeningEvent> events, int now) {
    var changed = false;
    var newest = learnedUpTo;
    for (final event in events) {
      if (event.startedAt <= learnedUpTo) continue;
      newest = max(newest, event.startedAt);
      if (event.explore) continue;
      final shown = impressions[event.songId];
      if (shown == null || event.startedAt < shown.shownAt) continue;
      ranker.learn(shown.features, TasteRanker.labelFor(event.outcome));
      impressions.remove(event.songId);
      changed = true;
    }
    learnedUpTo = newest;
    final cutoff = now - TasteRanker.ignoredAfter.inMilliseconds;
    final ignored =
        impressions.values.where((shown) => shown.shownAt < cutoff).toList();
    for (final shown in ignored) {
      ranker.learn(shown.features, TasteRanker.ignoredLabel,
          weight: TasteRanker.ignoredWeight);
      impressions.remove(shown.songId);
      changed = true;
    }
    return changed;
  }

  Map<String, Object?> toJson() => {
        'ranker': ranker.toJson(),
        'impressions': [for (final shown in impressions.values) shown.toJson()],
        'learnedUpTo': learnedUpTo,
      };

  void restore(Object? raw) {
    if (raw is! Map) return;
    ranker = TasteRanker.fromJson(raw['ranker']);
    impressions.clear();
    for (final row in raw['impressions'] as List? ?? const []) {
      final shown = HomeImpression.tryParse(row);
      if (shown != null) impressions[shown.songId] = shown;
    }
    learnedUpTo = (raw['learnedUpTo'] as num?)?.toInt() ?? 0;
  }
}
