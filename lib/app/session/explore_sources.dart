part of '../app.dart';

/// Seeds for one refill: long-term taste and this session's reactions.
class ExploreSeeds {
  const ExploreSeeds(
      {this.longTerm = const [],
      this.session = const [],
      this.following = const [],
      this.daypart = const [],
      this.isKnownArtist = _none});

  static bool _none(String _) => false;

  /// Favourite songs with their taste weight (strongest first).
  final List<(Song, double)> longTerm;

  /// Favourites you play at this time of day, strongest first.
  final List<(Song, double)> daypart;

  /// True for an artist already in the listener's profile.
  final bool Function(String artistKey) isKnownArtist;

  /// Explore cards the listener reacted well to, newest last.
  final List<Song> session;
  final List<SavedCollection> following;

  bool get isEmpty => longTerm.isEmpty && session.isEmpty;
}

/// Fetches Explore candidates from the provider, one arm at a time. Every
/// source is YouTube Music through the existing repository contracts, so it
/// costs nothing and every result is a playable song. Every arm starts from
/// the listener's own songs or followed artists: nothing comes from charts,
/// trending or regional pages. Demo mode uses the local catalogue.
class ExploreSources {
  ExploreSources(this.repository, {required this.register});
  final MusicRepository repository;
  final void Function(Iterable<Song>) register;

  static const timeout = Duration(seconds: 12);
  final _radioTokens = <String, String?>{};

  bool get _demo => !repository.isOnline;

  /// Arms that can produce anything for these seeds.
  Set<ExploreArm> available(ExploreSeeds seeds) => {
        if (seeds.longTerm.isNotEmpty || _demo) ExploreArm.radio,
        if (seeds.session.isNotEmpty) ExploreArm.session,
        if (seeds.longTerm.isNotEmpty &&
            (repository is RelatedPageRepository || _demo))
          ExploreArm.related,
        if (seeds.longTerm.isNotEmpty || _demo) ExploreArm.mood,
        if (seeds.longTerm.isNotEmpty &&
                repository is RelatedPageRepository &&
                repository is ProviderCollectionRepository ||
            _demo)
          ExploreArm.fresh,
        if (seeds.following.isNotEmpty &&
            (repository is ProviderCollectionRepository || _demo))
          ExploreArm.following,
      };

  Future<List<ExploreCandidate>> fetch(
      ExploreArm arm, ExploreSeeds seeds, Random random) async {
    try {
      final result = await _fetch(arm, seeds, random).timeout(timeout);
      register(result.map((c) => c.song));
      return result;
    } catch (_) {
      // One failing source never stops the feed; the next refill tries again.
      return const [];
    }
  }

  Future<List<ExploreCandidate>> _fetch(
      ExploreArm arm, ExploreSeeds seeds, Random random) async {
    if (_demo) return _demoCandidates(arm, seeds, random);
    switch (arm) {
      case ExploreArm.radio:
        final seed = _pickWeighted(seeds.longTerm, random);
        if (seed == null) return const [];
        return _radio(
            seed.$1, seed.$2, arm, 'Because you like ${seed.$1.artist}');
      case ExploreArm.session:
        if (seeds.session.isEmpty) return const [];
        // Lean toward the newest reactions so the feed follows the listener.
        final recent = seeds.session.reversed.take(5).toList();
        final seed = recent[min(
            recent.length - 1,
            (random.nextDouble() * random.nextDouble() * recent.length)
                .floor())];
        return _radio(seed, 1, arm, 'More like ${seed.title}');
      case ExploreArm.related:
        return _related(seeds, random);
      case ExploreArm.mood:
        return _mood(seeds, random);
      case ExploreArm.fresh:
        return _fresh(seeds, random);
      case ExploreArm.following:
        return _following(seeds, random);
    }
  }

  (Song, double)? _pickWeighted(List<(Song, double)> seeds, Random random) {
    if (seeds.isEmpty) return null;
    // Proportional to taste with a floor, so the top few do not drive
    // everything.
    final weights = [for (final s in seeds) max(s.$2, .15)];
    var roll = random.nextDouble() * weights.fold(0.0, (a, b) => a + b);
    for (var i = 0; i < seeds.length; i++) {
      roll -= weights[i];
      if (roll <= 0) return seeds[i];
    }
    return seeds.last;
  }

  Future<List<ExploreCandidate>> _radio(
      Song seed, double weight, ExploreArm arm, String reason) async {
    final repo = repository;
    List<Song> tracks;
    if (repo is PaginatedRecommendationsRepository) {
      final hasToken = _radioTokens.containsKey(seed.id);
      final token = _radioTokens[seed.id];
      // Radio pages continue where the last refill stopped; an exhausted
      // radio restarts from the top (seen songs are filtered anyway).
      final page = await (repo as PaginatedRecommendationsRepository)
          .recommendations(seed, pageToken: hasToken ? token : null);
      _radioTokens[seed.id] = page.nextPageToken;
      if (hasToken && token == null) _radioTokens.remove(seed.id);
      tracks = page.tracks;
    } else if (repo is RelatedTracksRepository) {
      tracks = await (repo as RelatedTracksRepository).relatedTracks(seed);
    } else {
      return const [];
    }
    return _ranked(tracks.where((t) => t.id != seed.id), arm, reason,
        seedId: seed.id, weight: weight.clamp(.3, 1.0));
  }

