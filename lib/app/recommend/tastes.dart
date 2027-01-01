import 'dart:math';

import 'taste_model.dart';

/// One of the listener's tastes: songs that belong together, with its own
/// direction in the taste model. Kept apart because their average fits none
/// of them (docs/RECOMMENDER.md §3).
class Taste {
  const Taste({
    required this.id,
    required this.name,
    required this.songs,
    required this.artists,
    required this.weight,
    this.vector,
    this.muted = false,
    this.renamed = false,
  });

  /// Stays the same while most of its songs do.
  final String id;

  /// The listener's name for it, or its strongest artists.
  final String name;

  /// Member song ids, strongest first.
  final List<String> songs;

  /// Artist keys by strength.
  final List<String> artists;

  /// Share of the listener's whole taste, 0..1.
  final double weight;
  final TasteVector? vector;

  /// Left out of mixes and suggestions.
  final bool muted;
  final bool renamed;

  Taste copyWith({String? name, bool? muted, bool? renamed}) => Taste(
      id: id,
      name: name ?? this.name,
      songs: songs,
      artists: artists,
      weight: weight,
      vector: vector,
      muted: muted ?? this.muted,
      renamed: renamed ?? this.renamed);

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'songs': songs.take(Tastes.savedSongs).toList(),
        if (muted) 'muted': true,
        if (renamed) 'renamed': true,
      };

  static Taste? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'], name = raw['name'], songs = raw['songs'];
    if (id is! String || name is! String || songs is! List) return null;
    return Taste(
        id: id,
        name: name,
        songs: songs.whereType<String>().toList(),
        artists: const [],
        weight: 0,
        muted: raw['muted'] == true,
        renamed: raw['renamed'] == true);
  }
}

class _Group {
  _Group(this.members);
  final Map<String, double> members;
  TasteVector? vector;
  Map<String, double> artists = {};
  double get weight => members.values.fold(0, (a, b) => a + b);
}

/// Groups what the listener likes into a few tastes.
abstract final class Tastes {
  static const maxTastes = 6, maxSongs = 120, savedSongs = 40;

  /// Cosine at which a song joins a group, and two groups become one. Chosen
  /// on mixed playlists: 2.5 of 3 tastes found, groups 89% pure.
  static const join = .2, merge = .3;

  /// When the clear groups hold less of the listening than this, there is
  /// really one taste, and the model only split it by detail.
  static const minCovered = .5;

  /// Groups smaller than this are noise, not a taste.
  static const minSongs = 3;

  /// [weights] holds taste strength by song id. Songs the model does not
  /// know join by artist. [previous] keeps ids, names and mutes stable.
  static List<Taste> group({
    required Map<String, double> weights,
    required TasteModel model,
    required String? Function(String id) artistOf,
    String Function(String artistKey)? artistName,
    List<Taste> previous = const [],
  }) {
    final ordered = weights.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) {
        final byWeight = b.value.compareTo(a.value);
        return byWeight != 0 ? byWeight : a.key.compareTo(b.key);
      });
    final groups = <_Group>[];
    final loose = <MapEntry<String, double>>[];
    void refresh(_Group group) {
      group.vector = model.centroid(group.members);
      group.artists = {};
      group.members.forEach((id, weight) {
        final artist = artistOf(id);
        if (artist == null || artist.isEmpty) return;
        group.artists
            .update(artist, (sum) => sum + weight, ifAbsent: () => weight);
      });
    }

    for (final entry in ordered.take(maxSongs)) {
      if (!model.knows(entry.key)) {
        loose.add(entry);
        continue;
      }
      _Group? best;
      var bestFit = join;
      for (final group in groups) {
        final fit = model.fit(entry.key, group.vector);
        if (fit >= bestFit) {
          bestFit = fit;
          best = group;
        }
      }
      if (best == null) {
        groups.add(best = _Group({}));
      }
      best.members[entry.key] = entry.value;
      refresh(best);
    }
    for (final entry in loose) {
      final artist = artistOf(entry.key) ?? '';
      if (artist.isEmpty) continue;
      final home = groups
              .where((group) => group.artists.containsKey(artist))
              .firstOrNull ??
          _Group({});
      if (home.members.isEmpty) groups.add(home);
      home.members[entry.key] = entry.value;
      refresh(home);
    }
    // Join the closest groups until they are clearly different and few.
    while (groups.length > 1) {
      var a = -1, b = -1;
      var closest = -2.0;
      for (var i = 0; i < groups.length; i++) {
        for (var j = i + 1; j < groups.length; j++) {
          final fit = TasteVector.cosine(groups[i].vector, groups[j].vector);
          if (fit > closest) (a, b, closest) = (i, j, fit);
        }
      }
      if (a < 0 || closest < merge) break;
      groups[a].members.addAll(groups.removeAt(b).members);
      refresh(groups[a]);
    }
    final all = groups.fold<double>(0, (sum, group) => sum + group.weight);
    final clear = groups
        .where((group) => group.members.length >= minSongs)
        .fold<double>(0, (sum, group) => sum + group.weight);
    if (groups.length > 1 && clear < all * minCovered) {
      final one = _Group({for (final group in groups) ...group.members});
      refresh(one);
      groups
        ..clear()
        ..add(one);
    }
    groups
      ..removeWhere((group) => group.members.length < minSongs)
      ..sort((a, b) => b.weight.compareTo(a.weight));
    final kept = groups.take(maxTastes).toList();
    final total = kept.fold<double>(0, (sum, group) => sum + group.weight);

    final free = [...previous];
    final result = <Taste>[];
    for (final group in kept) {
      final songs = group.members.keys.toList();
      final artists = group.artists.keys.toList()
        ..sort((a, b) => group.artists[b]!.compareTo(group.artists[a]!));
      // The earlier taste that shares the most songs is the same taste.
      Taste? same;
      var overlap = .25;
      for (final old in free) {
        final known = old.songs.toSet();
        final shared = songs.where(known.contains).length;
        final share = shared / max(1, min(known.length, songs.length));
        if (share > overlap) {
          overlap = share;
          same = old;
        }
      }
      if (same != null) free.remove(same);
      final name = same?.renamed == true
          ? same!.name
          : artists
              .take(2)
              .map((key) => artistName?.call(key) ?? key)
              .join(', ');
      result.add(Taste(
          id: same?.id ?? 'taste-${songs.first}',
          name: name.isEmpty ? 'Your mix' : name,
          songs: songs,
          artists: artists,
          weight: total <= 0 ? 0 : group.weight / total,
          vector: group.vector,
          muted: same?.muted ?? false,
          renamed: same?.renamed ?? false));
    }
    return result;
  }
}
