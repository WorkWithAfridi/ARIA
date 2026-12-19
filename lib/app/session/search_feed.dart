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

extension SearchFeedSession on MusicSession {
  bool _playableForSearch(Song song) =>
      (!repository.isOnline || song.isStream) &&
      (!offline || downloaded.contains(song.id));

  /// Songs and collections from the listener's own library that match
  /// [query]: likes, downloads, playlist members, plays, local playlists,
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
            : downloaded.contains(song.id)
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
    for (final item in [...feed.collections, ...feed.saved]) {
      if (item.kind == 'Artist' &&
          hiddenArtists.contains(item.title.trim().toLowerCase())) {
        continue;
      }
      if (searchTextMatches('${item.title} ${item.hint}', text)) {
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
      if (key.isEmpty || key == 'youtube music') continue;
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
}
