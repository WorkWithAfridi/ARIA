part of '../../../app/app.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.s});
  final MusicSession s;
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  late final TextEditingController ctrl;
  late final ScrollController scrollController;
  bool _moreCategories = false;
  bool _allMine = false;
  static const _mainCategories = ['All', 'Songs', 'Albums', 'Artists', 'Playlists'];
  static const _moreCategoryNames = ['Community Playlists', 'Profiles', 'Videos', 'Podcasts', 'Episodes'];
  @override
  void initState() {
    super.initState();
    ctrl = TextEditingController(text: widget.s.search.state.query);
    scrollController = ScrollController()..addListener(_loadMoreWhenNearEnd);
  }

  void _loadMoreWhenNearEnd() {
    if (!scrollController.hasClients) return;
    final state = widget.s.search.state;
    if (state.submitted && state.nextPageToken != null && !state.loadingMore && state.error.isEmpty && scrollController.position.extentAfter < 360) {
      unawaited(widget.s.search.loadMore());
    }
  }

  String get category => widget.s.search.state.category;
  @override
  void dispose() {
    ctrl.dispose();
    scrollController
      ..removeListener(_loadMoreWhenNearEnd)
      ..dispose();
    super.dispose();
  }

  void search(String text) {
    ctrl.text = text;
    widget.s.search.query(text);
  }

  void submitSearch(String text) {
    ctrl.text = text;
    widget.s.search.submit(text);
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: widget.s,
      aspects: const [SessionAspect.search, SessionAspect.catalog, SessionAspect.downloads, SessionAspect.preferences, SessionAspect.library],
      builder: (context) {
        final s = widget.s, q = s.search.state.query.trim().toLowerCase();
        if (ctrl.text != s.search.state.query) {
          ctrl.value = TextEditingValue(text: s.search.state.query, selection: TextSelection.collapsed(offset: s.search.state.query.length));
        }
        final hits = q.isNotEmpty
            ? s.personalizeSearchHits(s.search.state.items)
            : category == 'Albums'
                ? s.albumGroups
                    .where((album) => album.tracks.isNotEmpty)
                    .map((album) =>
                        SearchHit(kind: 'album', id: album.id, title: album.title, subtitle: album.artist, artworkUrl: album.tracks.first.artworkUrl))
                    .toList()
                : category == 'Artists'
                    ? <String, SearchHit>{
                        for (final artist in s.homeSections.expand((section) => section.artists)) artist.id: artist,
                        for (final artist in s.artistGroups)
                          if (artist.tracks.isNotEmpty)
                            artist.id: SearchHit(kind: 'artist', id: artist.id, title: artist.name, artworkUrl: artist.tracks.first.artworkUrl),
                      }.values.toList()
                    : s.availableTracks
                        .map((song) => SearchHit(kind: 'song', id: song.id, title: song.title, subtitle: song.artist, artworkUrl: song.artworkUrl, song: song))
                        .toList();
        final found = hits.map((hit) => hit.song).whereType<Song>().toList();
        final albumResults = hits.where((hit) => hit.kind == 'album').toList();
        final artistResults = hits.where((hit) => hit.kind == 'artist' || hit.kind == 'profile').toList();
        final playlistHits = hits.where((hit) => hit.kind == 'playlist').toList();
        final playlistResults = s.playlists.where((p) => p.toLowerCase().contains(q)).toList();
        final providerPlaylistGroups = <String, List<Song>>{};
        for (final song in found) {
          final id = song.providerPlaylistId;
          if (id != null) providerPlaylistGroups.putIfAbsent(id, () => []).add(song);
        }
        final empty = hits.isEmpty;
        final mine = q.isEmpty || s.offline ? SearchLibraryMatches.empty : s.libraryMatches(q);
        return Page(
            title: 'Search',
            child: ListView(controller: scrollController, padding: pagePadding, children: [
              TextField(
                  controller: ctrl,
                  onChanged: s.search.query,
                  onSubmitted: s.search.submit,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                      hintText: 'Songs, albums, artists',
                      prefixIcon: PhosphorAssetIcon.fromMaterialIcon(Icons.search),
                      suffixIcon: ctrl.text.isEmpty ? null : IconButton(tooltip: 'Clear search', onPressed: () => search(''), icon: PhosphorAssetIcon.fromMaterialIcon(Icons.close)))),
              const SizedBox(height: 12),
              SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    for (final c in [..._mainCategories, if (_moreCategories || _moreCategoryNames.contains(category)) ..._moreCategoryNames])
                      Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(label: Text(c), selected: category == c, onSelected: (_) => s.search.category(c))),
                    if (!_moreCategories && !_moreCategoryNames.contains(category))
                      Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ActionChip(label: const Text('More'), onPressed: () => setState(() => _moreCategories = true))),
                  ])),
              const SizedBox(height: 20),
              if (s.offline)
                Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Row(children: [
                      PhosphorAssetIcon.fromMaterialIcon(Icons.offline_pin_outlined, size: 20),
                      const SizedBox(width: 8),
                      const Expanded(child: Text('Searching your offline library'))
                    ])),
              if (q.isNotEmpty && !mine.isEmpty) ..._libraryMatchesBlock(context, s, mine, all: _allMine, onToggle: () => setState(() => _allMine = !_allMine)),
              if (q.isEmpty) ...[
                if (s.search.state.recentItems.isNotEmpty) ...[
                  const SectionTitle('Recently opened'),
                  ...s.search.state.recentItems.take(5).map((hit) => _recentItemTile(context, s, hit)),
                  const SizedBox(height: 16),
                ],
                if (s.topArtistSongs().isNotEmpty) ...[
                  const SectionTitle('Your artists'),
                  SizedBox(
                      height: 112,
                      child: ListView(scrollDirection: Axis.horizontal, children: [
                        for (final song in s.topArtistSongs())
                          Padding(
                              padding: const EdgeInsets.only(right: 16),
                              child: InkWell(
                                  borderRadius: BorderRadius.circular(40),
                                  onTap: () => openArtist(context, s, song),
                                  child: SizedBox(
                                      width: 80,
                                      child: Column(children: [
                                        ClipOval(child: Art(song: song, size: 72)),
                                        const SizedBox(height: 6),
                                        Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
                                      ])))),
                      ])),
                  const SizedBox(height: 16),
                ],
                if (s.recentTracks.isNotEmpty) ...[
                  const SectionTitle('Recently played'),
                  ...s.recentTracks.take(s.topArtistSongs().isNotEmpty ? 4 : 8).map((song) => TrackRow(
                        song: song,
                        s: s,
                        onPlay: () => s.playFromCollection(song, s.recentTracks),
                      )),
                  const SizedBox(height: 16),
                ],
                Row(children: [
                  const Expanded(child: SectionTitle('Recent searches')),
                  if (s.recent.isNotEmpty)
                    TextButton(
                        onPressed: () {
                          s.clearHistory();
                        },
                        child: const Text('Clear history'))
                ]),
                if (s.recent.isEmpty) const Padding(padding: EdgeInsets.only(bottom: 24), child: Text('Search for a song, album, or artist you love.')),
                ...s.recent.map((text) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: PhosphorAssetIcon.fromMaterialIcon(Icons.history),
                    title: Text(text),
                    onTap: () => submitSearch(text),
                    trailing: IconButton(
                        tooltip: 'Remove recent search',
                        onPressed: () {
                          s.removeRecent(text);
                        },
                        icon: PhosphorAssetIcon.fromMaterialIcon(Icons.close, size: 18)))),
                const SizedBox(height: 12),
                if (!s.hasListeningTaste) const SectionTitle('Explore your sound'),
                if (!s.hasListeningTaste)
                Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (s.repository.isOnline) ...[
                        'Adele',
                        'Daft Punk',
                        'Ambient music',
                        'Jazz'
                      ] else ...[
                        'Nora Vale',
                        'Lunar Field',
                        'Soft Geometry',
                        'Blue Hours'
                      ]
                    ].map((t) => ActionChip(label: Text(t), onPressed: () => search(t))).toList()),
                const SizedBox(height: 24)
              ],
              if (q.isNotEmpty && !s.search.state.submitted) ...[
                if (s.search.state.loading) const LinearProgressIndicator(minHeight: 2),
                ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: PhosphorAssetIcon.fromMaterialIcon(Icons.search),
                    title: Text('Search for "${ctrl.text.trim()}"'),
                    onTap: () => submitSearch(ctrl.text.trim())),
                ...s.matchingRecentSearches(q).map((text) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: PhosphorAssetIcon.fromMaterialIcon(Icons.history),
                    title: Text(text),
                    onTap: () => submitSearch(text))),
                if (s.search.state.suggestions.isNotEmpty) ...[
                  const SectionTitle('Suggestions'),
                  ...s.search.state.suggestions.map((suggestion) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: PhosphorAssetIcon.fromMaterialIcon(Icons.search),
                        title: Text(suggestion),
                        trailing: IconButton(tooltip: 'Use suggestion', onPressed: () => search(suggestion), icon: PhosphorAssetIcon.fromMaterialIcon(Icons.north_west)),
                        onTap: () => submitSearch(suggestion),
                      )),
                ],
                if (s.search.state.related.isNotEmpty) ...[
                  const SectionTitle('Related items'),
                  ...s.search.state.related.map((song) => TrackRow(
                        song: song,
                        s: s,
                        onPlay: () {
                          s.rememberSearch(ctrl.text);
                          s.rememberSearchSong(song);
                          s.playFromCollection(song, s.search.state.related);
                        },
                      )),
                ],
              ],
              if (s.search.state.loading) const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
              if (s.search.state.error.isNotEmpty && hits.isEmpty && mine.isEmpty)
                EmptyView(
                    title: 'Search unavailable', message: s.search.state.error, action: TextButton(onPressed: s.search.retry, child: const Text('Retry'))),
              if (q.isNotEmpty && s.search.state.submitted && empty && mine.isEmpty && !s.search.state.loading && s.search.state.error.isEmpty)
                EmptyView(
                    title: 'No results', message: 'Try another song, album, or artist${s.offline ? ' or turn off offline mode' : ''}.', icon: Icons.search_off),
              if (s.search.state.submitted && !empty && !s.search.state.loading) ...[
                SectionTitle(q.isEmpty ? 'Browse $category' : category),
                if (category == 'Songs')
                  ..._groupedSearchHits(hits, (hit) {
                    final song = hit.song;
                    if (song == null) return const SizedBox.shrink();
                    return TrackRow(
                        song: song,
                        s: s,
                        onPlay: () {
                          s.rememberSearch(ctrl.text);
                          s.rememberSearchSong(song);
                          s.playFromCollection(song, found);
                        });
                  })
                else if (category == 'Albums')
                  ..._groupedSearchHits(
                      albumResults,
                      (hit) => _searchHitTile(
                            context,
                            hit,
                            onTap: () {
                              s.rememberSearch(ctrl.text);
                              s.rememberSearchHit(hit);
                              openScreen(context, CollectionPage(s: s, title: hit.title, items: const [], kind: 'Album', providerId: hit.id));
                            },
                          ))
                else if (category == 'Artists')
                  ..._groupedSearchHits(
                      artistResults,
                      (hit) => _searchHitTile(
                            context,
                            hit,
                            onTap: () {
                              s.rememberSearch(ctrl.text);
                              s.rememberSearchHit(hit);
                              openScreen(context, CollectionPage(s: s, title: hit.title, items: const [], kind: 'Artist', providerId: hit.id));
                            },
                          ))
                else if (category == 'Profiles')
                  ..._groupedSearchHits(
                      hits,
                      (hit) => _searchHitTile(context, hit,
                          onTap: () => openScreen(context, CollectionPage(s: s, title: hit.title, items: const [], kind: 'Artist', providerId: hit.id))))
                else if (playlistHits.isNotEmpty)
                  ..._groupedSearchHits(
                      playlistHits,
                      (hit) => _searchHitTile(
                            context,
                            hit,
                            onTap: () {
                              s.rememberSearch(ctrl.text);
                              s.rememberSearchHit(hit);
                              openScreen(context, CollectionPage(s: s, title: hit.title, items: const [], kind: 'Playlist', providerId: hit.id));
                            },
                          ))
                else if (playlistResults.isNotEmpty)
                  ...playlistResults.map((p) => ListTile(
                      leading: PhosphorAssetIcon.fromMaterialIcon(Icons.queue_music),
                      title: Text(p),
                      subtitle: Text('${s.playlistTracks[p]?.length ?? 0} tracks'),
                      onTap: () {
                        s.rememberSearch(ctrl.text);
                        openScreen(context, CollectionPage(s: s, title: p, items: const [], kind: 'Playlist'));
                      }))
                else if (category == 'Playlists')
                  ...providerPlaylistGroups.entries.map((entry) {
                    final playlistTracks = entry.value;
                    final sample = playlistTracks.first;
                    return ListTile(
                      leading: Art(song: sample, size: 48),
                      title: Text(sample.providerPlaylistName ?? sample.title),
                      subtitle: Text('${playlistTracks.length} tracks · YouTube Music'),
                      onTap: () {
                        s.rememberSearch(ctrl.text);
                        openScreen(
                          context,
                          CollectionPage(
                            s: s,
                            title: sample.providerPlaylistName ?? sample.title,
                            items: playlistTracks,
                            kind: 'Playlist',
                            providerId: entry.key,
                          ),
                        );
                      },
                    );
                  })
                else
                  ..._groupedSearchHits(
                      hits,
                      (hit) => hit.song != null
                          ? TrackRow(
                              song: hit.song!,
                              s: s,
                              onPlay: () {
                                s.rememberSearch(ctrl.text);
                                s.rememberSearchSong(hit.song!);
                                s.playFromCollection(hit.song!, found);
                              })
                          : _searchHitTile(context, hit, onTap: () => _openSearchHit(context, s, hit)))
              ],
              if (s.search.state.loadingMore) const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
              if (!s.search.state.loadingMore && s.search.state.nextPageToken != null)
                TextButton.icon(
                    onPressed: s.search.loadMore,
                    icon: PhosphorAssetIcon.fromMaterialIcon(s.search.state.error.isEmpty ? Icons.expand_more : Icons.refresh),
                    label: Text(s.search.state.error.isEmpty ? 'Load more results' : 'Retry more results')),
            ]));
      });
}

