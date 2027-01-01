import 'dart:math';

import '../../domain/domain.dart';
import 'sound.dart';

/// A scored candidate on its way into an order.
class SequenceItem<T> {
  const SequenceItem(
      {required this.value,
      required this.song,
      required this.score,
      required this.familiar,
      required this.source,
      this.safe = false,
      this.sound});
  final T value;
  final Song song;

  /// 0..1 within the pool.
  final double score;

  /// A song the listener knows, or by an artist they play.
  final bool familiar;
  final String source;

  /// A good answer to a skip: several lists agree on it.
  final bool safe;
  final SoundProfile? sound;
}

/// Orders candidates one place at a time, weighing each song's score against
/// what was just placed (docs/RECOMMENDER.md §5.6).
abstract final class Sequencer {
  /// One place in this many goes to something the scores would not pick.
  static const exploreEvery = 8, exploreOffset = 5;

  /// How hard a missing share of familiar (or new) songs pulls. Strong
  /// enough that Familiar and Discover are clearly different queues.
  static const familiarPull = .9;
  static const artistPenalty = .12;

  /// How much a jump in sound costs. Small: it settles near-ties only.
  static const soundPenalty = .08;

  /// [recentArtists] are the artists just before the first place, oldest
  /// first. [firstSlot] is how many places were filled earlier in this run,
  /// so exploration keeps its rhythm across re-rankings. [explore] chooses
  /// the source for an exploration place.
  static List<({SequenceItem<T> item, bool explored})> order<T>(
    List<SequenceItem<T>> pool, {
    required int count,
    List<String> recentArtists = const [],
    List<bool> recentFamiliar = const [],
    double familiarShare = .6,
    int firstSlot = 0,
    bool safeFirst = false,
    SoundProfile? previousSound,
    String? Function(Set<String> sources, int slot)? explore,
  }) {
    final left = [...pool]..sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        return byScore != 0 ? byScore : a.song.id.compareTo(b.song.id);
      });
    final artists = recentArtists.length > 9
        ? recentArtists.sublist(recentArtists.length - 9)
        : [...recentArtists];
    final familiarWindow = [...recentFamiliar];
    var sound = previousSound;
    final placed = <({SequenceItem<T> item, bool explored})>[];

    int within(String artist, int window) => artist.isEmpty
        ? 0
        : artists.reversed.take(window).where((a) => a == artist).length;
    bool strict(String artist) =>
        within(artist, 1) == 0 && within(artist, 9) < 2;
    bool relaxed(String artist) =>
        within(artist, 2) < 2 && within(artist, 9) < 3;

    while (placed.length < count && left.isNotEmpty) {
      final slot = firstSlot + placed.length;
      final wantsExplore = explore != null &&
          slot % exploreEvery == exploreOffset &&
          !(safeFirst && placed.isEmpty);
      SequenceItem<T>? pick;
      var explored = false;
      if (wantsExplore) {
        final fresh = left
            .where((x) => !x.familiar && strict(homeArtistKey(x.song)))
            .toList();
        final source = fresh.isEmpty
            ? null
            : explore({for (final x in fresh) x.source}, slot);
        // Past the obvious choices: the scores already cover those.
        final arm = fresh.where((x) => x.source == source).toList();
        if (arm.isNotEmpty) {
          pick = arm[min(arm.length - 1, arm.length ~/ 4)];
          explored = true;
        }
      }
      if (pick == null) {
        final recent = familiarWindow.length > 10
            ? familiarWindow.sublist(familiarWindow.length - 10)
            : familiarWindow;
        final share = recent.isEmpty
            ? familiarShare
            : recent.where((f) => f).length / recent.length;
        // Positive when familiar songs are due.
        final due = (familiarShare - share).clamp(-.6, .6);
        for (final allowed in [strict, relaxed]) {
          var best = double.negativeInfinity;
          for (final item in left) {
            final artist = homeArtistKey(item.song);
            if (!allowed(artist)) continue;
            var value = item.score +
                familiarPull * (item.familiar ? due : -due) -
                artistPenalty * within(artist, 9);
            if (safeFirst && placed.isEmpty) {
              value += (item.safe ? .3 : 0) + (item.familiar ? .15 : 0);
            }
            if (sound != null && item.sound != null) {
              value -= soundPenalty * sound.distanceTo(item.sound!);
            }
            if (value > best) {
              best = value;
              pick = item;
            }
          }
          if (pick != null) break;
        }
        // Only one artist is left. Better that than silence, but the rest
        // waits in the pool for company.
        if (pick == null) {
          if (placed.isNotEmpty) break;
          pick = left.first;
        }
      }
      left.remove(pick);
      placed.add((item: pick, explored: explored));
      artists.add(homeArtistKey(pick.song));
      familiarWindow.add(pick.familiar);
      sound = pick.sound ?? sound;
    }
    return placed;
  }
}
