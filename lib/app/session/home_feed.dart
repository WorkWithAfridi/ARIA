part of '../app.dart';

/// A local projection of listening evidence, never a network request.
class HomeShelf {
  HomeShelf(this.title, this.hint, Iterable<Song> tracks)
      : tracks = List.unmodifiable(tracks);
  final String title, hint;
  final List<Song> tracks;
}

class HomeFeed {
  HomeFeed({
    required this.personalized,
    required Iterable<Song> quickPicks,
    Iterable<Song>? quickPickPlaylist,
    required Iterable<Song> mix,
    required Iterable<Song> discoveries,
    required Iterable<HomeShelf> shelves,
    Iterable<CollectionPreview> artists = const [],
    Iterable<CollectionPreview> collections = const [],
    Iterable<String> shown = const [],
    Map<String, List<double>> impressions = const {},
  })  : impressions = Map.unmodifiable(impressions),
        quickPicks = List.unmodifiable(quickPicks),
        quickPickPlaylist = List.unmodifiable(quickPickPlaylist ?? quickPicks),
        mix = List.unmodifiable(mix),
        discoveries = List.unmodifiable(discoveries),
        shelves = List.unmodifiable(shelves),
        artists = List.unmodifiable(artists),
        collections = List.unmodifiable(collections),
        shown = List.unmodifiable(shown);

  final bool personalized;
  final List<Song> quickPicks, quickPickPlaylist, mix, discoveries;
  final List<HomeShelf> shelves;
  final List<CollectionPreview> artists, collections;

  /// Identities of the songs this feed puts on screen (Quick picks and the
  /// first of each shelf). Used to rotate tomorrow's feed away from repeats.
  final List<String> shown;

  /// Ranker features of the suggestions (not familiar songs) on screen.
  final Map<String, List<double>> impressions;
}

/// What Home shows while a provider chip (a mood or activity) is selected.
class HomeChipPage {
  HomeChipPage(
      {Iterable<HomeShelf> shelves = const [],
      Iterable<CollectionPreview> artists = const [],
      Iterable<CollectionPreview> collections = const [],
      this.emptyMessage = 'Try another mood, or go back to All.'})
      : shelves = List.unmodifiable(shelves),
        artists = List.unmodifiable(artists),
        collections = List.unmodifiable(collections);
  final List<HomeShelf> shelves;
  final List<CollectionPreview> artists, collections;

  /// Shown when nothing survives; explains whether taste filtering was why.
  final String emptyMessage;
  bool get isEmpty =>
      shelves.isEmpty && artists.isEmpty && collections.isEmpty;
}

/// Splits "A, B & C feat. D" into lowercase artist names, plus the whole.
List<String> homeArtistParts(String artist) {
  final whole = artist.trim().toLowerCase();
  if (whole.isEmpty) return const [];
  final parts = whole
      .split(RegExp(r'\s*(?:,|;|&|\bfeat\.?\s|\bft\.?\s|\bx\b)\s*'))
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty);
  return {whole, ...parts}.toList();
}

extension HomeFeedSession on MusicSession {
  /// Songs for a chip built from the listener's own taste: their top artists'
  /// songs for that mood (a search such as "<artist> relax"), keeping only
  /// results that really are by that artist.
  Future<List<DiscoverySection>> _tasteChipSections(HomeChip chip) async {
    if (offline || !repository.isOnline) return const [];
    final profile = _listeningProfile(_clock());
    final hidden = library.state.hiddenArtists.keys.toSet();
    final names = {
      for (final song in catalog.state.tracks) homeArtistKey(song): song.artist
    };
    final artists = profile
        .rankedArtists()
        .where((key) => !hidden.contains(key) && key.length >= 2)
        .take(3)
        .toList();
    final sections = await Future.wait(artists.map((key) async {
      try {
        final results = await repository
            .search('$key ${chip.title}')
            .timeout(const Duration(seconds: 12));
        final wanted = homeArtistParts(key).toSet();
        final seen = <String>{};
        final songs = results
            .where((song) =>
                song.isStream &&
                homeArtistParts(song.artist).any(wanted.contains) &&
                seen.add(song.videoId ?? song.id))
            .take(12)
            .toList();
        if (songs.length < 3) return null;
        return DiscoverySection('taste-chip-${chip.params}-$key',
            '${chip.title} · ${names[key] ?? key}', songs);
      } catch (_) {
        return null;
      }
    }));
    return sections.whereType<DiscoverySection>().toList();
  }

