import 'dart:math';
import 'dart:typed_data';

import '../../domain/domain.dart';
import 'signals.dart';

/// ARIA's own on-device taste model (docs/TASTE_ENGINE.md, T1).
///
/// Every song the listener's evidence touches gets a small vector, learned
/// from which songs appear together: listening sessions, local playlists and
/// the provider's related lists. It uses skip-gram with negative sampling,
/// the word2vec method applied to songs instead of words. Songs that keep
/// appearing together end up close, so "sounds like" can reach songs that
/// were never listed next to each other.
///
/// Pure Dart with a fixed seed, so it is deterministic and runs on every
/// platform, including the web, without a native runtime or a download.
class TasteModel {
  TasteModel._(this._vectors);

  static final empty = TasteModel._(const {});

  static const dimensions = 24;
  static const maxPairs = 16000;

  /// Pair updates per training run: small graphs get many passes, large
  /// ones at least [minEpochs]. Bounds the work to about
  /// `max(updateBudget, minEpochs * maxPairs)` updates.
  static const updateBudget = 60000;
  static const minEpochs = 3, maxEpochs = 300;
  static const negatives = 3;
  static const maxRejects = 200;

  /// With fewer songs there is no meaningful average to remove.
  static const minCentred = 12;

  /// Average likeness above which the direction all songs share is removed.
  /// Real libraries measure .98 and up before that.
  static const maxAlike = .5;
  static const sessionGap = Duration(minutes: 30);
  static const sessionWindow = 3;
  static const playlistWindow = 4;
  static const relatedWindow = 2;

  /// Unit-length vectors by song id.
  final Map<String, Float32List> _vectors;

  int get size => _vectors.length;
  bool get isEmpty => _vectors.isEmpty;
  bool knows(String id) => _vectors.containsKey(id);
  Float32List? vectorOf(String id) => _vectors[id];

  /// Cosine similarity of two known songs; 0 when either is unknown.
  double similarity(String a, String b) {
    final x = _vectors[a], y = _vectors[b];
    return x == null || y == null ? 0 : _dot(x, y);
  }

  /// A weighted centroid of the known songs in [weights]; null when none is
  /// known or all weights are zero or negative.
  TasteVector? centroid(Map<String, double> weights) {
    final sum = Float32List(dimensions);
    var total = 0.0;
    for (final entry in weights.entries) {
      final vector = _vectors[entry.key];
      if (vector == null || entry.value <= 0) continue;
      for (var i = 0; i < dimensions; i++) {
        sum[i] += vector[i] * entry.value;
      }
      total += entry.value;
    }
    return total <= 0 ? null : TasteVector._normalised(sum);
  }

  /// How close a song is to [taste]: cosine in -1..1, 0 when unknown.
  double fit(String id, TasteVector? taste) {
    final vector = _vectors[id];
    return vector == null || taste == null ? 0 : _dot(vector, taste.values);
  }

  /// Mean direction of each artist's known songs, so a song the model has
  /// never seen can borrow its artist's place instead of scoring nothing.
  Map<String, TasteVector> artistVectors(String? Function(String id) artistOf) {
    final sums = <String, Float32List>{};
    _vectors.forEach((id, vector) {
      final artist = artistOf(id);
      if (artist == null || artist.isEmpty) return;
      final sum = sums.putIfAbsent(artist, () => Float32List(dimensions));
      for (var i = 0; i < dimensions; i++) {
        sum[i] += vector[i];
      }
    });
    return sums
        .map((artist, sum) => MapEntry(artist, TasteVector._normalised(sum)));
  }

