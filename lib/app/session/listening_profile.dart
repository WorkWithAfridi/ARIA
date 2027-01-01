import 'dart:math';

import '../../domain/entities/listening_event.dart';
import '../recommend/signals.dart';

/// Time-aware taste scores derived from the listening event log.
///
/// Pure and synchronous: built from plain data and an injected clock so Home
/// ranking stays deterministic and testable without a network or a timer.
/// Plays that predate the event log (`playCounts`/`recentlyPlayed` only) are
/// folded in as older, lower-confidence observations so existing listeners
/// keep their taste when they upgrade.
class ListeningProfile {
  ListeningProfile({
    required Iterable<ListeningEvent> events,
    required Map<String, int> playCounts,
    required List<String> recentlyPlayed,
    required Set<String> likes,
    required String? Function(String id) artistOf,
    required this.now,
    this.seedId,
    Iterable<String> followedArtists = const [],
  }) {
    final nowMs = now.millisecondsSinceEpoch;
    final qualifiedEvents = <String, int>{};
    for (final listen in Signals.grade(events)) {
      final event = listen.event;
      final age = max(0, nowMs - event.startedAt) / Duration.millisecondsPerDay;
      eventCount++;
      final base = switch (event.outcome) {
        ListeningOutcome.completed => completedWeight,
        ListeningOutcome.partial => partialWeight,
        ListeningOutcome.skipped => skippedWeight,
      };
      // Songs the app chose (autoplay) say less about taste than chosen ones.
      final weight = event.explore
          ? base * exploreWeight
          : event.autoplay && base > 0
              ? base * autoplayWeight
              : base;
      // Events that say how they ended get the finer grade: how much of the
      // song played, how quick the skip was, and whether a run of skips was
      // only browsing. Older events keep the weights above.
      final graded = event.end == null
          ? weight
          : completedWeight *
              Signals.value(event) *
              (event.explore ? exploreWeight : 1) *
              (listen.browsing ? 1 / 3 : 1);
      _observe(event.songId, event.artistKey, age, graded);
      if (event.qualified) {
        qualifiedEvents.update(event.songId, (count) => count + 1,
            ifAbsent: () => 1);
        _daypartCounts.putIfAbsent(event.artistKey, () => List.filled(4, 0))[
            daypartOf(DateTime.fromMillisecondsSinceEpoch(event.startedAt))]++;
        _artistEvents.update(event.artistKey, (count) => count + 1,
            ifAbsent: () => 1);
      }
    }
    final recentRank = {
      for (var i = 0; i < recentlyPlayed.length; i++) recentlyPlayed[i]: i
    };
    for (final entry in playCounts.entries) {
      final legacy = min(entry.value, 20) - (qualifiedEvents[entry.key] ?? 0);
      if (legacy <= 0) continue;
      final artist = artistOf(entry.key) ?? '';
      var remaining = legacy;
      final rank = recentRank[entry.key];
      if (rank != null) {
        // The newest legacy play sits where the history list says it was.
        _observe(entry.key, artist, rank * 0.25, completedWeight, legacy: true);
        remaining--;
      }
      for (var i = 0; i < remaining; i++) {
        _observe(entry.key, artist, legacyAgeDays, completedWeight,
            legacy: true);
      }
    }
    for (final id in recentlyPlayed) {
      if (!playCounts.containsKey(id)) {
        _observe(
            id, artistOf(id) ?? '', recentRank[id]! * 0.25, completedWeight,
            legacy: true);
      }
    }
    for (final id in likes) {
      _likeBonus[id] = likeBonus;
      final artist = artistOf(id);
      if (artist != null && artist.isNotEmpty) {
        _artistScores.update(artist, (value) => value + likeBonus,
            ifAbsent: () => likeBonus);
      }
    }
    for (final key in followedArtists) {
      if (key.isEmpty) continue;
      _artistScores.update(key, (value) => value + followBonus,
          ifAbsent: () => followBonus);
    }
    if (seedId != null) {
      final seedBonus = totalQualified < 5 ? 24.0 : 8.0;
      _likeBonus.update(seedId!, (value) => value + seedBonus,
          ifAbsent: () => seedBonus);
      final artist = artistOf(seedId!);
      if (artist != null && artist.isNotEmpty) {
        _artistScores.update(artist, (value) => value + seedBonus,
            ifAbsent: () => seedBonus);
      }
    }
  }

  /// Following an artist is an explicit, lasting signal (it does not decay).
  static const followBonus = 18.0;
  static const halfLifeDays = 14.0;
  static const legacyAgeDays = 30.0;
  static const completedWeight = 10.0;
  static const partialWeight = 6.0;
  static const skippedWeight = -6.0;

  /// Positive weight multiplier for listens the app picked (autoplay).
  static const autoplayWeight = 0.6;

