part of '../app.dart';

/// What the listener already owns that matches a query.
class SearchLibraryMatches {
  SearchLibraryMatches({
    required Iterable<Song> songs,
    required Iterable<CollectionPreview> collections,
  })  : songs = List.unmodifiable(songs),
        collections = List.unmodifiable(collections);
  final List<Song> songs;
  final List<CollectionPreview> collections;
  bool get isEmpty => songs.isEmpty && collections.isEmpty;
  static final empty =
      SearchLibraryMatches(songs: const [], collections: const []);
}

/// True when every word of [query] appears in [text] (case-insensitive).
bool searchTextMatches(String text, String query) {
  final haystack = text.toLowerCase();
  final words =
      query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  return words.isNotEmpty && words.every(haystack.contains);
}

final _nonWord = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
String _normalizeSearchText(String value) =>
    value.toLowerCase().replaceAll(_nonWord, ' ').trim();

/// The single best match for [query] among provider [hits], shown as a
/// "Top result" card. The provider's own pick wins; otherwise the hit whose
/// title best matches the query (artists edge out same-named songs). Videos,
/// podcasts and episodes are never chosen. Null when nothing matches well.
SearchHit? bestSearchMatch(String query, Iterable<SearchHit> hits) {
  final q = _normalizeSearchText(query);
  if (q.isEmpty) return null;
  SearchHit? best;
  var bestScore = 0;
  for (final hit in hits) {
    const kinds = {'artist', 'album', 'playlist', 'song'};
    if (!kinds.contains(hit.kind) || hit.id.trim().isEmpty) continue;
    if (hit.kind == 'song' && hit.song == null) continue;
    if (hit.sectionTitle.toLowerCase().contains('video')) continue;
    var score = 0;
    if (hit.topResult) {
      score = 1000;
    } else {
      final title = _normalizeSearchText(hit.title);
      if (title == q) {
        score = 100;
      } else if (title.startsWith(q)) {
        score = 70;
      } else if (title.contains(q)) {
        score = 50;
      } else if (hit.kind == 'song' &&
          searchTextMatches(_normalizeSearchText('${hit.title} ${hit.subtitle}'), q)) {
        score = 40;
      }
      if (score == 0) continue;
      score += switch (hit.kind) {
        'artist' => 12,
        'album' => 4,
        'song' => 2,
        _ => 0,
      };
    }
    if (score > bestScore) {
      bestScore = score;
      best = hit;
    }
  }
  return best;
}

/// [mine] without what the provider results already show: songs by id and
/// collections by kind and title, so nothing appears twice on the page.
SearchLibraryMatches withoutProviderHits(
    SearchLibraryMatches mine, Iterable<SearchHit> hits) {
  final songIds = <String>{
    for (final hit in hits)
      if (hit.song != null) hit.song!.id,
  };
  String key(String kind, String title) =>
      '$kind:${_normalizeSearchText(title)}';
  final shown = <String>{
    for (final hit in hits)
      if (hit.song == null)
        key(
            switch (hit.kind) {
              'artist' || 'profile' => 'Artist',
              'album' => 'Album',
              'playlist' => 'Playlist',
              _ => hit.kind,
            },
            hit.title),
  };
  return SearchLibraryMatches(
      songs: mine.songs.where((song) => !songIds.contains(song.id)),
      // A local album stays even when YouTube has one of the same name: it
      // is a different source, maybe lossless.
      collections: mine.collections.where((item) =>
          item.tracks.isNotEmpty && item.tracks.every((song) => song.isLocal) ||
          !shown.contains(key(item.kind, item.title))));
}

extension SearchFeedSession on MusicSession {
  bool _playableForSearch(Song song) => isPlayable(song);