  /// Plain-data training input, built on the main isolate so the expensive
  /// part can run in [compute] (sendable lists and maps only).
  static TasteTrainingInput input({
    required Iterable<ListeningEvent> events,
    required Iterable<List<String>> playlists,
    required Map<String, List<String>> related,
  }) {
    final sessions = <List<String>>[];
    var current = <String>[];
    var lastEnd = 0;
    final listens = events
        .where((event) => event.qualified && !event.explore)
        .toList()
      ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    for (final event in listens) {
      if (current.isNotEmpty &&
          event.startedAt - lastEnd > sessionGap.inMilliseconds) {
        if (current.length > 1) sessions.add(current);
        current = <String>[];
      }
      if (current.isEmpty || current.last != event.songId) {
        current.add(event.songId);
      }
      lastEnd = event.startedAt + event.listenedMs;
    }
    if (current.length > 1) sessions.add(current);
    return TasteTrainingInput(
      rejects: _rejects(events),
      sessions: sessions,
      playlists: [
        for (final list in playlists)
          if (list.length > 1) List<String>.of(list)
      ],
      related: {
        for (final entry in related.entries)
          if (entry.value.isNotEmpty) entry.key: List<String>.of(entry.value)
      },
    );
  }

  /// A song that landed followed by one that was skipped: evidence that the
  /// two do not go together. Runs of quick skips are browsing and say nothing.
  static List<(String, String)> _rejects(Iterable<ListeningEvent> events) {
    final out = <(String, String)>[];
    ListeningEvent? landed;
    for (final listen in Signals.grade(events)) {
      final event = listen.event;
      if (event.explore) continue;
      if (landed != null &&
          event.startedAt - landed.startedAt - landed.listenedMs >
              sessionGap.inMilliseconds) {
        landed = null;
      }
      if (listen.value >= Signals.accepted) {
        landed = event;
      } else if (landed != null &&
          !listen.browsing &&
          listen.value <= Signals.rejected &&
          landed.songId != event.songId) {
        out.add((landed.songId, event.songId));
      }
    }
    return out.length > maxRejects ? out.sublist(out.length - maxRejects) : out;
  }

  /// Trains a model. Deterministic for the same input and [seed].
  static TasteModel train(TasteTrainingInput input, {int seed = 7}) =>
      fromVectors(trainVectors(input, seed: seed));

  /// Wraps vectors returned by [trainVectors] (for example from an isolate).
  static TasteModel fromVectors(Map<String, Float32List> vectors) =>
      vectors.isEmpty ? empty : TasteModel._(vectors);

