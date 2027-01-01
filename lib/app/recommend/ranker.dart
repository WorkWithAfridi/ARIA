import 'dart:math';

import '../../domain/domain.dart';

/// What the ranker knows about one candidate, on any surface. Every value is
/// in 0..1 so the weights stay comparable (docs/RECOMMENDER.md §5.5).
abstract final class RecFeature {
  static const bias = 0;

  /// Strength in the blend of radios and related lists.
  static const blend = 1;

  /// How many lists agree on it.
  static const agreement = 2;

  /// Closeness to this session in the taste model.
  static const sessionFit = 3;

  /// Closeness to the nearest of the listener's tastes.
  static const tasteFit = 4;

  /// Decayed affinity for the artist.
  static const artistAffinity = 5;

  /// A known song that is due for a replay.
  static const memory = 6;

  /// The artist, or music that sounds like this, was skipped in this
  /// session.
  static const sessionReject = 7;

  /// The artist was skipped lately.
  static const skipPressure = 8;

  /// The artist is played at this time of day.
  static const daypart = 9;

  /// The listener has no history with the artist.
  static const newArtist = 10;

  /// A version (slowed, live, cover …) the listener does not usually play.
  static const version = 11;

  /// Shown lately without a reaction.
  static const shown = 12;

  /// From a provider shelf (charts, new music, moods).
  static const provider = 13;

  /// The provider names the artist as similar to what the listener plays.
  static const similarArtist = 14;

  /// How far down the screen or the queue it was. Used only when learning,
  /// so a song is not judged by the place it was given.
  static const position = 15;

  static const count = 16;
}

/// Screens that teach the ranker. All share one set of weights; each adds a
/// small correction of its own.
enum RecSurface { queue, home, explore }

/// The shared ranker: fixed starting weights that reproduce the measured
/// blend, plus logistic regression on what the listener does.
///
/// A new listener is ranked by [prior] alone. The learned part may move a
/// score by at most [limit], which grows with the number of reactions, so a
/// few odd plays cannot turn the ranking over.
class RecRanker {
  RecRanker(
      {List<double>? shared,
      Map<RecSurface, List<double>>? own,
      this.updates = 0})
      : _shared = _checked(shared),
        _own = {
          for (final surface in RecSurface.values)
            surface: _checked(own?[surface])
        };

  /// Bump when the feature list changes; older weights are then dropped.
  static const version = 1;
  static const learningRate = .06, surfaceRate = .03;
  static const l2 = .001;
  static const maxWeight = 4.0;

  /// The most learning can ever add or take away, reached slowly.
  static const maxLearned = 5.0, evidenceScale = 60;

  /// Starting weights. [RecFeature.blend] leads because the blend is what the
  /// playlist test showed to work.
  static const prior = <double>[
    0, // bias
    4.0, // blend
    1.0, // agreement
    .8, // sessionFit
    .6, // tasteFit
    .7, // artistAffinity
    .5, // memory
    -2.5, // sessionReject
    -1.4, // skipPressure
    .2, // daypart
    0, // newArtist
    -2.0, // version
    -.8, // shown
    -.1, // provider
    .5, // similarArtist
    -.6, // position
  ];

  final List<double> _shared;
  final Map<RecSurface, List<double>> _own;
  int updates;

  static List<double> _checked(List<double>? weights) =>
      weights != null && weights.length == RecFeature.count
          ? List<double>.of(weights)
          : List<double>.filled(RecFeature.count, 0);

  double get limit => maxLearned * updates / (updates + evidenceScale);

  static double _sigmoid(double z) => 1 / (1 + exp(-z.clamp(-30.0, 30.0)));

  static double _dot(List<double> w, List<double> x, int from) {
    var sum = 0.0;
    for (var i = from; i < RecFeature.position; i++) {
      sum += w[i] * x[i];
    }
    return sum;
  }

  /// What the starting weights say, without learning.
  static double priorScore(List<double> x) => _dot(prior, x, 1);

  /// What the listener has taught the ranker about [x], within ±[limit].
  double learned(List<double> x, RecSurface surface) {
    if (updates == 0) return 0;
    final raw = _dot(_shared, x, 1) + _dot(_own[surface]!, x, 1);
    final cap = limit;
    // tanh: linear for small values, saturating at the cap.
    final t = exp(2 * (raw / cap).clamp(-20.0, 20.0));
    return cap * (t - 1) / (t + 1);
  }

  /// The score to rank by. Position and the base rate are left out.
  double score(List<double> x, RecSurface surface) =>
      priorScore(x) + learned(x, surface);

  /// Probability that the listener enjoys [x] where it was shown.
  double predict(List<double> x, RecSurface surface) {
    var z = -1.5;
    for (var i = 0; i < RecFeature.count; i++) {
      z += (prior[i] + _shared[i] + _own[surface]![i]) * x[i];
    }
    return _sigmoid(z);
  }

  /// One step on a reaction: [value] from −1 (no) to 1 (yes).
  void learn(List<double> x, double value, RecSurface surface,
      {double weight = 1}) {
    if (x.length != RecFeature.count) return;
    final error = (value.clamp(-1.0, 1.0) + 1) / 2 - predict(x, surface);
    void step(List<double> w, double rate) {
      for (var i = 0; i < RecFeature.count; i++) {
        // Every step also forgets a little, so old habits fade.
        final decay = i == RecFeature.bias ? 0.0 : l2 * w[i];
        w[i] = (w[i] + rate * weight * error * x[i] - decay)
            .clamp(-maxWeight, maxWeight);
      }
    }

    step(_shared, learningRate);
    step(_own[surface]!, surfaceRate);
    updates++;
  }