  /// Songs and collections from the listener's own library that match
  /// [query]: likes, downloads, files on this device, playlist members,
  /// plays, local playlists,
  /// saved collections and the albums/artists behind them. Hidden music is
  /// excluded. Songs are ordered liked, downloaded, then most played.
  SearchLibraryMatches libraryMatches(String query) {
    final text = query.trim();
    if (text.length < 2) return SearchLibraryMatches.empty;
    final hiddenTracks = library.state.hiddenTracks.keys.toSet();
    final hiddenArtists = library.state.hiddenArtists.keys.toSet();
    final owned = <String>{
      ...likes,
      ...downloaded,
      ...recentlyPlayed,
      ...playCounts.entries.where((e) => e.value > 0).map((e) => e.key),
      ...playlistTracks.values.expand((ids) => ids),
      // Files on this device are the listener's own music too.
      for (final song in localLibrary.state.tracks) song.id,
    };
    final songs = resolveIds(owned)
        .where((song) =>
            _playableForSearch(song) &&
            !hiddenTracks.contains(song.id) &&
            !hiddenArtists.contains(homeArtistKey(song)) &&
            searchTextMatches(
                '${song.title} ${song.artist} ${song.album}', text))
        .toList()
      ..sort((a, b) {
        int tier(Song song) => likes.contains(song.id)
            ? 0
            : downloaded.contains(song.id) || song.isLocal
                ? 1
                : 2;
        final byTier = tier(a).compareTo(tier(b));
        if (byTier != 0) return byTier;
        final byPlays =
            (playCounts[b.id] ?? 0).compareTo(playCounts[a.id] ?? 0);
        return byPlays != 0 ? byPlays : a.title.compareTo(b.title);
      });
    final feed = libraryFeed;
    final collections = <String, CollectionPreview>{};
    final seenTitles = <String>{};
    for (final item in [...feed.collections, ...feed.saved]) {
      if (item.kind == 'Artist' &&
          hiddenArtists.contains(item.title.trim().toLowerCase())) {
        continue;
      }
      if (searchTextMatches('${item.title} ${item.hint}', text) &&
          seenTitles.add('${item.kind}:${item.title.trim().toLowerCase()}')) {
        collections.putIfAbsent(item.id, () => item);
      }
    }
    return SearchLibraryMatches(
        songs: songs.take(20), collections: collections.values.take(12));
  }

  /// Provider results minus hidden songs and artists, with songs by artists
  /// the listener plays lifted a few places inside each run of songs. The
  /// first [protectedTop] results of a run keep the provider's relevance order.
  List<SearchHit> personalizeSearchHits(List<SearchHit> hits,
      {int protectedTop = 3}) {
    if (hits.isEmpty) return hits;
    final hiddenTracks = library.state.hiddenTracks.keys.toSet();
    final hiddenArtists = library.state.hiddenArtists.keys.toSet();
    final visible = hits.where((hit) {
      final song = hit.song;
      if (song != null) {
        return !hiddenTracks.contains(song.id) &&
            !hiddenArtists.contains(homeArtistKey(song));
      }
      if (hit.kind == 'artist' || hit.kind == 'profile') {
        return !hiddenArtists.contains(hit.title.trim().toLowerCase());
      }
      return true;
    }).toList();
    if (!hasListeningTaste) return visible;
    final profile = _listeningProfile(_clock());
    final out = <SearchHit>[];
    var i = 0;
    while (i < visible.length) {
      if (visible[i].song == null) {
        out.add(visible[i++]);
        continue;
      }
      final section = visible[i].sectionTitle;
      var end = i;
      while (end < visible.length &&
          visible[end].song != null &&
          visible[end].sectionTitle == section) {
        end++;
      }
      final run = visible.sublist(i, end);
      if (run.length <= protectedTop + 1) {
        out.addAll(run);
      } else {
        final head = run.take(protectedTop).toList();
        final tail = [
          for (var j = protectedTop; j < run.length; j++) (j, run[j])
        ];
        double lift(SearchHit hit) {
          final affinity = profile.artistAffinity(homeArtistKey(hit.song!));
          if (affinity <= 0) return 0;
          return min(4.0, 1 + affinity / 15);
        }

        tail.sort((a, b) {
          final byRank = (a.$1 - lift(a.$2)).compareTo(b.$1 - lift(b.$2));
          return byRank != 0 ? byRank : a.$1.compareTo(b.$1);
        });
        out
          ..addAll(head)
          ..addAll(tail.map((entry) => entry.$2));
      }
      i = end;
    }
    return out;
  }