  /// Keeps only what fits this listener. Songs must be by an artist they play,
  /// a similar artist the provider names, or an artist from related music of
  /// what they play; they are ordered familiar first. Provider order breaks
  /// ties. A listener with no history yet sees the provider's page unfiltered.
  HomeChipPage _computeChipPage(List<DiscoverySection> sections, DateTime now) {
    final profile = _listeningProfile(now);
    final hiddenTrackIds = library.state.hiddenTracks.keys.toSet();
    final hiddenArtistKeys = library.state.hiddenArtists.keys.toSet();
    String identity(Song song) => song.videoId?.trim().isNotEmpty == true
        ? song.videoId!.trim()
        : song.id;
    bool blocked(Song song) =>
        hiddenTrackIds.contains(song.id) ||
        hiddenArtistKeys.contains(homeArtistKey(song)) ||
        profile.isDisliked(song.id);
    // Taste: artists played (strongest), then similar artists, then artists
    // found in related music of the listener's top songs.
    final played = <String, double>{};
    for (final key in profile.rankedArtists().take(40)) {
      for (final part in homeArtistParts(key)) {
        played[part] = max(played[part] ?? 0, profile.artistAffinity(key));
      }
    }
    final topSeeds = profile.rankedTrackIds().take(8).toList();
    final similar = <String>{
      for (final id in topSeeds)
        for (final hit in _relatedArtistsBySeed[id] ?? const <SearchHit>[])
          ...homeArtistParts(hit.title)
    };
    final relatedSongIds = <String>{
      for (final id in topSeeds)
        for (final song in _relatedTracksBySeed[id] ?? const <Song>[]) song.id
    };
    final relatedArtists = <String>{
      for (final id in topSeeds)
        for (final song in _relatedTracksBySeed[id] ?? const <Song>[])
          ...homeArtistParts(homeArtistKey(song))
    };
    final hasTaste = played.isNotEmpty || similar.isNotEmpty;
    // 3 = an artist the listener plays, 2 = a similar artist, 1 = related
    // music, 0 = no connection to their listening.
    int tier(String artist, {String? songId}) {
      final parts = homeArtistParts(artist);
      if (parts.any((part) => (played[part] ?? 0) > 0)) return 3;
      if (parts.any(similar.contains)) return 2;
      if ((songId != null && relatedSongIds.contains(songId)) ||
          parts.any(relatedArtists.contains)) return 1;
      return 0;
    }

    double fit(Song song) =>
        tier(song.artist, songId: song.id) * 100 +
        homeArtistParts(homeArtistKey(song))
            .map((part) => played[part] ?? 0)
            .fold<double>(0, max)
            .clamp(0, 40) -
        min(40.0, 10 * max(0.0, profile.skipPressure(homeArtistKey(song)) - 1));
    final shelves = <HomeShelf>[];
    final artists = <String, CollectionPreview>{};
    final collections = <String, CollectionPreview>{};
    final tasteNames = [
      ...played.keys.where((name) => name.length >= 3),
      ...similar.where((name) => name.length >= 3)
    ];
    bool mentionsTaste(String text) {
      final lower = text.toLowerCase();
      return tasteNames.any(lower.contains);
    }

    var dropped = 0;
    for (final section in sections) {
      // Sections built from the listener's own artists are already theirs.
      final own = section.id.startsWith('taste-chip-');
      final seen = <String>{};
      final tracks = <Song>[];
      for (final song in section.tracks) {
        if (song.id.trim().isEmpty ||
            song.title.trim().isEmpty ||
            blocked(song) ||
            !seen.add(identity(song))) continue;
        if (hasTaste && !own && tier(song.artist, songId: song.id) == 0) {
          dropped++;
          continue;
        }
        tracks.add(song);
      }
      final order = {for (var i = 0; i < tracks.length; i++) tracks[i].id: i};
      if (!own) {
        tracks.sort((a, b) {
          final comparison = fit(b).compareTo(fit(a));
          return comparison != 0
              ? comparison
              : order[a.id]!.compareTo(order[b.id]!);
        });
      }
      if (tracks.isNotEmpty) {
        shelves.add(HomeShelf(
            section.title,
            own
                ? 'Songs by artists you play, for this mood.'
                : hasTaste
                    ? 'Only songs that fit what you listen to.'
                    : 'Picked for you.',
            tracks.take(30)));
      }
      for (final hit in section.artists) {
        final key = hit.title.trim().toLowerCase();
        if (key.isEmpty || hiddenArtistKeys.contains(key)) continue;
        final match = tier(hit.title);
        if (hasTaste && match == 0) continue;
        artists.putIfAbsent(
            key,
            () => CollectionPreview(
                id: 'artist:$key',
                kind: 'Artist',
                title: hit.title,
                hint: match == 3
                    ? 'From your listening & likes'
                    : hasTaste
                        ? 'Similar to your music'
                        : 'To explore',
                familiar: match == 3,
                providerId: hit.id,
                artworkUrl: hit.artworkUrl));
      }
      for (final hit in section.collections) {
        if (hasTaste &&
            !mentionsTaste(hit.title) &&
            !mentionsTaste(hit.subtitle)) continue;
        final key = '${hit.kind}:${hit.id}';
        collections.putIfAbsent(
            key,
            () => CollectionPreview(
                id: key,
                kind: hit.kind == 'album' ? 'Album' : 'Playlist',
                title: hit.title,
                hint: hasTaste ? 'Matches your artists' : 'To explore',
                familiar: false,
                providerId: hit.id,
                artworkUrl: hit.artworkUrl));
      }
    }
    return HomeChipPage(
        shelves: shelves,
        artists: artists.values.take(12),
        collections: collections.values.take(12),
        emptyMessage: hasTaste && dropped > 0
            ? 'Nothing in this mood matches your listening yet. Play a few more songs and it will.'
            : 'Try another mood, or go back to All.');
  }