Widget _searchHitTile(BuildContext context, SearchHit hit, {VoidCallback? onTap}) {
  final artwork = hit.artworkUrl;
  return ListTile(
    contentPadding: EdgeInsets.zero,
    leading: collectionArtworkFrame(
      kind: switch (hit.kind) {
        'artist' || 'profile' => 'Artist',
        'playlist' => 'Playlist',
        _ => 'Album',
      },
      variant: collectionArtworkVariant(hit.id),
      child: artwork == null
          ? const SizedBox(width: 48, height: 48, child: ColoredBox(color: Color(0xFF24373B), child: Center(child: WaveMark(size: 24))))
          : Image(
              image: ResizeImage(artworkImageProvider(sizedArtworkUrl(artwork, (48 * MediaQuery.devicePixelRatioOf(context)).round())!),
                  width: (48 * MediaQuery.devicePixelRatioOf(context)).round(), height: (48 * MediaQuery.devicePixelRatioOf(context)).round()),
              width: 48,
              height: 48,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox(width: 48, height: 48, child: Center(child: WaveMark(size: 24)))),
    ),
    title: Text(hit.title, maxLines: 1, overflow: TextOverflow.ellipsis),
    subtitle: Text(hit.subtitle.isEmpty ? hit.kind : hit.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
    onTap: onTap,
  );
}

void _openSearchHit(BuildContext context, MusicSession session, SearchHit hit) {
  session.rememberSearchHit(hit);
  final kind = switch (hit.kind) {
    'album' => 'Album',
    'artist' || 'profile' => 'Artist',
    'playlist' => 'Playlist',
    _ => null,
  };
  if (kind == null) return;
  openScreen(context, CollectionPage(s: session, title: hit.title, items: const [], kind: kind, providerId: hit.id));
}

List<Widget> _groupedSearchHits(Iterable<SearchHit> hits, Widget Function(SearchHit) build) {
  final widgets = <Widget>[];
  var previousTitle = '';
  for (final hit in hits) {
    final title = hit.sectionTitle.trim();
    if (title.isNotEmpty && title != previousTitle) {
      widgets.add(SectionTitle(title));
    }
    previousTitle = title;
    widgets.add(build(hit));
  }
  return widgets;
}

Widget _recentItemTile(BuildContext context, MusicSession s, SearchHit hit) {
  final song = hit.song;
  if (song != null) {
    return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Art(song: song, size: 48),
        title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
        onTap: () => s.playFromCollection(song, [song]),
        trailing: IconButton(tooltip: 'Remove from recently opened', onPressed: () => s.search.removeRecentItem(hit), icon: PhosphorAssetIcon.fromMaterialIcon(Icons.close, size: 18)));
  }
  return _searchHitTile(context, hit, onTap: () => _openSearchHit(context, s, hit));
}