  Map<String, Object?> toJson() => {
        'v': version,
        'n': updates,
        'w': [for (final w in _shared) _short(w)],
        'own': {
          for (final entry in _own.entries)
            entry.key.name: [for (final w in entry.value) _short(w)]
        },
      };

  static double _short(double value) => (value * 1e5).roundToDouble() / 1e5;

  static RecRanker fromJson(Object? raw) {
    if (raw is! Map || raw['v'] != version) return RecRanker();
    List<double>? read(Object? list) => list is List &&
            list.length == RecFeature.count &&
            list.every((v) => v is num && v.isFinite)
        ? [for (final v in list) (v as num).toDouble()]
        : null;
    final shared = read(raw['w']);
    if (shared == null) return RecRanker();
    final own = raw['own'];
    return RecRanker(
        shared: shared,
        own: {
          for (final surface in RecSurface.values)
            if (own is Map)
              if (read(own[surface.name]) case final weights?) surface: weights
        },
        updates: (raw['n'] as num?)?.toInt() ?? 0);
  }
}

/// A suggestion waiting for the listener's reaction.
class RecImpression {
  const RecImpression(this.songId, this.shownAt, this.features, this.surface);
  final String songId;
  final int shownAt;
  final List<double> features;
  final RecSurface surface;

  Map<String, Object?> toJson() => {
        'id': songId,
        't': shownAt,
        's': surface.index,
        'x': [for (final v in features) (v * 1000).round() / 1000],
      };

  static RecImpression? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'], at = raw['t'], x = raw['x'], s = raw['s'];
    if (id is! String || at is! num || x is! List || s is! int) return null;
    if (x.length != RecFeature.count || x.any((v) => v is! num)) return null;
    if (s < 0 || s >= RecSurface.values.length) return null;
    return RecImpression(id, at.toInt(),
        [for (final v in x) (v as num).toDouble()], RecSurface.values[s]);
  }
}

/// Keeps what was suggested and teaches [RecRanker] when the listener
/// reacts: by playing it, skipping it, or leaving it.
class RecLearning {
  RecLearning({RecRanker? ranker}) : ranker = ranker ?? RecRanker();

  RecRanker ranker;

  /// Home suggestions waiting for a reaction, by song id.
  final Map<String, RecImpression> impressions = {};

  /// Queue songs waiting to be played. Not "ignored" when they never come
  /// up: the listener did not see them.
  final Map<String, RecImpression> queued = {};

  /// Events at or before this time have been used.
  int learnedUpTo = 0;

  static const maxImpressions = 200, maxQueued = 150;
  static const ignoredAfter = Duration(days: 2);

  /// Shown and never played is a weak "no".
  static const ignoredValue = -.5, ignoredWeight = .12;

  /// Records what Home shows; a song already waiting keeps its first time.
  void show(Map<String, List<double>> shown, int now) {
    shown.forEach((id, x) => impressions.putIfAbsent(
        id, () => RecImpression(id, now, x, RecSurface.home)));
    _trim(impressions, maxImpressions);
  }

  /// Records songs placed in the queue, replacing earlier features.
  void plan(Map<String, List<double>> planned, int now) {
    planned.forEach((id, x) {
      queued.remove(id);
      queued[id] = RecImpression(id, now, x, RecSurface.queue);
    });
    _trim(queued, maxQueued);
  }

  static void _trim(Map<String, RecImpression> map, int limit) {
    if (map.length <= limit) return;
    final oldest = map.values.toList()
      ..sort((a, b) => a.shownAt.compareTo(b.shownAt));
    for (final old in oldest.take(map.length - limit)) {
      map.remove(old.songId);
    }
  }

  /// Learns from new events and from Home suggestions left unplayed. [value]
  /// grades an event. Returns true when the ranker changed.
  bool learn(Iterable<ListeningEvent> events, int now,
      double Function(ListeningEvent event) value) {
    var changed = false;
    var newest = learnedUpTo;
    for (final event in events) {
      if (event.startedAt <= learnedUpTo) continue;
      newest = max(newest, event.startedAt);
      if (event.explore) continue;
      // A song can be on Home and in the queue: the surface it was played
      // from gets the lesson.
      final from = event.autoplay ? queued : impressions;
      final shown = from[event.songId];
      if (shown == null) continue;
      if (!event.autoplay && event.startedAt < shown.shownAt) continue;
      ranker.learn(shown.features, value(event), shown.surface);
      from.remove(event.songId);
      changed = true;
    }
    learnedUpTo = newest;
    final cutoff = now - ignoredAfter.inMilliseconds;
    final ignored =
        impressions.values.where((shown) => shown.shownAt < cutoff).toList();
    for (final shown in ignored) {
      ranker.learn(shown.features, ignoredValue, shown.surface,
          weight: ignoredWeight);
      impressions.remove(shown.songId);
      changed = true;
    }
    return changed;
  }

  void reset() {
    ranker = RecRanker();
    impressions.clear();
    queued.clear();
  }

  Map<String, Object?> toJson() => {
        'ranker': ranker.toJson(),
        'impressions': [for (final shown in impressions.values) shown.toJson()],
        'queued': [for (final shown in queued.values) shown.toJson()],
        'learnedUpTo': learnedUpTo,
      };

  void restore(Object? raw) {
    if (raw is! Map) return;
    ranker = RecRanker.fromJson(raw['ranker']);
    void read(Object? rows, Map<String, RecImpression> into) {
      into.clear();
      if (rows is! List) return;
      for (final row in rows) {
        final shown = RecImpression.tryParse(row);
        if (shown != null) into[shown.songId] = shown;
      }
    }

    read(raw['impressions'], impressions);
    read(raw['queued'], queued);
    final upTo = raw['learnedUpTo'];
    learnedUpTo = upTo is num ? upTo.toInt() : 0;
  }
}