  /// The training itself, returning only sendable data so it can run in
  /// [compute]. Bounded by [maxPairs] and [updateBudget].
  static Map<String, Float32List> trainVectors(TasteTrainingInput input,
      {int seed = 7}) {
    final index = <String, int>{};
    final pairs = <int, double>{};
    int node(String id) => index.putIfAbsent(id, () => index.length);
    void pair(String a, String b, double weight) {
      if (a.isEmpty || b.isEmpty || a == b || weight <= 0) return;
      var x = node(a), y = node(b);
      if (x > y) (x, y) = (y, x);
      final key = x * 0x100000 + y;
      pairs.update(key, (value) => min(3, value + weight),
          ifAbsent: () => weight);
    }

    void window(List<String> list, int size, double weight) {
      for (var i = 0; i < list.length; i++) {
        for (var j = i + 1; j <= i + size && j < list.length; j++) {
          pair(list[i], list[j], weight * (1 - (j - i - 1) / (size + 1)));
        }
      }
    }

    final random = Random(seed);
    // Provider lists first: they are the broadest evidence, and the cap below
    // keeps the newest listening and playlists by adding them last.
    for (final entry in input.related.entries) {
      final list = entry.value;
      for (var rank = 0; rank < list.length; rank++) {
        pair(entry.key, list[rank], 1 / (1 + rank / 8));
      }
      window(list, relatedWindow, .5);
    }
    for (final list in input.playlists) {
      window(list, playlistWindow, 1);
      // A playlist is a set as much as a sequence: tie each song to a few
      // others anywhere in it.
      if (list.length > playlistWindow + 1) {
        for (var i = 0; i < list.length; i++) {
          for (var k = 0; k < 3; k++) {
            pair(list[i], list[random.nextInt(list.length)], .5);
          }
        }
      }
    }
    for (final session in input.sessions) {
      window(session, sessionWindow, 1.5);
    }
    if (pairs.isEmpty || index.length < 3) return const {};

    var entries = pairs.entries.toList();
    if (entries.length > maxPairs) {
      // Keep the strongest pairs; ties by key keep the choice deterministic.
      entries.sort((a, b) {
        final weight = b.value.compareTo(a.value);
        return weight != 0 ? weight : a.key.compareTo(b.key);
      });
      entries = entries.sublist(0, maxPairs);
    }
    final count = index.length;
    final left = Int32List(entries.length), right = Int32List(entries.length);
    final weight = Float32List(entries.length);
    final frequency = Float64List(count);
    for (var i = 0; i < entries.length; i++) {
      left[i] = entries[i].key ~/ 0x100000;
      right[i] = entries[i].key % 0x100000;
      weight[i] = entries[i].value;
      frequency[left[i]] += entries[i].value;
      frequency[right[i]] += entries[i].value;
    }
    // Negative samples follow frequency^0.75, as in word2vec.
    final cumulative = Float64List(count);
    var running = 0.0;
    for (var i = 0; i < count; i++) {
      running += pow(frequency[i], .75).toDouble();
      cumulative[i] = running;
    }
    int negative() {
      final target = random.nextDouble() * running;
      var low = 0, high = count - 1;
      while (low < high) {
        final mid = (low + high) >> 1;
        if (cumulative[mid] < target) {
          low = mid + 1;
        } else {
          high = mid;
        }
      }
      return low;
    }

    const d = dimensions;
    final input0 = Float32List(count * d);
    final output = Float32List(count * d);
    for (var i = 0; i < input0.length; i++) {
      input0[i] = (random.nextDouble() - .5) / d;
    }
    final rejects = [
      for (final (a, b) in input.rejects)
        if (index[a] != null && index[b] != null) (index[a]!, index[b]!)
    ];
    final gradient = Float32List(d);
    final order = List<int>.generate(entries.length, (i) => i);
    final epochs =
        (updateBudget / entries.length).ceil().clamp(minEpochs, maxEpochs);
    final steps = epochs * entries.length * 2;
    var step = 0;
    const startRate = .05, endRate = .002;

    void learn(int center, int context, double strength, double rate) {
      gradient.fillRange(0, d, 0);
      final c = center * d;
      for (var n = 0; n <= negatives; n++) {
        final target = n == 0 ? context : negative();
        if (n > 0 && (target == context || target == center)) continue;
        final t = target * d;
        var dot = 0.0;
        for (var i = 0; i < d; i++) {
          dot += input0[c + i] * output[t + i];
        }
        final label = n == 0 ? 1.0 : 0.0;
        final sigmoid = 1 / (1 + exp(-dot.clamp(-8.0, 8.0)));
        final g = rate * (n == 0 ? strength : 1) * (label - sigmoid);
        for (var i = 0; i < d; i++) {
          gradient[i] += g * output[t + i];
          output[t + i] += g * input0[c + i];
        }
      }
      for (var i = 0; i < d; i++) {
        input0[c + i] += gradient[i];
      }
    }

    for (var epoch = 0; epoch < epochs; epoch++) {
      for (var i = order.length - 1; i > 0; i--) {
        final j = random.nextInt(i + 1);
        final swap = order[i];
        order[i] = order[j];
        order[j] = swap;
      }
      for (final p in order) {
        final strength = min(2.0, weight[p].toDouble());
        final rate = startRate - (startRate - endRate) * step / steps;
        learn(left[p], right[p], strength, rate);
        learn(right[p], left[p], strength, rate);
        step += 2;
      }
      // Rejections push the pair apart; they never pull anything together.
      for (final (a, b) in rejects) {
        final x = a * d, y = b * d;
        var dot = 0.0;
        for (var i = 0; i < d; i++) {
          dot += input0[x + i] * input0[y + i];
        }
        if (dot <= 0) continue;
        for (var i = 0; i < d; i++) {
          input0[y + i] -= endRate * 2 * dot.clamp(0, 2) * input0[x + i];
        }
      }
    }

    final vectors = <String, Float32List>{};
    for (final entry in index.entries) {
      final vector = Float32List.fromList(Float32List.sublistView(
          input0, entry.value * d, entry.value * d + d));
      if (_normalise(vector)) vectors[entry.key] = vector;
    }
    if (vectors.length < minCentred) return vectors;
    // Training pushes every song along one shared direction, which made any
    // two songs look 96% alike or more. Removing the average leaves what
    // tells them apart (docs/RECOMMENDER.md §3). Lengths go first: songs with
    // more evidence have longer vectors and would bend the average.
    final shared = Float64List(d);
    for (final vector in vectors.values) {
      for (var i = 0; i < d; i++) {
        shared[i] += vector[i] / vectors.length;
      }
    }
    // The squared length of the average is how alike two songs are on
    // average. In a small library whose groups share nothing it stays low,
    // and there is nothing to remove.
    final alike = shared.fold<double>(0, (sum, v) => sum + v * v);
    if (alike < maxAlike) return vectors;
    vectors.removeWhere((_, vector) {
      for (var i = 0; i < d; i++) {
        vector[i] -= shared[i];
      }
      return !_normalise(vector);
    });
    return vectors;
  }

