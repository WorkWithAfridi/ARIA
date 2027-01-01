import 'dart:math';

import 'signals.dart';

/// How present each known song is in the listener's memory, and whether it
/// is time to hear it again.
///
/// Uses the base-level part of ACT-R, `ln Σ t^-d`, which predicts music
/// replays better than play counts alone (docs/RECOMMENDER.md §4): many
/// plays and recent plays both make a song likelier to be wanted. On top of
/// that a song rests for some hours after it was heard, and for days after
/// it was skipped.
class ListeningMemory {
  ListeningMemory({
    required Iterable<GradedListen> listens,
    required Map<String, int> playCounts,
    required Set<String> likes,
    required int nowMs,
  }) {
    final counted = <String, int>{};
    for (final listen in listens) {
      final event = listen.event;
      if (event.explore) continue;
      final hours =
          max(0, nowMs - event.startedAt) / Duration.millisecondsPerHour;
      if (listen.value > 0) {
        counted.update(event.songId, (n) => n + 1, ifAbsent: () => 1);
        _add(event.songId, hours / 24, listen.value);
        _heard.update(event.songId, (v) => min(v, hours),
            ifAbsent: () => hours);
      } else {
        _skipped.update(event.songId, (v) => min(v, hours),
            ifAbsent: () => hours);
      }
    }
    playCounts.forEach((id, count) {
      // Plays from before the event log: known, but not when.
      final older = min(count, 20) - (counted[id] ?? 0);
      if (older > 0) _add(id, _unknownAgeDays, older.toDouble());
    });
    for (final id in likes) {
      _add(id, _unknownAgeDays, _likeStrength);
    }
  }

  static const decay = .5;
  static const _unknownAgeDays = 60.0, _likeStrength = 4.0;

  /// A song is mostly rested this long after it was heard or skipped.
  static const restHours = 8.0, skipRestHours = 96.0;

  final _sums = <String, double>{};
  final _heard = <String, double>{}, _skipped = <String, double>{};

  void _add(String id, double ageDays, double strength) {
    final trace = strength * pow(max(ageDays, 1 / 24), -decay);
    _sums.update(id, (sum) => sum + trace, ifAbsent: () => trace);
  }

  bool knows(String id) => _sums.containsKey(id);
  Iterable<String> get songs => _sums.keys;

  /// Base-level activation, or null for a song never heard or liked.
  double? activation(String id) {
    final sum = _sums[id];
    return sum == null ? null : log(sum);
  }

  /// 0..1: how good a moment this is to play [id] again. 0 when unknown.
  double replay(String id) {
    final level = activation(id);
    if (level == null) return 0;
    var score = 1 / (1 + exp(-(level + .5)));
    final heard = _heard[id], skipped = _skipped[id];
    if (heard != null) score *= 1 - exp(-heard / restHours);
    if (skipped != null) score *= 1 - exp(-skipped / skipRestHours);
    return score;
  }
}