List<Widget> _libraryMatchesBlock(BuildContext context, MusicSession s, SearchLibraryMatches mine, {required bool all, required VoidCallback onToggle}) {
  final more = mine.songs.length > 3 || mine.collections.length > 3;
  return [
    Row(children: [
      const Expanded(child: SectionTitle('In your library')),
      if (more) TextButton(onPressed: onToggle, child: Text(all ? 'Show less' : 'See all')),
    ]),
    ...mine.songs.take(all ? 20 : 3).map((song) => TrackRow(
        song: song,
        s: s,
        onPlay: () {
          s.rememberSearchSong(song);
          s.playFromCollection(song, mine.songs);
        })),
    ...mine.collections.take(all ? 12 : 3).map((item) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: collectionArtworkFrame(
            kind: item.kind,
            variant: collectionArtworkVariant(item.id),
            child: item.tracks.isNotEmpty
                ? Art(song: item.tracks.first, size: 48)
                : const SizedBox(width: 48, height: 48, child: ColoredBox(color: Color(0xFF24373B), child: Center(child: WaveMark(size: 24))))),
        title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('${item.kind} · ${item.hint}', maxLines: 1, overflow: TextOverflow.ellipsis),
        onTap: () => openCollectionPreview(context, s, item))),
    const SizedBox(height: 16),
  ];
}