  /// Related songs of [seeds], one from each in turn.
  /// Maximal marginal relevance over the top of [ranked]: each pick trades
  /// its score against how close it is to songs already picked. Songs the
  /// model does not know keep their place.
  static List<Song> spreadByTaste(
      TasteModel taste, List<Song> ranked, double Function(Song) score,
      {int window = 60, double lambda = .75}) {
    if (taste.isEmpty || ranked.length < 3) return ranked;
    final head = ranked.take(window).toList();
    final scores = {for (final song in head) song.id: score(song)};
    final low = scores.values.reduce(min), high = scores.values.reduce(max);
    final span = high - low;
    if (span <= 0) return ranked;
    double relevance(Song song) => (scores[song.id]! - low) / span;
    final picked = <Song>[];
    final left = [...head];
    while (left.isNotEmpty) {
      var best = 0;
      var bestValue = double.negativeInfinity;
      for (var i = 0; i < left.length; i++) {
        final song = left[i];
        var closest = 0.0;
        if (taste.knows(song.id)) {
          for (final other in picked) {
            closest = max(closest, taste.similarity(song.id, other.id));
          }
        }
        final value = lambda * relevance(song) - (1 - lambda) * closest;
        if (value > bestValue) {
          best = i;
          bestValue = value;
        }
      }
      picked.add(left.removeAt(best));
    }
    return [...picked, ...ranked.skip(window)];
  }

  /// A "Sounds like" shelf needs this many songs on each side.
  static const minVibeSongs = 4;

  /// Cosine a song needs to count as close to a playlist's vibe.
  static const minVibeFit = .35;

  /// The latest listening session as a taste direction: the last eight
  /// chosen listens, newer ones weighing more. Null without a model match.
  TasteVector? _sessionTaste(TasteModel taste) {
    final listens = playback.state.events
        .where((event) => event.qualified && !event.explore)
        .toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final weights = <String, double>{};
    for (var i = 0; i < min(8, listens.length); i++) {
      weights.update(listens[i].songId, (value) => value + 1 / (1 + i),
          ifAbsent: () => 1 / (1 + i));
    }
    return taste.centroid(weights);
  }

  Iterable<String> _interleavedRelated(List<Song> seeds) sync* {
    final lists = [
      for (final seed in seeds) _relatedTracksBySeed[seed.id] ?? const <Song>[]
    ];
    final longest = lists.fold<int>(0, (a, l) => max(a, l.length));
    for (var i = 0; i < longest; i++) {
      for (final list in lists) {
        if (i < list.length) yield list[i].id;
      }
    }
  }