  /// Multiplier for Explore previews: a 20 s clip is not a full listen, and
  /// a quick swipe past is a softer "no" than skipping a chosen song.
  static const exploreWeight = 0.3;
  static const likeBonus = 12.0;
  static const daypartMinimumEvents = 30;
  static const maxDaypartBoost = 0.15;

  final DateTime now;
  final String? seedId;
  int eventCount = 0;
  int get totalQualified => _artistEvents.values.fold(0, (a, b) => a + b);

  final _scores = <String, double>{};
  final _week = <String, double>{};
  final _lifetime = <String, double>{};
  final _lastAge = <String, double>{};
  final _likeBonus = <String, double>{};
  final _artistScores = <String, double>{};
  final _skipPressure = <String, double>{};
  final _daypartCounts = <String, List<int>>{};
  final _artistEvents = <String, int>{};

  static double decay(double ageDays) =>
      pow(0.5, ageDays / halfLifeDays).toDouble();

  static int daypartOf(DateTime time) {
    final hour = time.hour;
    if (hour >= 5 && hour < 12) return 0;
    if (hour >= 12 && hour < 17) return 1;
    if (hour >= 17 && hour < 22) return 2;
    return 3;
  }

  void _observe(String id, String artist, double ageDays, double weight,
      {bool legacy = false}) {
    final decayed = weight * decay(ageDays);
    _scores.update(id, (value) => value + decayed, ifAbsent: () => decayed);
    if (artist.isNotEmpty) {
      _artistScores.update(artist, (value) => value + decayed,
          ifAbsent: () => decayed);
    }
    if (weight > 0) {
      _lifetime.update(id, (value) => value + weight, ifAbsent: () => weight);
      if (ageDays < 7) {
        _week.update(id, (value) => value + weight, ifAbsent: () => weight);
      }
      _lastAge.update(id, (value) => min(value, ageDays),
          ifAbsent: () => ageDays);
    } else if (artist.isNotEmpty && ageDays <= 30) {
      // One full skip counts as one; softer ones count for their share.
      final pressure = min(1.0, weight / skippedWeight) * decay(ageDays);
      _skipPressure.update(artist, (value) => value + pressure,
          ifAbsent: () => pressure);
    }
  }

  /// Decayed taste score; likes and the onboarding song add stable bonuses.
  double trackScore(String id) => (_scores[id] ?? 0) + (_likeBonus[id] ?? 0);

  /// Qualified plays in the last seven days, without decay.
  double weekScore(String id) => _week[id] ?? 0;

  /// All-time listening strength, ignoring recency.
  double lifetimeScore(String id) =>
      (_lifetime[id] ?? 0) + (_likeBonus[id] ?? 0);

  /// Days since the last qualified play, or null when never played.
  double? lastPlayedAgeDays(String id) => _lastAge[id];

  /// A track the listener has been skipping and never liked.
  bool isDisliked(String id) =>
      (_likeBonus[id] ?? 0) == 0 && (_scores[id] ?? 0) < -1.0;

  /// Decayed taste for an artist (never negative).
  double artistAffinity(String artistKey) =>
      max(0, _artistScores[artistKey] ?? 0);

  /// Recently skipped plays by this artist, decayed; zero when none.
  double skipPressure(String artistKey) => _skipPressure[artistKey] ?? 0;

  bool get hasDaypartEvidence => totalQualified >= daypartMinimumEvents;

  /// 0..[maxDaypartBoost]: how strongly this artist is played at this time
  /// of day. Only active once enough real listening exists.
  double daypartBoost(String artistKey) {
    if (!hasDaypartEvidence) return 0;
    final buckets = _daypartCounts[artistKey];
    final total = _artistEvents[artistKey] ?? 0;
    if (buckets == null || total < 3) return 0;
    return maxDaypartBoost * buckets[daypartOf(now)] / total;
  }

  /// Track ids ordered by decayed score, strongest first.
  List<String> rankedTrackIds() {
    final ids = _scores.keys.followedBy(_likeBonus.keys).toSet().toList();
    ids.sort((a, b) => trackScore(b).compareTo(trackScore(a)));
    return ids;
  }

  /// Artist keys ordered by decayed affinity, strongest first.
  List<String> rankedArtists() {
    final keys =
        _artistScores.keys.where((key) => artistAffinity(key) > 0).toList();
    keys.sort((a, b) => artistAffinity(b).compareTo(artistAffinity(a)));
    return keys;
  }
}

/// Stable 32-bit FNV-1a hash, independent of Dart's per-run string hashing,
/// so a day's rotation is the same on every launch.
int stableHash(String value) {
  var hash = 0x811c9dc5;
  for (final unit in value.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash;
}

String homeDayKey(DateTime time) =>
    '${time.year.toString().padLeft(4, '0')}-${time.month.toString().padLeft(2, '0')}-${time.day.toString().padLeft(2, '0')}';