  static bool _normalise(Float32List vector) {
    var norm = 0.0;
    for (final value in vector) {
      norm += value * value;
    }
    if (norm <= 1e-12) return false;
    final scale = 1 / sqrt(norm);
    for (var i = 0; i < vector.length; i++) {
      vector[i] *= scale;
    }
    return true;
  }

  static double _dot(Float32List a, Float32List b) {
    var sum = 0.0;
    for (var i = 0; i < a.length; i++) {
      sum += a[i] * b[i];
    }
    return sum;
  }
}

/// Sendable input for [TasteModel.trainVectors].
class TasteTrainingInput {
  const TasteTrainingInput(
      {required this.sessions,
      required this.playlists,
      required this.related,
      this.rejects = const []});

  /// Pairs (a song that landed, a song skipped right after it).
  final List<(String, String)> rejects;

  final List<List<String>> sessions, playlists;
  final Map<String, List<String>> related;
}

/// A unit-length direction in the taste space: the listener, a session or a
/// playlist's vibe.
class TasteVector {
  TasteVector._(this.values);

  factory TasteVector._normalised(Float32List values) {
    var norm = 0.0;
    for (final value in values) {
      norm += value * value;
    }
    if (norm > 1e-12) {
      final scale = 1 / sqrt(norm);
      for (var i = 0; i < values.length; i++) {
        values[i] *= scale;
      }
    }
    return TasteVector._(values);
  }

  final Float32List values;

  /// Closeness of two directions; 0 when either is missing.
  static double cosine(TasteVector? a, TasteVector? b) =>
      a == null || b == null ? 0 : TasteModel._dot(a.values, b.values);

  /// [a] weighted by [weight] (0..1) plus [b] for the rest; either may be
  /// null, in which case the other is returned.
  static TasteVector? blend(TasteVector? a, TasteVector? b, double weight) {
    if (a == null) return b;
    if (b == null) return a;
    final mixed = Float32List(a.values.length);
    for (var i = 0; i < mixed.length; i++) {
      mixed[i] = a.values[i] * weight + b.values[i] * (1 - weight);
    }
    return TasteVector._normalised(mixed);
  }
}

/// Isolate entry point for [TasteModel.trainVectors].
Map<String, Float32List> trainTasteVectors(TasteTrainingInput input) =>
    TasteModel.trainVectors(input);