  Future<List<ExploreCandidate>> _related(
      ExploreSeeds seeds, Random random) async {
    final repo = repository;
    if (repo is! RelatedPageRepository) return const [];
    final seed = _pickWeighted(seeds.longTerm, random);
    if (seed == null) return const [];
    final page = await (repo as RelatedPageRepository).relatedPage(seed.$1);
    final out = <ExploreCandidate>[];
    final artists = [
      for (final section in page.sections)
        for (final hit in section.artists)
          if (hit.id.isNotEmpty) hit
    ]..shuffle(random);
    if (repo is ProviderCollectionRepository) {
      for (final artist in artists.take(2)) {
        final collection = await (repo as ProviderCollectionRepository)
            .loadProviderCollection('artist', artist.id);
        if (collection == null) continue;
        out.addAll(_ranked(collection.tracks.take(8), ExploreArm.related,
            'Fans of ${seed.$1.artist} like ${artist.title}',
            seedId: seed.$1.id, weight: .8));
      }
    }
    final similar = [
      for (final section in page.sections) ...section.tracks,
    ];
    out.addAll(_ranked(
        similar, ExploreArm.related, 'Similar to ${seed.$1.title}',
        seedId: seed.$1.id, weight: .7));
    return out;
  }

  static String _daypartName(int hour) => hour < 5
      ? 'late-night'
      : hour < 12
          ? 'morning'
          : hour < 17
              ? 'afternoon'
              : hour < 22
                  ? 'evening'
                  : 'late-night';

  /// Radio from what you usually play at this time of day.
  Future<List<ExploreCandidate>> _mood(
      ExploreSeeds seeds, Random random) async {
    final pool = seeds.daypart.isNotEmpty ? seeds.daypart : seeds.longTerm;
    final seed = _pickWeighted(pool.take(10).toList(), random);
    if (seed == null) return const [];
    final reason = seeds.daypart.isNotEmpty
        ? 'Your ${_daypartName(DateTime.now().hour)} vibe'
        : 'Your vibe, from ${seed.$1.artist}';
    return _radio(seed.$1, seed.$2, ExploreArm.mood, reason);
  }

  /// Artists new to you that fans of your artists play: one hop out from a
  /// favourite through its related artists, skipping anyone already known.
  Future<List<ExploreCandidate>> _fresh(
      ExploreSeeds seeds, Random random) async {
    final repo = repository;
    if (repo is! RelatedPageRepository ||
        repo is! ProviderCollectionRepository) {
      return const [];
    }
    final seed = _pickWeighted(seeds.longTerm, random);
    if (seed == null) return const [];
    final page = await (repo as RelatedPageRepository).relatedPage(seed.$1);
    bool unknown(String name) =>
        !seeds.isKnownArtist(name.trim().toLowerCase());
    final artists = [
      for (final section in page.sections)
        for (final hit in section.artists)
          if (hit.id.isNotEmpty && unknown(hit.title)) hit
    ]..shuffle(random);
    final out = <ExploreCandidate>[];
    for (final artist in artists.take(3)) {
      final collection = await (repo as ProviderCollectionRepository)
          .loadProviderCollection('artist', artist.id);
      if (collection == null) continue;
      out.addAll(_ranked(collection.tracks.take(6), ExploreArm.fresh,
          'New to you · fans of ${seed.$1.artist} play ${artist.title}',
          seedId: seed.$1.id, weight: .75));
    }
    out.addAll(_ranked([
      for (final section in page.sections)
        for (final track in section.tracks)
          if (!seeds.isKnownArtist(homeArtistKey(track))) track
    ], ExploreArm.fresh, 'New to you · like ${seed.$1.title}',
        seedId: seed.$1.id, weight: .65));
    return out;
  }

  Future<List<ExploreCandidate>> _following(
      ExploreSeeds seeds, Random random) async {
    final repo = repository;
    if (repo is! ProviderCollectionRepository || seeds.following.isEmpty) {
      return const [];
    }
    final artist = seeds.following[random.nextInt(seeds.following.length)];
    final page = await (repo as ProviderCollectionRepository)
        .loadProviderCollection('artist', artist.providerId);
    if (page == null) return const [];
    return _ranked(page.tracks, ExploreArm.following,
        'From ${artist.title}, who you follow',
        weight: .8);
  }

  List<ExploreCandidate> _ranked(
      Iterable<Song> tracks, ExploreArm arm, String reason,
      {String? seedId, double weight = 1}) {
    final list = tracks.toList();
    return [
      for (var i = 0; i < list.length; i++)
        ExploreCandidate(list[i], arm,
            reason: reason,
            seedId: seedId,
            // Earlier radio entries are closer to the seed.
            strength: weight * (1 - .6 * i / max(1, list.length)))
    ];
  }

  List<ExploreCandidate> _demoCandidates(
      ExploreArm arm, ExploreSeeds seeds, Random random) {
    final pool = [...repository.tracks]..shuffle(random);
    final reason = switch (arm) {
      ExploreArm.radio => seeds.longTerm.isEmpty
          ? 'Picked for you'
          : 'Because you like ${seeds.longTerm.first.$1.artist}',
      ExploreArm.session => seeds.session.isEmpty
          ? 'More like this'
          : 'More like ${seeds.session.last.title}',
      ExploreArm.related => 'Related artists',
      ExploreArm.mood => 'Your evening vibe',
      ExploreArm.fresh => 'New to you',
      ExploreArm.following => 'From artists you follow',
    };
    return _ranked(pool, arm, reason,
        seedId: arm == ExploreArm.session && seeds.session.isNotEmpty
            ? seeds.session.last.id
            : null,
        weight: .7);
  }
}
