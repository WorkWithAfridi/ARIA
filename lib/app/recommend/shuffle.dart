import 'dart:math';

import '../../domain/domain.dart';

/// Shuffle that feels random: several real shuffles are drawn and the one
/// that plays recently heard songs latest and keeps artists apart wins.
/// Every song is still played exactly once.
abstract final class SmartShuffle {
  static const draws = 12;

  /// Songs heard longer ago than this count as fresh.
  static const recentHours = 72.0;

  /// [hoursSinceHeard] returns null for a song not heard lately.
  static List<Song> order(List<Song> songs, Random random,
      {double? Function(Song song)? hoursSinceHeard,
      String previousArtist = ''}) {
    if (songs.length < 3) return [...songs]..shuffle(random);
    final recency = {
      for (final song in songs)
        if (hoursSinceHeard?.call(song) case final hours?
            when hours < recentHours)
          song: 1 - hours / recentHours
    };
    List<Song>? best;
    var bestCost = double.infinity;
    for (var draw = 0; draw < draws; draw++) {
      final order = [...songs]..shuffle(random);
      final cost = _cost(order, recency, previousArtist);
      if (cost < bestCost) {
        best = order;
        bestCost = cost;
      }
    }
    return _separate(best!, previousArtist);
  }

  static double _cost(
      List<Song> order, Map<Song, double> recency, String previousArtist) {
    var cost = 0.0;
    var artist = previousArtist;
    for (var i = 0; i < order.length; i++) {
      final place = 1 - i / order.length;
      cost += (recency[order[i]] ?? 0) * place * 2;
      final next = homeArtistKey(order[i]);
      if (next.isNotEmpty && next == artist) cost += .5;
      artist = next;
    }
    return cost;
  }

  /// Moves a song that follows one by the same artist to the next place
  /// where it fits, or back to an earlier gap when the rest is all theirs.
  static List<Song> _separate(List<Song> order, String previousArtist) {
    String artistAt(int i) => i < 0
        ? previousArtist
        : i < order.length
            ? homeArtistKey(order[i])
            : '';
    for (var i = 0; i < order.length; i++) {
      final artist = artistAt(i);
      if (artist.isEmpty || artist != artistAt(i - 1)) continue;
      var moved = false;
      for (var j = i + 1; j < order.length; j++) {
        if (artistAt(j) == artist) continue;
        // Swapping must not create a new pair around j.
        if (artistAt(j - 1) == artist && j - 1 != i ||
            artistAt(j + 1) == artist) continue;
        final song = order[i];
        order[i] = order[j];
        order[j] = song;
        moved = true;
        break;
      }
      if (moved) continue;
      for (var j = i - 1; j >= 0; j--) {
        if (artistAt(j) == artist || artistAt(j - 1) == artist) continue;
        order.insert(j, order.removeAt(i));
        break;
      }
    }
    return order;
  }
}
