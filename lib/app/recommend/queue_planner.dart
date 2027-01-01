import 'dart:math';

import '../../domain/domain.dart';
import 'fusion.dart';
import 'identity.dart';
import 'ranker.dart';
import 'sequencer.dart';
import 'sound.dart';

/// What the engine needs to know about the listener to score a song. Plain
/// functions, so each surface can supply them from its own state.
class ListenerView {
  const ListenerView({
    required this.ranker,
    this.sessionFit = _zero,
    this.tasteFit = _zero,
    this.artistAffinity = _zero,
    this.memory = _zero,
    this.sessionReject = _zero,
    this.soundsRejected = _zero,
    this.skipPressure = _zero,
    this.daypart = _zero,
    this.shown = _zero,
    this.knows = _no,
    this.playsVersion = _no2,
    this.sound = _noSound,
  });
  final RecRanker ranker;

  /// Each returns 0..1.
  final double Function(Song) sessionFit,
      tasteFit,
      artistAffinity,
      memory,
      sessionReject,

      /// Closer to what was skipped in this session than to what played.
      soundsRejected,
      skipPressure,
      daypart,
      shown;

  /// The listener has played or liked this song.
  final bool Function(Song) knows;

  /// The listener plays this kind of version ("live", "slowed" …).
  final bool Function(String version) playsVersion;
  final SoundProfile? Function(Song) sound;

  static double _zero(Song _) => 0;
  static bool _no(Song _) => false;
  static bool _no2(String _) => false;
  static SoundProfile? _noSound(Song _) => null;

  bool familiar(Song song) => knows(song) || artistAffinity(song) > .1;

  /// The ranker's inputs for [song]. [position] is 0 (top) to 1.
  List<double> features(Song song,
      {double blend = 0,
      int lists = 0,
      bool provider = false,
      double similarArtist = 0,
      double position = 0}) {
    final x = List<double>.filled(RecFeature.count, 0);
    final affinity = artistAffinity(song).clamp(0.0, 1.0);
    x[RecFeature.bias] = 1;
    x[RecFeature.blend] = blend.clamp(0.0, 1.0);
    x[RecFeature.agreement] = lists <= 1 ? 0 : min(1, (lists - 1) / 3);
    x[RecFeature.sessionFit] = sessionFit(song).clamp(0.0, 1.0);
    x[RecFeature.tasteFit] = tasteFit(song).clamp(0.0, 1.0);
    x[RecFeature.artistAffinity] = affinity;
    x[RecFeature.memory] = memory(song).clamp(0.0, 1.0);
    x[RecFeature.sessionReject] =
        max(sessionReject(song), soundsRejected(song)).clamp(0.0, 1.0);
    x[RecFeature.skipPressure] = skipPressure(song).clamp(0.0, 1.0);
    x[RecFeature.daypart] = daypart(song).clamp(0.0, 1.0);
    x[RecFeature.newArtist] = affinity > 0 || knows(song) ? 0 : 1;
    x[RecFeature.version] =
        songVersions(song).any((version) => !playsVersion(version)) ? 1 : 0;
    x[RecFeature.shown] = shown(song).clamp(0.0, 1.0);
    x[RecFeature.provider] = provider ? 1 : 0;
    x[RecFeature.similarArtist] = similarArtist.clamp(0.0, 1.0);
    x[RecFeature.position] = position.clamp(0.0, 1.0);
    return x;
  }
}

/// A song the engine placed, with why.
class PlannedSong {
  const PlannedSong(
      {required this.song,
      required this.features,
      required this.source,
      required this.reason,
      required this.familiar,
      required this.explored,
      this.seed});
  final Song song;
  final List<double> features;
  final String source, reason;
  final bool familiar, explored;

  /// The song whose list vouched for it most.
  final Song? seed;
}

/// Everything one queue plan depends on.
class QueueRequest {
  const QueueRequest({
    required this.lists,
    required this.listener,
    required this.count,
    this.exclude = const {},
    this.hiddenSongs = const {},
    this.hiddenArtists = const {},
    this.recentArtists = const [],
    this.recentFamiliar = const [],
    this.familiarShare = .6,
    this.firstSlot = 0,
    this.afterSkip = false,
    this.incumbents = const {},
    this.previousSound,
    this.explore,
    this.playable,
  });
  final List<CandidateList> lists;
  final ListenerView listener;
  final int count;