  /// Pure projection of listening evidence at [now]; see [MusicSession.homeFeed]
  /// for the memoised accessor.
  HomeFeed _computeHomeFeed(DateTime now) {
    final startingSongOnly = tasteSeed != null &&
        playCounts.isEmpty &&
        recentlyPlayed.isEmpty &&
        likes.isEmpty;
    final seedCandidates = <String>{
      if (tasteSeed != null) tasteSeed!.id,
      ...homeSections
          .where((section) => section.id == 'taste-seed')
          .expand((section) => section.tracks)
          .map((song) => song.id),
      ...(_relatedTracksBySeed[tasteSeed?.id] ?? const <Song>[])
          .map((song) => song.id),
      // Further onboarding picks, then their radios taken in turn.
      ..._extraSeeds.map((song) => song.id),
      ..._interleavedRelated(_extraSeeds),
    };
    String identity(Song song) => song.videoId?.trim().isNotEmpty == true
        ? song.videoId!.trim()
        : song.id;
    String artist(Song song) => homeArtistKey(song);
    final profile = _listeningProfile(now);
    final hiddenTrackIds = library.state.hiddenTracks.keys.toSet();
    final hiddenArtistKeys = library.state.hiddenArtists.keys.toSet();
    final today = homeDayKey(now);
    final shownBefore = _recentShownCounts(now);
    int shownPenalty(Song song) => shownBefore[identity(song)] ?? 0;
    int dailyHash(Song song) => stableHash('$today|${identity(song)}');
    // Home draws candidates only from real evidence and typed sources, never
    // from the whole catalog: old search results must not become "discoveries".
    final poolIds = <String>{
      ...playCounts.keys,
      ...recentlyPlayed,
      ...likes,
      ...downloaded,
      ...playlistTracks.values.expand((ids) => ids),
      ...queue.map((song) => song.id),
      if (tasteSeed != null) tasteSeed!.id,
      ..._extraSeeds.map((song) => song.id),
      // The repository's own starting catalog (the demo library, for example).
      ...repository.tracks.map((song) => song.id),
      ...homeSections.expand((section) => section.tracks).map((s) => s.id),
      ..._relatedTracksBySeed.values
          .expand((tracks) => tracks)
          .map((s) => s.id),
    };
    bool hasEvidence(Song song) =>
        song.id == tasteSeed?.id ||
        (playCounts[song.id] ?? 0) > 0 ||
        recentlyPlayed.contains(song.id) ||
        likes.contains(song.id);
    bool blocked(Song song) =>
        hiddenTrackIds.contains(song.id) ||
        hiddenArtistKeys.contains(artist(song)) ||
        profile.isDisliked(song.id);
    final unique = <String, Song>{};
    for (final song in availableTracks) {
      if (!poolIds.contains(song.id)) continue;
      if (startingSongOnly && !seedCandidates.contains(song.id)) continue;
      if (blocked(song)) continue;
      if (song.id.trim().isEmpty ||
          song.title.trim().isEmpty ||
          offline && song.isStream) continue;
      final previous = unique[identity(song)];
      if (previous == null || !hasEvidence(previous) && hasEvidence(song)) {
        unique[identity(song)] = song;
      }
    }
    final available = unique.values.toList();
    final recentRank = {
      for (var i = 0; i < recentlyPlayed.length; i++) recentlyPlayed[i]: i
    };
    bool familiar(Song song) =>
        song.id == tasteSeed?.id ||
        (playCounts[song.id] ?? 0) > 0 ||
        recentRank.containsKey(song.id) ||
        likes.contains(song.id);
    // Decayed taste, nudged toward what the listener plays at this time of day.
    double familiarity(Song song) =>
        profile.trackScore(song.id) * (1 + profile.daypartBoost(artist(song)));
    // Ties fall back to source order, or to a stable per-day shuffle when
    // [rotate] is set so near-equal songs change from one day to the next.
    List<Song> ranked(Iterable<Song> tracks, num Function(Song) score,
        {bool rotate = false}) {
      final list = tracks.toList();
      final order = {for (var i = 0; i < list.length; i++) list[i].id: i};
      final scores = {for (final song in list) song.id: score(song)};
      return list
        ..sort((a, b) {
          if (rotate) {
            final band = (scores[b.id]! * 2)
                .round()
                .compareTo((scores[a.id]! * 2).round());
            if (band != 0) return band;
            final hash = dailyHash(a).compareTo(dailyHash(b));
            if (hash != 0) return hash;
          } else {
            final comparison = scores[b.id]!.compareTo(scores[a.id]!);
            if (comparison != 0) return comparison;
          }
          return order[a.id]!.compareTo(order[b.id]!);
        });
    }

    List<Song> diverse(Iterable<Song> tracks, int limit) {
      final counts = <String, int>{};
      final ids = <String>{};
      final result = <Song>[];
      for (final song in tracks) {
        final key = artist(song);
        if (key.isNotEmpty && (counts[key] ?? 0) >= 2) continue;
        if (!ids.add(identity(song))) continue;
        result.add(song);
        if (key.isNotEmpty) counts[key] = (counts[key] ?? 0) + 1;
        if (result.length == limit) break;
      }
      return result;
    }

    final familiarTracks = ranked(available.where(familiar), familiarity);
    // Quick picks lean on the last week, then fall back to long-term taste.
    final quickFamiliar = ranked(
        familiarTracks,
        (song) =>
            familiarity(song) +
            1.5 * profile.weekScore(song.id) -
            3 * shownPenalty(song),
        rotate: true);
    final affinity = <String, double>{};
    for (final song in familiarTracks) {
      final key = artist(song);
      if (key.isEmpty || affinity.containsKey(key)) continue;
      affinity[key] = profile.artistAffinity(key);
    }
    final relatedScores = <String, int>{};
    final relatedArtists = <String>{};
    for (final seed in familiarTracks.take(5)) {
      final weight = 12 + max(0, familiarity(seed) / 4).round();
      for (final song in _relatedTracksBySeed[seed.id] ?? const <Song>[]) {
        relatedScores.update(identity(song), (value) => value + weight,
            ifAbsent: () => weight);
        if (artist(song).isNotEmpty) relatedArtists.add(artist(song));
      }
    }
    // Artists the provider names as similar to what the listener plays.
    final similarArtists = <String>{
      for (final seed in familiarTracks.take(5))
        for (final hit in _relatedArtistsBySeed[seed.id] ?? const <SearchHit>[])
          hit.title.trim().toLowerCase()
    }..removeWhere((key) => key.isEmpty || hiddenArtistKeys.contains(key));
    num relatedArtistBoost(Song song) => similarArtists.contains(artist(song))
        ? 16
        : relatedArtists.contains(artist(song))
            ? 12
            : 0;
    // Repeatedly skipped artists fade out of discovery for a while.
    double skipPenalty(Song song) =>
        min(40.0, 10 * max(0.0, profile.skipPressure(artist(song)) - 1));
    // Learned closeness to the listener (docs/TASTE_ENGINE.md T1): mostly
    // long-term taste, partly the latest session.
    final taste = tasteModel;
    final sessionVector = taste.isEmpty ? null : _sessionTaste(taste);
    final tasteVector = taste.isEmpty
        ? null
        : TasteVector.blend(
            taste.centroid({
              for (final id in profile.rankedTrackIds().take(40))
                id: profile.trackScore(id)
            }),
            sessionVector,
            .7);
    double tasteFit(Song song) => max(0, taste.fit(song.id, tasteVector));
    // What the learned ranker sees (docs/TASTE_ENGINE.md T2), cached per song.
    final providerIds = {
      for (final section in homeSections)
        if (section.id != 'taste-seed')
          for (final song in section.tracks) identity(song)
    };
    final featureCache = <String, List<double>>{};
    List<double> features(Song song) =>
        featureCache.putIfAbsent(song.id, () {
          final x = List<double>.filled(RankFeature.count, 0);
          x[RankFeature.bias] = 1;
          x[RankFeature.tasteFit] = tasteFit(song);
          x[RankFeature.sessionFit] =
              max(0, taste.fit(song.id, sessionVector));
          x[RankFeature.related] =
              min(1, (relatedScores[identity(song)] ?? 0) / 60);
          x[RankFeature.similarArtist] = relatedArtistBoost(song) / 16;
          x[RankFeature.artistAffinity] =
              min(affinity[artist(song)] ?? 0, 40) / 40;
          x[RankFeature.skipPressure] =
              min(3.0, profile.skipPressure(artist(song))) / 3;
          x[RankFeature.daypart] = profile.daypartBoost(artist(song)) /
              ListeningProfile.maxDaypartBoost;
          x[RankFeature.shownBefore] = min(3, shownPenalty(song)) / 3;
          x[RankFeature.provider] =
              providerIds.contains(identity(song)) ? 1 : 0;
          x[RankFeature.known] = taste.knows(song.id) ? 1 : 0;
          return x;
        });
    final ranker = _homeLearning.ranker;
    double learned(Song song) => ranker.adjustment(features(song));
    double discoveryScore(Song song) =>
        (relatedScores[identity(song)] ?? 0) * 3 +
        24 * tasteFit(song) +
        relatedArtistBoost(song) +
        min(affinity[artist(song)] ?? 0, 40) +
        learned(song) -
        4 * shownPenalty(song) -
        skipPenalty(song);
    final rankedDiscoveries = ranked(
        available.where((song) => !familiar(song)), discoveryScore,
        rotate: true);
    // Spread the top of the list across the taste space, so a shelf is not
    // ten songs that all sound alike.
    final discoveries = [
      ...diverse(
          spreadByTaste(taste, rankedDiscoveries, discoveryScore), 30)
    ];
    final discoveryIds = discoveries.map(identity).toSet();
    discoveries.addAll(
        rankedDiscoveries.where((song) => discoveryIds.add(identity(song))));
    final targetedIds = homeSections
        .where((section) => section.id == 'taste-seed')
        .expand((section) => section.tracks)
        .map((song) => song.id)
        .toSet();
    final recommended = familiarTracks.isEmpty
        ? rankedDiscoveries
        : rankedDiscoveries
            .where((song) =>
                discoveryScore(song) > 0 || targetedIds.contains(song.id))
            .toList();
    // Give new songs space immediately, even when a listener has lots of history.
    final candidates = [
      for (var i = 0;
          i < max(quickFamiliar.length, recommended.length);
          i++) ...[
        if (i < quickFamiliar.length) quickFamiliar[i],
        if (i < recommended.length) recommended[i],
      ]
    ];
    final picks = diverse(candidates, 6);
    final pickIds = picks.map(identity).toSet();
    // Prefer artist variety, but do not discard useful songs just to enforce a
    // hard quota when the listener's taste or provider results are narrow.
    for (final song in candidates) {
      if (picks.length >= 6) break;
      if (pickIds.add(identity(song))) picks.add(song);
    }
    final used = picks.map(identity).toSet();
    final shelves = <HomeShelf>[];
    void shelf(String title, String hint, Iterable<Song> candidates,
        {int limit = 30, bool keepSource = false}) {
      final list = candidates.toList();
      // Source/explanation shelves keep their relevant songs: stripping tracks
      // shown in Quick picks would leave only generic entries in Trending.
      final tracks = diverse(
          keepSource
              ? list
              : list.where((song) => !used.contains(identity(song))),
          limit);
      final ids = tracks.map(identity).toSet();
      for (final song in list) {
        if (tracks.length >= 30) break;
        if (ids.add(identity(song))) tracks.add(song);
      }
      if (tracks.isEmpty) return;
      used.addAll(tracks.map(identity));
      shelves.add(HomeShelf(title, hint, tracks));
    }

    shelf('Jump back in', 'Your recent listening, ready when you are.',
        recentTracks.where((song) => available.contains(song)),
        limit: 30);
    double relevance(Song song) =>
        min(affinity[artist(song)] ?? 0, 40) * 2 +
        20 * tasteFit(song) +
        learned(song) +
        (relatedScores[identity(song)] ?? 0) +
        relatedArtistBoost(song) -
        2 * shownPenalty(song) -
        skipPenalty(song);
    final playable =
        availableTracks.where((song) => !blocked(song)).map(identity).toSet();
    List<Song> providerTracks(DiscoverySection section) => ranked(
        section.tracks.where((song) =>
            song.title.trim().isNotEmpty && playable.contains(identity(song))),
        relevance);
    bool isTrending(DiscoverySection section) =>
        section.id.startsWith('charts-') ||
        RegExp(r'trend|chart', caseSensitive: false).hasMatch(section.title);
    bool isNewMusic(DiscoverySection section) =>
        RegExp(r'new music|new release|fresh|new album', caseSensitive: false)
            .hasMatch(section.title);
    final provider = offline
        ? <DiscoverySection>[]
        : homeSections
            .where((section) =>
                section.id != 'taste-seed' &&
                section.tracks.isNotEmpty &&
                !section.title.toLowerCase().contains('quick pick'))
            .toList();
    final priority = provider
        .where((section) => isTrending(section) || isNewMusic(section))
        .take(3)
        .toList();
    for (final section in priority) {
      shelf(
          section.title,
          familiarTracks.isEmpty
              ? 'More music to explore.'
              : isTrending(section)
                  ? 'Trending picks, with familiar and related artists first.'
                  : 'New music, with familiar and related artists first.',
          providerTracks(section),
          limit: 30,
          keepSource: true);
    }
    final seedArtists = <String>{};
    if (!offline) {
      for (final seed in familiarTracks) {
        if (seedArtists.length >= 2) break;
        final relatedIds = (_relatedTracksBySeed[seed.id] ?? const <Song>[])
            .map(identity)
            .toSet();
        if (relatedIds.isEmpty ||
            artist(seed).isEmpty ||
            !seedArtists.add(artist(seed))) continue;
        shelf(
            'More like ${seed.title}',
            seed.id == tasteSeed?.id
                ? 'Inspired by the song you chose · ${seed.artist}'
                : likes.contains(seed.id)
                    ? 'Inspired by a track you liked · ${seed.artist}'
                    : 'From your listening · ${seed.artist}',
            discoveries.where((song) => relatedIds.contains(identity(song))),
            keepSource: true);
      }
    }
    // Playlists as vibes: songs the model places close to a playlist, newest
    // edited playlists first.
    if (!offline && !taste.isEmpty) {
      final ordered = [...playlists]..sort((a, b) =>
          library.metaFor(b).updatedAt.compareTo(library.metaFor(a).updatedAt));
      var vibes = 0;
      for (final name in ordered) {
        if (vibes >= 2) break;
        final ids = playlistTracks[name] ?? const <String>[];
        final known = ids.where(taste.knows).toList();
        if (known.length < minVibeSongs) continue;
        final vibe = taste.centroid({for (final id in known) id: 1});
        final inside = ids.toSet();
        final fits = <String, double>{};
        for (final song in available) {
          if (inside.contains(song.id)) continue;
          final fit = taste.fit(song.id, vibe);
          if (fit >= minVibeFit) {
            // Prefer songs the listener has not heard yet.
            fits[song.id] = fit - (familiar(song) ? .1 : 0);
          }
        }
        if (fits.length < minVibeSongs) continue;
        vibes++;
        shelf(
            'Sounds like $name',
            'Close to the vibe of your playlist.',
            ranked(available.where((song) => fits.containsKey(song.id)),
                (song) => fits[song.id]! - .05 * shownPenalty(song)),
            keepSource: true);
      }
    }
    if (!offline && familiarTracks.isNotEmpty) {
      shelf(
          'From artists you return to',
          'More music from artists in your listening and favorites.',
          ranked(
              available.where((song) =>
                  !familiar(song) && (affinity[artist(song)] ?? 0) > 0),
              relevance));
    }
    shelf(
        offline
            ? 'Saved for you'
            : familiarTracks.isEmpty
                ? 'Start exploring'
                : 'Discover something new',
        offline
            ? 'Music available on this device.'
            : familiarTracks.isEmpty
                ? 'Find a favorite. Your home will grow with your listening.'
                : 'Unplayed tracks, ranked by your artists and related music.',
        discoveries);
    // Loved songs that have been quiet for a month or more.
    final forgotten = familiarTracks.where((song) =>
        song.id != tasteSeed?.id &&
        !recentRank.containsKey(song.id) &&
        (likes.contains(song.id) || (playCounts[song.id] ?? 0) >= 2) &&
        (profile.lastPlayedAgeDays(song.id) ?? double.infinity) >= 30);
    shelf(
        'Forgotten favorites',
        'Songs you loved a while ago.',
        ranked(forgotten,
            (song) => profile.lifetimeScore(song.id) - 2 * shownPenalty(song),
            rotate: true));
    shelf('More from your library',
        'Favorites and familiar tracks worth another listen.', familiarTracks);
    if (!offline) {
      final rest =
          provider.where((section) => !priority.contains(section)).toList();
      double sectionScore(DiscoverySection section) => providerTracks(section)
          .take(6)
          .fold<double>(0, (sum, song) => sum + relevance(song));
      final sourceOrder = {for (var i = 0; i < rest.length; i++) rest[i].id: i};
      final sectionScores = {
        for (final section in rest) section.id: sectionScore(section)
      };
      rest.sort((a, b) {
        final score = sectionScores[b.id]!.compareTo(sectionScores[a.id]!);
        return score != 0
            ? score
            : sourceOrder[a.id]!.compareTo(sourceOrder[b.id]!);
      });
      for (final section in rest.take(5 - priority.length)) {
        shelf(
            section.title,
            familiarTracks.isEmpty
                ? 'More music to explore.'
                : 'More to explore, inspired by your listening.',
            providerTracks(section),
            keepSource: true);
      }
    }
    final mix = <Song>[];
    final mixIds = <String>{};
    for (var i = 0; i < max(picks.length, discoveries.length); i++) {
      for (final song in [
        if (i < picks.length) picks[i],
        if (i < discoveries.length) discoveries[i],
      ]) {
        if (mix.length < 30 && mixIds.add(identity(song))) mix.add(song);
      }
    }
    final browse = _homeBrowseItems(available, familiarTracks, discoveries);
    return HomeFeed(
        personalized: familiarTracks.isNotEmpty,
        quickPicks: picks,
        quickPickPlaylist: candidates.take(60),
        mix: mix,
        discoveries: discoveries,
        shelves: shelves,
        artists: browse.$1,
        collections: browse.$2,
        shown: {
          ...picks.map(identity),
          for (final shelf in shelves) ...shelf.tracks.take(8).map(identity),
        },
        // Suggestions on screen, for the learned ranker to hear back about.
        impressions: {
          for (final song in [
            ...picks,
            for (final shelf in shelves) ...shelf.tracks.take(8),
          ])
            if (!familiar(song)) song.id: features(song)
        });
  }

