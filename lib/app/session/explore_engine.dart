part of '../app.dart';

/// Where an Explore candidate came from. Each source is an "arm" whose share of
/// the feed is learned from how the listener reacts (see [ExploreArmStats]).
enum ExploreArm {
  /// Radio from long-term favourites.
  radio,

  /// Radio from songs liked or listened to in this Explore session.
  session,

  /// Top songs of artists the provider says are related.
  related,

  /// Provider mood and genre pages.
  mood,

  /// Charts, trending and new releases.
  fresh,

  /// Songs by artists the listener follows.
  following,
}

/// Which slice of the feed the listener asked for.
enum ExploreMode {
  forYou('For you'),
  fresh('Fresh'),
  mood('Right now'),
  following('Following');

  const ExploreMode(this.label);
  final String label;
}

/// A Beta(α, β) estimate of how often an arm's cards land. Thompson sampling
/// draws from it, so good arms get more slots and weak ones still get tried.
class ExploreArmStats {
  ExploreArmStats({this.alpha = 1, this.beta = 1, int? updatedAt})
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

  static ExploreArmStats? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final a = raw['a'], b = raw['b'];
    if (a is! num || b is! num || a < 1 || b < 1) return null;
    return ExploreArmStats(
        alpha: a.toDouble(),
        beta: b.toDouble(),
        updatedAt: (raw['t'] as num?)?.toInt());
  }
}

/// A song offered by a source, before filtering and ranking.
class ExploreCandidate {
  const ExploreCandidate(this.song, this.arm,
      {required this.reason, this.seedId, this.strength = .5});
  final Song song;
  final ExploreArm arm;

  /// Shown on the card ("Because you like …").
  final String reason;
  final String? seedId;

  /// 0..1: how strongly the source vouches for it (rank within a radio list,
  /// the seed's own score, how many sources produced it).
  final double strength;

  ExploreCandidate merged(ExploreCandidate other) => ExploreCandidate(song, arm,
      reason: reason,
      seedId: seedId,
      strength: min(1, max(strength, other.strength) + .25));
}

/// One screen of the feed.
class ExploreCard {
  const ExploreCard(this.song, this.arm,
      {required this.reason, this.seedId, this.score = 0, this.start});
  final Song song;
  final ExploreArm arm;
  final String reason;
  final String? seedId;
  final double score;

  /// Where the clip starts (the hook); null until it is known.
  final Duration? start;

  ExploreCard withStart(Duration value) => ExploreCard(song, arm,
      reason: reason, seedId: seedId, score: score, start: value);
}

/// Everything ranking needs to know about the listener and this session.
class ExploreContext {
  ExploreContext({
    required this.profile,
    required this.nowMs,
    this.mode = ExploreMode.forYou,
    this.hiddenTracks = const {},
    this.hiddenArtists = const {},
    this.seen = const {},
    this.known = const {},
    this.followedArtists = const {},
    this.recent = const [],
    this.sessionArtists = const {},
    this.sessionSeeds = const {},
    this.sessionSkippedArtists = const {},
    this.armBonus = const {},
  });
  final ListeningProfile profile;
  final int nowMs;
  final ExploreMode mode;
  final Set<String> hiddenTracks, hiddenArtists;

  /// Song identity → when it was last shown in Explore.
  final Map<String, int> seen;

  /// Songs the listener has already played or liked.
  final Set<String> known;
  final Set<String> followedArtists;

  /// Cards already in the feed, newest last (for spacing rules).
  final List<ExploreCard> recent;

  /// Artist key → 0..1 strength of this session's positive reactions.
  final Map<String, double> sessionArtists;
  final Set<String> sessionSeeds;
  final Set<String> sessionSkippedArtists;

  /// Per-arm Thompson samples for this refill.
  final Map<ExploreArm, double> armBonus;
}

/// Pure ranking for Explore: filters, scores, spacing and learning signals.
/// No I/O, so every rule is unit-tested.
abstract final class ExploreEngine {
  static const seenCooldown = Duration(days: 30);
  static const artistSpacing = 5;
  static const maxSameSeedRun = 3;
  static const knownShareLimit = .3;
  static const defaultClip = Duration(seconds: 30);

  static final _variant = RegExp(
      r'\s*[\(\[][^\)\]]*(sped ?up|slowed|reverb|nightcore|8d|lyrics?|lyric video|official( music)? video|audio|visuali[sz]er|remaster(ed)?)[^\)\]]*[\)\]]',
      caseSensitive: false);
  static final _notASong = RegExp(
      r'(full album|podcast|episode|\blive stream\b|1 hour|10 hours|\bhour loop\b|mix 20\d\d|compilation|playlist)',
      caseSensitive: false);