  /// The listener's strongest artists as a representative song each, for the
  /// Search empty state. Hidden artists are skipped.
  List<Song> topArtistSongs({int limit = 8}) {
    if (!hasListeningTaste) return const [];
    final hidden = library.state.hiddenArtists.keys.toSet();
    final profile = _listeningProfile(_clock());
    final byArtist = <String, Song>{};
    for (final song in knownTracks) {
      if (!_playableForSearch(song)) continue;
      final key = homeArtistKey(song);
      if (key.isEmpty || isPlaceholderArtist(key)) continue;
      final current = byArtist[key];
      if (current == null ||
          (current.artworkUrl == null && song.artworkUrl != null)) {
        byArtist[key] = song;
      }
    }
    return [
      for (final key in profile.rankedArtists())
        if (!hidden.contains(key) && byArtist[key] != null) byArtist[key]!
    ].take(limit).toList();
  }

  /// Recent searches containing what is typed, newest first.
  List<String> matchingRecentSearches(String query, {int limit = 3}) {
    final text = query.trim().toLowerCase();
    if (text.isEmpty) return const [];
    return recent
        .where((entry) {
          final lower = entry.toLowerCase();
          return lower != text && lower.contains(text);
        })
        .take(limit)
        .toList();
  }

  void rememberSearchHit(SearchHit hit) => search.rememberItem(hit);
  void rememberSearchSong(Song song) => search.rememberItem(SearchHit(
      kind: 'song',
      id: song.id,
      title: song.title,
      subtitle: song.artist,
      artworkUrl: song.artworkUrl,
      song: song));

  /// Related music of what is already in a playlist (and its artists), minus
  /// songs it contains, for the add-tracks sheet. Empty until related music
  /// has been learned for at least one of its songs.
  List<Song> suggestedForPlaylist(String name, {int limit = 12}) {
    final inside = (playlistTracks[name] ?? const <String>[]).toSet();
    if (inside.isEmpty) return const [];
    final hiddenTracks = library.state.hiddenTracks.keys.toSet();
    final hiddenArtists = library.state.hiddenArtists.keys.toSet();
    final seen = <String>{};
    final out = <Song>[];
    // Newest additions first: they describe where the playlist is heading.
    for (final id in inside.toList().reversed) {
      for (final song in _relatedTracksBySeed[id] ?? const <Song>[]) {
        if (inside.contains(song.id) ||
            hiddenTracks.contains(song.id) ||
            hiddenArtists.contains(homeArtistKey(song)) ||
            !_playableForSearch(song) ||
            !seen.add(song.id)) {
          continue;
        }
        out.add(song);
        if (out.length >= limit) return out;
      }
    }
    return out;
  }

  bool get supportsMoods => repository is MoodsRepository;

  /// Mood and genre tiles for the Search empty state; empty offline or when
  /// the provider offers none. Failures are swallowed: this is optional.
  Future<List<MoodGroup>> loadMoodGroups() async {
    final repo = repository;
    if (repo is! MoodsRepository || offline) return const [];
    try {
      return await (repo as MoodsRepository)
          .moodGroups()
          .timeout(const Duration(seconds: 25));
    } catch (_) {
      return const [];
    }
  }

  /// The shelves behind a mood tile, filtered and ordered like Home chips:
  /// mood searches over your top artists lead, and provider songs stay only
  /// when they fit what you play. Throws when nothing can be loaded.
  Future<HomeChipPage> moodPage(MoodTile tile) async {
    final repo = repository;
    if (repo is! MoodsRepository || offline) throw StateError('offline');
    var providerFailed = false;
    final results = await Future.wait([
      (repo as MoodsRepository)
          .moodSections(tile)
          .timeout(const Duration(seconds: 30))
          .catchError((Object _) {
        providerFailed = true;
        return <DiscoverySection>[];
      }),
      _tasteChipSections(HomeChip(tile.title, tile.params ?? tile.browseId))
          .timeout(const Duration(seconds: 20))
          .catchError((Object _) => <DiscoverySection>[]),
    ]);
    final sections = [...results[1], ...results[0]];
    if (sections.isEmpty) {
      throw StateError(providerFailed ? 'unavailable' : 'empty');
    }
    return _computeChipPage(sections, _clock());
  }

  /// Chart shelves already loaded for Home ("Top songs", "Trending").
  List<DiscoverySection> get chartSections =>
      homeSections.where((section) => section.id.startsWith('charts-')).toList();
}