  (List<CollectionPreview>, List<CollectionPreview>) _homeBrowseItems(
      List<Song> available, List<Song> familiar, List<Song> discoveries) {
    String name(String value) => value.trim().toLowerCase();
    String? validId(String? id) => id?.trim().isNotEmpty == true ? id : null;
    final familiarIds = familiar.map((song) => song.id).toSet();
    final startingSongOnly = tasteSeed != null &&
        playCounts.isEmpty &&
        recentlyPlayed.isEmpty &&
        likes.isEmpty;
    final familiarArtists = familiar.map((song) => name(song.artist)).toSet();
    final artistGroups = <String, List<Song>>{};
    final albumGroups = <String, List<Song>>{};
    final playlistGroups = <String, List<Song>>{};
    // Listening order leads the candidates, followed by ranked discoveries.
    final ordered = <String, Song>{
      for (final song in [...familiar, ...discoveries, ...available])
        song.id: song
    }.values;
    for (final song in ordered) {
      if (song.artist.trim().isNotEmpty && !isPlaceholderArtist(song.artist)) {
        artistGroups.putIfAbsent(name(song.artist), () => []).add(song);
      }
      // A remote track's title is often an album fallback, not a real release.
      if (song.album.trim().isNotEmpty &&
          (!song.isStream || validId(song.providerAlbumId) != null)) {
        final key = song.isStream ? song.providerAlbumId! : song.albumId;
        albumGroups.putIfAbsent(key, () => []).add(song);
      }
      if (validId(song.providerPlaylistId) != null &&
          song.providerPlaylistName?.trim().isNotEmpty == true) {
        playlistGroups
            .putIfAbsent(song.providerPlaylistId!, () => [])
            .add(song);
      }
    }
    final artists = <String, CollectionPreview>{};
    final collections = <String, CollectionPreview>{};
    for (final entry in artistGroups.entries) {
      final track = entry.value.first;
      final known = familiarArtists.contains(entry.key);
      artists[entry.key] = CollectionPreview(
          id: 'artist:${entry.key}',
          kind: 'Artist',
          title: track.artist,
          hint: known
              ? startingSongOnly
                  ? 'From your starting song'
                  : 'From your listening & likes'
              : 'To explore',
          familiar: known,
          providerId: offline
              ? null
              : entry.value
                  .map((song) => validId(song.providerArtistId))
                  .whereType<String>()
                  .firstOrNull,
          tracks: entry.value);
    }
    for (final entry in albumGroups.entries) {
      final track = entry.value.first;
      final known = entry.value.any((song) => familiarIds.contains(song.id));
      collections['album:${entry.key}'] = CollectionPreview(
          id: 'album:${entry.key}',
          kind: 'Album',
          title: track.album,
          hint: known
              ? startingSongOnly
                  ? 'From your starting song'
                  : 'In your listening & likes'
              : 'To explore',
          familiar: known,
          tracks: entry.value,
          artworkUrl: track.artworkUrl,
          providerId: offline ? null : validId(track.providerAlbumId));
    }
    for (final entry in playlistGroups.entries) {
      final track = entry.value.first;
      final known = entry.value.any((song) => familiarIds.contains(song.id));
      collections['playlist:${entry.key}'] = CollectionPreview(
          id: 'playlist:${entry.key}',
          kind: 'Playlist',
          title: track.providerPlaylistName!,
          familiar: known,
          hint: known
              ? startingSongOnly
                  ? 'From your starting song'
                  : 'In your listening & likes'
              : 'To explore',
          providerId: offline ? null : entry.key,
          tracks: entry.value);
    }
    for (final title in playlists) {
      final tracks = tracksForPlaylist(title)
          .where((song) => available.contains(song))
          .toList();
      if (offline && tracks.isEmpty) continue;
      final key = 'local-playlist:${playlistIds[title] ?? title}';
      collections[key] = CollectionPreview(
          id: key,
          kind: 'Playlist',
          title: title,
          hint: 'Your library',
          familiar: true,
          tracks: tracks);
    }
    if (!offline) {
      // Typed search results first, then the provider's own recommendations:
      // Home shelf artists and playlists, and each familiar song's Related
      // page (similar artists, albums and playlists).
      final hiddenArtistKeys = library.state.hiddenArtists.keys.toSet();
      final items = [
        ...catalog.state.discoveryItems,
        ...homeSections.expand((section) => section.artists),
        ...homeSections.expand((section) => section.collections),
        for (final seed in familiar.take(5)) ...[
          ...?_relatedArtistsBySeed[seed.id],
          ...?_relatedCollectionsBySeed[seed.id],
        ],
      ];
      for (final item in items) {
        if (validId(item.id) == null || item.title.trim().isEmpty) continue;
        if (item.kind == 'artist' && hiddenArtistKeys.contains(name(item.title))) {
          continue;
        }
        if (item.kind == 'artist') {
          final key = name(item.title);
          final previous = artists[key];
          final known = familiarArtists.contains(key);
          artists[key] = CollectionPreview(
              id: 'artist:$key',
              kind: 'Artist',
              title: item.title,
              hint: known
                  ? startingSongOnly
                      ? 'From your starting song'
                      : 'From your listening & likes'
                  : 'To explore',
              familiar: known,
              providerId: item.id,
              artworkUrl: item.artworkUrl ?? previous?.artworkUrl,
              tracks: previous?.tracks ?? const []);
        } else if (item.kind == 'album' || item.kind == 'playlist') {
          final key = '${item.kind}:${item.id}';
          final previous = collections[key];
          collections[key] = CollectionPreview(
              id: key,
              kind: item.kind == 'album' ? 'Album' : 'Playlist',
              title: item.title,
              hint: previous?.hint ?? 'To explore',
              familiar: previous?.familiar ?? false,
              providerId: item.id,
              artworkUrl: item.artworkUrl ?? previous?.artworkUrl,
              tracks: previous?.tracks ?? const []);
        }
      }
    }
    List<CollectionPreview> alternate(
        Iterable<CollectionPreview> first, Iterable<CollectionPreview> second) {
      final a = first.toList(), b = second.toList();
      return [
        for (var i = 0; i < max(a.length, b.length); i++) ...[
          if (i < a.length) a[i],
          if (i < b.length) b[i],
        ]
      ];
    }

    List<CollectionPreview> balanced(Iterable<CollectionPreview> items) =>
        alternate(items.where((item) => item.kind == 'Album'),
            items.where((item) => item.kind == 'Playlist'));
    return (
      alternate(artists.values.where((item) => item.familiar),
          artists.values.where((item) => !item.familiar)).take(8).toList(),
      alternate(balanced(collections.values.where((item) => item.familiar)),
              balanced(collections.values.where((item) => !item.familiar)))
          .take(8)
          .toList(),
    );
  }
}