  /// Title and artist without "sped up", "lyrics" and similar tails, so
  /// variants of one song count as one.
  static String identity(Song song) {
    final title = song.title
        .replaceAll(_variant, '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .toLowerCase();
    return '$title|${homeArtistKey(song)}';
  }

  /// A playable song of normal length, not a podcast, mix or loop.
  static bool isSongLike(Song song) {
    if (!song.isStream && song.videoId == null && song.duration <= 0) {
      return false;
    }
    if (song.title.trim().isEmpty) return false;
    if (song.duration > 0 && (song.duration < 60 || song.duration > 600)) {
      return false;
    }
    final type = song.musicVideoType?.toLowerCase() ?? '';
    if (type.contains('podcast') || type.contains('episode')) return false;
    return !_notASong.hasMatch(song.title);
  }

  /// Drops hidden, recently seen, duplicate and non-song candidates and the
  /// ones the current mode excludes. Duplicates merge their strength.
  static List<ExploreCandidate> filter(
      Iterable<ExploreCandidate> candidates, ExploreContext context) {
    final byIdentity = <String, ExploreCandidate>{};
    final inFeed = {for (final card in context.recent) identity(card.song)};
    final cooldown = seenCooldown.inMilliseconds;
    for (final candidate in candidates) {
      final song = candidate.song;
      final artist = homeArtistKey(song);
      if (!isSongLike(song)) continue;
      if (context.hiddenTracks.contains(song.id)) continue;
      if (artist.isNotEmpty && context.hiddenArtists.contains(artist)) continue;
      final key = identity(song);
      if (inFeed.contains(key)) continue;
      final shown = context.seen[key];
      if (shown != null && context.nowMs - shown < cooldown) continue;
      switch (context.mode) {
        case ExploreMode.fresh:
          if (context.known.contains(song.id) ||
              context.profile.artistAffinity(artist) > 0 ||
              context.followedArtists.contains(artist)) continue;
        case ExploreMode.following:
          if (!context.followedArtists.contains(artist)) continue;
        case ExploreMode.mood:
          if (candidate.arm != ExploreArm.mood) continue;
        case ExploreMode.forYou:
          break;
      }
      final existing = byIdentity[key];
      byIdentity[key] =
          existing == null ? candidate : existing.merged(candidate);
    }
    return byIdentity.values.toList();
  }

  /// The ranking score: source strength, taste and this session's momentum,
  /// minus skips and fatigue, plus the arm's learned share.
  static double score(ExploreCandidate candidate, ExploreContext context,
      {double maxAffinity = 1}) {
    final song = candidate.song;
    final artist = homeArtistKey(song);
    final profile = context.profile;
    final affinity = maxAffinity <= 0
        ? 0.0
        : (profile.artistAffinity(artist) / maxAffinity).clamp(0.0, 1.0);
    // Known artists help, but a capped amount: Explore is for new music.
    final taste = context.mode == ExploreMode.fresh ? 0.0 : min(affinity, .6);
    var momentum = context.sessionArtists[artist] ?? 0;
    if (candidate.seedId != null &&
        context.sessionSeeds.contains(candidate.seedId)) {
      momentum += .5;
    }
    final daypart =
        profile.daypartBoost(artist) / ListeningProfile.maxDaypartBoost;
    final fresh = candidate.arm == ExploreArm.fresh ? 1.0 : 0.0;
    final skips = min(profile.skipPressure(artist), 2.0) +
        (context.sessionSkippedArtists.contains(artist) ? 1.0 : 0.0);
    final recentArtists = context.recent.reversed
        .take(8)
        .map((card) => homeArtistKey(card.song))
        .toSet();
    final fatigue = recentArtists.contains(artist) ? 1.0 : 0.0;
    final known = context.known.contains(song.id) ? .4 : 0.0;
    return 1.0 * candidate.strength +
        .6 * taste +
        .8 * min(momentum, 1.5) +
        .3 * daypart +
        .2 * fresh +
        .5 * (context.armBonus[candidate.arm] ?? .5) -
        1.0 * skips -
        .7 * fatigue -
        known;
  }

  /// Ranks [candidates] into at most [take] cards. Greedy maximal marginal
  /// relevance keeps neighbours different; hard rules space out artists and
  /// seeds and keep most cards new to the listener.
  static List<ExploreCard> rank(
      Iterable<ExploreCandidate> candidates, ExploreContext context,
      {int take = 10}) {
    final pool = filter(candidates, context);
    if (pool.isEmpty || take <= 0) return const [];
    var maxAffinity = 0.0;
    for (final candidate in pool) {
      maxAffinity = max(maxAffinity,
          context.profile.artistAffinity(homeArtistKey(candidate.song)));
    }
    final scored = [
      for (final candidate in pool)
        (candidate, score(candidate, context, maxAffinity: maxAffinity))
    ]..sort((a, b) {
        final order = b.$2.compareTo(a.$2);
        return order != 0 ? order : a.$1.song.id.compareTo(b.$1.song.id);
      });
    final chosen = <ExploreCard>[];
    final timeline = [...context.recent];
    var knownCount =
        context.recent.where((c) => context.known.contains(c.song.id)).length;
    final remaining = [...scored];
    while (chosen.length < take && remaining.isNotEmpty) {
      (ExploreCandidate, double)? best;
      var bestValue = double.negativeInfinity;
      for (final entry in remaining) {
        if (!_allowed(entry.$1, timeline, context, knownCount)) continue;
        final value = entry.$2 - .6 * _similarity(entry.$1, timeline);
        if (value > bestValue) {
          bestValue = value;
          best = entry;
        }
      }
      if (best == null) break;
      remaining.remove(best);
      final card = ExploreCard(best.$1.song, best.$1.arm,
          reason: best.$1.reason, seedId: best.$1.seedId, score: best.$2);
      chosen.add(card);
      timeline.add(card);
      if (context.known.contains(card.song.id)) knownCount++;
    }
    return chosen;
  }

  static bool _allowed(ExploreCandidate candidate, List<ExploreCard> timeline,
      ExploreContext context, int knownCount) {
    final artist = homeArtistKey(candidate.song);
    final window = timeline.reversed.take(artistSpacing - 1);
    if (artist.isNotEmpty &&
        window.any((card) => homeArtistKey(card.song) == artist)) {
      return false;
    }
    final seed = candidate.seedId;
    if (seed != null) {
      final tail = timeline.reversed.take(maxSameSeedRun).toList();
      if (tail.length == maxSameSeedRun &&
          tail.every((card) => card.seedId == seed)) {
        return false;
      }
    }
    if (context.known.contains(candidate.song.id)) {
      final total = timeline.length + 1;
      if ((knownCount + 1) / total > knownShareLimit && total > 3) {
        return false;
      }
    }
    return true;
  }

  static double _similarity(
      ExploreCandidate candidate, List<ExploreCard> timeline) {
    var similarity = 0.0;
    final artist = homeArtistKey(candidate.song);
    for (final card in timeline.reversed.take(4)) {
      var s = 0.0;
      if (homeArtistKey(card.song) == artist) s += 1;
      if (candidate.seedId != null && card.seedId == candidate.seedId) s += .5;
      if (card.arm == candidate.arm) s += .2;
      similarity = max(similarity, s);
    }
    return similarity;
  }

  /// Picks the arm to fetch from next by Thompson sampling over [stats].
  static ExploreArm pickArm(Map<ExploreArm, ExploreArmStats> stats,
      Iterable<ExploreArm> available, Random random) {
    ExploreArm? best;
    var bestDraw = -1.0;
    for (final arm in available) {
      final draw = (stats[arm] ?? ExploreArmStats()).sample(random);
      if (draw > bestDraw) {
        bestDraw = draw;
        best = arm;
      }
    }
    return best ?? ExploreArm.radio;
  }

  /// How much a reaction says "more like this", from 0 to 1.
  static double reward(
      {required Duration listened,
      Duration clip = defaultClip,
      bool liked = false,
      bool followed = false,
      bool saved = false,
      bool playedFull = false,
      bool replayed = false,
      bool rejected = false}) {
    if (rejected) return 0;
    if (liked || followed || saved || playedFull || replayed) return 1;
    final seconds = listened.inMilliseconds / 1000;
    if (seconds < 3) return 0;
    if (seconds < 10) return .25;
    if (seconds >= 20 || listened >= clip - const Duration(seconds: 1)) {
      return .75;
    }
    return .5;
  }

  /// A clip start from synced lyrics: the first appearance of the most
  /// repeated line (usually the chorus), one line early so it lands cleanly.
  static Duration? chorusStart(List<({Duration at, String text})> lines,
      {int durationSeconds = 0}) {
    if (lines.length < 6) return null;
    String norm(String text) => text
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\u00C0-\uFFFF ]'), '')
        .trim();
    final counts = <String, int>{};
    for (final line in lines) {
      final key = norm(line.text);
      if (key.length < 6) continue;
      counts.update(key, (v) => v + 1, ifAbsent: () => 1);
    }
    if (counts.isEmpty) return null;
    final top = counts.entries.reduce((a, b) => b.value > a.value ? b : a);
    if (top.value < 2) return null;
    final end = durationSeconds > 0 ? durationSeconds * 1000 : 1 << 30;
    for (var i = 0; i < lines.length; i++) {
      if (norm(lines[i].text) != top.key) continue;
      final at = lines[max(0, i - 1)].at;
      // Skip a repeat in the intro; the chorus proper comes later.
      if (at.inSeconds < 15) continue;
      if (at.inMilliseconds + 20000 > end) break;
      return at;
    }
    return null;
  }

  /// About 30% in, kept clear of the intro and the ending.
  static Duration fallbackStart(int durationSeconds) {
    if (durationSeconds <= 0) return const Duration(seconds: 30);
    final latest = max<int>(0, durationSeconds - 35);
    final at = (durationSeconds * .3)
        .round()
        .clamp(min<int>(20, latest), latest)
        .toInt();
    return Duration(seconds: at);
  }

  /// A clip start that leaves room for the whole clip before the end.
  static Duration clampStart(Duration start, int durationSeconds,
      {Duration clip = defaultClip}) {
    if (durationSeconds <= 0) return start;
    final latest = max(0, durationSeconds * 1000 - clip.inMilliseconds - 2000);
    return Duration(milliseconds: start.inMilliseconds.clamp(0, latest));
  }
}