  /// [songIdentity] of songs already queued, heard lately or dismissed.
  final Set<String> exclude;
  final Set<String> hiddenSongs, hiddenArtists;
  final List<String> recentArtists;
  final List<bool> recentFamiliar;
  final double familiarShare;
  final int firstSlot;
  final bool afterSkip;

  /// Song ids already in the queue, by place. They win near-ties so the
  /// list does not jump around for nothing.
  final Map<String, int> incumbents;
  final SoundProfile? previousSound;
  final String? Function(Set<String> sources, int slot)? explore;
  final bool Function(Song)? playable;
}

/// Candidates in, an ordered stretch of queue out. Pure: no clock, network
/// or state of its own.
abstract final class QueuePlanner {
  /// Candidates scored per plan. Songs further down the blend would not be
  /// reached anyway.
  static const poolSize = 300;
  static const incumbentBonus = .05;

  static List<PlannedSong> plan(QueueRequest request) {
    if (request.count <= 0) return const [];
    final listener = request.listener;
    bool usable(Song song) =>
        song.id.trim().isNotEmpty &&
        song.title.trim().isNotEmpty &&
        !request.hiddenSongs.contains(song.id) &&
        !request.hiddenArtists.contains(homeArtistKey(song)) &&
        !request.exclude.contains(songIdentity(song)) &&
        request.playable?.call(song) != false &&
        (song.isLocal || isSongLike(song));
    final blended = RankFusion.blend([
      for (final list in request.lists)
        CandidateList(list.key, list.songs.where(usable).toList(),
            source: list.source, seed: list.seed, weight: list.weight)
    ]).take(poolSize).toList();
    if (blended.isEmpty) return const [];
    // Agreement means several songs the listener played, not one song's
    // radio and its Related page.
    int voters(BlendedSong entry) => {
          for (final list in entry.votes)
            if (list.seed != null) list.seed!.id
        }.length;
    final scored = [
      for (final entry in blended)
        (
          entry: entry,
          voters: voters(entry),
          x: listener.features(entry.song,
              blend: entry.blend, lists: voters(entry))
        )
    ];
    final scores = [
      for (final row in scored) listener.ranker.score(row.x, RecSurface.queue)
    ];
    final high = scores.reduce(max), low = scores.reduce(min);
    final span = high - low;
    final ordered = Sequencer.order(
      [
        for (var i = 0; i < scored.length; i++)
          SequenceItem(
              value: scored[i],
              song: scored[i].entry.song,
              score: (span <= 0 ? .5 : (scores[i] - low) / span) +
                  (request.incumbents[scored[i].entry.song.id] == null
                      ? 0
                      : incumbentBonus),
              familiar: listener.familiar(scored[i].entry.song),
              source: scored[i].entry.strongest.source,
              safe: scored[i].voters > 1,
              sound: listener.sound(scored[i].entry.song))
      ],
      count: request.count,
      recentArtists: request.recentArtists,
      recentFamiliar: request.recentFamiliar,
      familiarShare: request.familiarShare,
      firstSlot: request.firstSlot,
      safeFirst: request.afterSkip,
      previousSound: request.previousSound,
      explore: request.explore,
    );
    return [
      for (var i = 0; i < ordered.length; i++)
        () {
          final item = ordered[i].item, row = item.value;
          final x = row.x..[RecFeature.position] = min(1, i / 20);
          final seed =
              row.entry.votes.where((list) => list.seed != null).firstOrNull;
          return PlannedSong(
              song: item.song,
              features: x,
              source: item.source,
              seed: seed?.seed,
              familiar: item.familiar,
              explored: ordered[i].explored,
              reason: reason(
                  explored: ordered[i].explored,
                  voters: row.voters,
                  seed: seed?.seed,
                  source: item.source,
                  knows: listener.knows(item.song)));
        }()
    ];
  }

  /// One honest sentence about why a song is in the queue.
  static String reason(
      {required bool explored,
      required int voters,
      required Song? seed,
      required String source,
      required bool knows}) {
    if (source == CandidateSource.offline) return 'Downloaded on this device';
    if (explored) {
      return seed == null
          ? 'Something new to try'
          : 'Something new, from music like ${seed.title}';
    }
    if (voters > 1) return 'Goes with $voters songs you picked or played';
    if (source == CandidateSource.library) {
      return 'One you know that fits what’s on';
    }
    if (source == CandidateSource.taste) return 'Close to what you’re playing';
    return seed == null ? 'Picked for you' : 'Similar to ${seed.title}';
  }
}
