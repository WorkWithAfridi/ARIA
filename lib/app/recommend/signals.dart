import 'dart:math';

import '../../domain/domain.dart';

/// A listen with what it says about taste.
class GradedListen {
  const GradedListen(this.event, this.value, {this.browsing = false});
  final ListeningEvent event;

  /// −1 (a clear no) to 1 (a clear yes), for this session.
  final double value;

  /// Part of a run of quick skips: the listener was looking for something,
  /// so it says little about lasting taste.
  final bool browsing;

  /// The value to use for long-term taste.
  double get tasteValue => browsing ? value / 3 : value;
}

/// Turns raw listens into graded feedback (docs/RECOMMENDER.md §5.1).
abstract final class Signals {
  /// Skips quicker than this are the clearest "no".
  static const quickSkipMs = 10000;

  /// A session ends after this much silence.
  static const sessionGap = Duration(minutes: 30);

  /// This many quick skips in a row mean browsing, not dislike.
  static const browsingRun = 3;

  /// A song this far below zero was rejected; above [accepted] it landed.
  static const rejected = -.25, accepted = .25;

  static double value(ListeningEvent event) {
    final double value;
    switch (event.outcome) {
      case ListeningOutcome.skipped:
        value = event.listenedMs < quickSkipMs ? -1 : -.6;
      case ListeningOutcome.partial:
        final share = event.durationMs <= 0
            ? .5
            : (event.listenedMs / event.durationMs).clamp(0.0, 1.0);
        value = -.2 + .9 * share;
      case ListeningOutcome.completed:
        value = event.autoplay ? .7 : 1;
    }
    // Starting something else is a softer "no" than pressing Next.
    return value < 0 && event.end == ListenEnd.replaced ? value / 2 : value;
  }

  /// Grades [events] in time order. Explore clips keep their sign but count
  /// for less, as they do everywhere else.
  static List<GradedListen> grade(Iterable<ListeningEvent> events) {
    final sorted = events.toList();
    for (var i = 1; i < sorted.length; i++) {
      if (sorted[i].startedAt < sorted[i - 1].startedAt) {
        sorted.sort((a, b) => a.startedAt.compareTo(b.startedAt));
        break;
      }
    }
    bool quick(ListeningEvent e) =>
        !e.explore && e.outcome == ListeningOutcome.skipped;
    final browsing = List<bool>.filled(sorted.length, false);
    var start = 0;
    for (var i = 0; i <= sorted.length; i++) {
      final joins = i < sorted.length &&
          quick(sorted[i]) &&
          (i == start || sorted[i].startedAt - _endOf(sorted[i - 1]) < 60000);
      if (joins) continue;
      if (i - start >= browsingRun) {
        for (var j = start; j < i; j++) {
          browsing[j] = true;
        }
      }
      start = i < sorted.length && quick(sorted[i]) ? i : i + 1;
    }
    return [
      for (var i = 0; i < sorted.length; i++)
        GradedListen(sorted[i], value(sorted[i]) * (sorted[i].explore ? .3 : 1),
            browsing: browsing[i])
    ];
  }

  static int _endOf(ListeningEvent event) => event.startedAt + event.listenedMs;

  /// The listens of the session still going at [nowMs], oldest first; empty
  /// when the last one ended more than [sessionGap] ago.
  static List<GradedListen> session(List<GradedListen> graded, int nowMs,
      {int since = 0}) {
    var edge = nowMs;
    var from = graded.length;
    for (var i = graded.length - 1; i >= 0; i--) {
      final event = graded[i].event;
      if (event.startedAt < since ||
          edge - _endOf(event) > sessionGap.inMilliseconds) break;
      from = i;
      edge = event.startedAt;
    }
    return [
      for (final listen in graded.skip(from))
        if (!listen.event.explore) listen
    ];
  }

  /// How much the listener prefers familiar over new music in autoplay, as
  /// a share to aim for. Starts at [base] and moves with the evidence.
  static double familiarShare(
      Iterable<GradedListen> graded, bool Function(ListeningEvent) familiar,
      {double base = .6}) {
    var familiarSum = 0.0, newSum = 0.0;
    var familiarCount = 0, newCount = 0;
    for (final listen in graded) {
      if (!listen.event.autoplay || listen.browsing) continue;
      if (familiar(listen.event)) {
        familiarSum += listen.value;
        familiarCount++;
      } else {
        newSum += listen.value;
        newCount++;
      }
    }
    // Shrunk toward "no difference" until both sides have real evidence.
    final gap = familiarSum / (familiarCount + 10) - newSum / (newCount + 10);
    return (base + .3 * gap).clamp(max(.1, base - .25), min(.9, base + .25));
  }
}
