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
  @override
  void initState() {
    super.initState();
    ctrl = TextEditingController(text: widget.s.search.state.query);
    scrollController = ScrollController()..addListener(_loadMoreWhenNearEnd);
  }

  void _loadMoreWhenNearEnd() {
    if (!scrollController.hasClients) return;
    final state = widget.s.search.state;
    if (state.submitted &&
        state.nextPageToken != null &&
        !state.loadingMore &&
        state.error.isEmpty &&
        scrollController.position.extentAfter < 360) {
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
      aspects: const [
        SessionAspect.search,
        SessionAspect.catalog,
        SessionAspect.downloads,
        SessionAspect.preferences,
        SessionAspect.library
      ],
      builder: (context) {
        final s = widget.s, q = s.search.state.query.trim().toLowerCase();
        if (ctrl.text != s.search.state.query) {
          ctrl.value = TextEditingValue(
              text: s.search.state.query,
              selection:
                  TextSelection.collapsed(offset: s.search.state.query.length));
        }
        final hits = q.isNotEmpty
            ? s.search.state.items
            : category == 'Albums'
                ? s.albumGroups
                    .where((album) => album.tracks.isNotEmpty)
                    .map((album) => SearchHit(
                        kind: 'album',
                        id: album.id,
                        title: album.title,
                        subtitle: album.artist,
                        artworkUrl: album.tracks.first.artworkUrl))
                    .toList()
                : category == 'Artists'
                    ? <String, SearchHit>{
                        for (final artist in s.homeSections
                            .expand((section) => section.artists))
                          artist.id: artist,
                        for (final artist in s.artistGroups)
                          if (artist.tracks.isNotEmpty)
                            artist.id: SearchHit(
                                kind: 'artist',
                                id: artist.id,
                                title: artist.name,
                                artworkUrl: artist.tracks.first.artworkUrl),
                      }.values.toList()
                    : s.availableTracks
                        .map((song) => SearchHit(
                            kind: 'song',
                            id: song.id,
                            title: song.title,
                            subtitle: song.artist,
                            artworkUrl: song.artworkUrl,
                            song: song))
                        .toList();
        final found = hits.map((hit) => hit.song).whereType<Song>().toList();
        final albumResults = hits.where((hit) => hit.kind == 'album').toList();
        final artistResults = hits
            .where((hit) => hit.kind == 'artist' || hit.kind == 'profile')
            .toList();
        final playlistHits =
            hits.where((hit) => hit.kind == 'playlist').toList();
        final playlistResults =
            s.playlists.where((p) => p.toLowerCase().contains(q)).toList();
        final providerPlaylistGroups = <String, List<Song>>{};
        for (final song in found) {
          final id = song.providerPlaylistId;
          if (id != null)
            providerPlaylistGroups.putIfAbsent(id, () => []).add(song);
        }
        final empty = hits.isEmpty;
        return Page(
            title: 'Search',
            child: ListView(
                controller: scrollController,
                padding: pagePadding,
                children: [
                  TextField(
                      controller: ctrl,
                      onChanged: s.search.query,
                      onSubmitted: s.search.submit,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                          hintText: 'Songs, albums, artists',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: ctrl.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Clear search',
                                  onPressed: () => search(''),
                                  icon: const Icon(Icons.close)))),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                          children: [
                        'All',
                        'Songs',
                        'Albums',
                        'Artists',
                        'Playlists',
                        'Community Playlists',
                        'Profiles',
                        'Videos',
                        'Podcasts',
                        'Episodes'
                      ]
                              .map((c) => Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: ChoiceChip(
                                      label: Text(c),
                                      selected: category == c,
                                      onSelected: (_) => s.search.category(c))))
                              .toList())),
                  const SizedBox(height: 20),
                  if (s.offline)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Row(children: [
                          const Icon(Icons.offline_pin_outlined, size: 20),
                          const SizedBox(width: 8),
                          const Expanded(
                              child: Text('Searching your offline library'))
                        ])),
                  if (q.isEmpty) ...[
                    if (s.recentTracks.isNotEmpty) ...[
                      const SectionTitle('Recently played'),
                      ...s.recentTracks.take(8).map((song) => TrackRow(
                            song: song,
                            s: s,
                            onPlay: () =>
                                s.playFromCollection(song, s.recentTracks),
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
                    if (s.recent.isEmpty)
                      const Padding(
                          padding: EdgeInsets.only(bottom: 24),
                          child: Text(
                              'Search for a song, album, or artist you love.')),
                    ...s.recent.map((text) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.history),
                        title: Text(text),
                        onTap: () => submitSearch(text),
                        trailing: IconButton(
                            tooltip: 'Remove recent search',
                            onPressed: () {
                              s.removeRecent(text);
                            },
                            icon: const Icon(Icons.close, size: 18)))),
                    const SizedBox(height: 12),
                    const SectionTitle('Explore your sound'),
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
                        ]
                            .map((t) => ActionChip(
                                label: Text(t), onPressed: () => search(t)))
                            .toList()),
                    const SizedBox(height: 24)
                  ],
                  if (q.isNotEmpty && !s.search.state.submitted) ...[
                    if (s.search.state.loading)
                      const LinearProgressIndicator(minHeight: 2),
                    if (s.search.state.suggestions.isNotEmpty) ...[
                      const SectionTitle('Suggestions'),
                      ...s.search.state.suggestions
                          .map((suggestion) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.search),
                                title: Text(suggestion),
                                trailing: IconButton(
                                    tooltip: 'Use suggestion',
                                    onPressed: () => search(suggestion),
                                    icon: const Icon(Icons.north_west)),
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
                              s.playFromCollection(
                                  song, s.search.state.related);
                            },
                          )),
                    ],
                  ],
                  if (s.search.state.loading)
                    const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(child: CircularProgressIndicator())),
                  if (s.search.state.error.isNotEmpty && hits.isEmpty)
                    EmptyView(
                        title: 'Search unavailable',
                        message: s.search.state.error,
                        action: TextButton(
                            onPressed: s.search.retry,
                            child: const Text('Retry'))),
                  if (q.isNotEmpty &&
                      s.search.state.submitted &&
                      empty &&
                      !s.search.state.loading &&
                      s.search.state.error.isEmpty)
                    EmptyView(
                        title: 'No results',
                        message:
                            'Try another song, album, or artist${s.offline ? ' or turn off offline mode' : ''}.',
                        icon: Icons.search_off),
                  if (s.search.state.submitted &&
                      !empty &&
                      !s.search.state.loading) ...[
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
                                  openScreen(
                                      context,
                                      CollectionPage(
                                          s: s,
                                          title: hit.title,
                                          items: const [],
                                          kind: 'Album',
                                          providerId: hit.id));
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
                                  openScreen(
                                      context,
                                      CollectionPage(
                                          s: s,
                                          title: hit.title,
                                          items: const [],
                                          kind: 'Artist',
                                          providerId: hit.id));
                                },
                              ))
                    else if (category == 'Profiles')
                      ..._groupedSearchHits(
                          hits,
                          (hit) => _searchHitTile(context, hit,
                              onTap: () => openScreen(
                                  context,
                                  CollectionPage(
                                      s: s,
                                      title: hit.title,
                                      items: const [],
                                      kind: 'Artist',
                                      providerId: hit.id))))
                    else if (playlistHits.isNotEmpty)
                      ..._groupedSearchHits(
                          playlistHits,
                          (hit) => _searchHitTile(
                                context,
                                hit,
                                onTap: () {
                                  s.rememberSearch(ctrl.text);
                                  openScreen(
                                      context,
                                      CollectionPage(
                                          s: s,
                                          title: hit.title,
                                          items: const [],
                                          kind: 'Playlist',
                                          providerId: hit.id));
                                },
                              ))
                    else if (playlistResults.isNotEmpty)
                      ...playlistResults.map((p) => ListTile(
                          leading: const Icon(Icons.queue_music),
                          title: Text(p),
                          subtitle: Text(
                              '${s.playlistTracks[p]?.length ?? 0} tracks'),
                          onTap: () {
                            s.rememberSearch(ctrl.text);
                            openScreen(
                                context,
                                CollectionPage(
                                    s: s,
                                    title: p,
                                    items: const [],
                                    kind: 'Playlist'));
                          }))
                    else if (category == 'Playlists')
                      ...providerPlaylistGroups.entries.map((entry) {
                        final playlistTracks = entry.value;
                        final sample = playlistTracks.first;
                        return ListTile(
                          leading: Art(song: sample, size: 48),
                          title:
                              Text(sample.providerPlaylistName ?? sample.title),
                          subtitle: Text(
                              '${playlistTracks.length} tracks · YouTube Music'),
                          onTap: () {
                            s.rememberSearch(ctrl.text);
                            openScreen(
                              context,
                              CollectionPage(
                                s: s,
                                title:
                                    sample.providerPlaylistName ?? sample.title,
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
                                    s.playFromCollection(hit.song!, found);
                                  })
                              : _searchHitTile(context, hit,
                                  onTap: () => _openSearchHit(context, s, hit)))
                  ],
                  if (s.search.state.loadingMore)
                    const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(child: CircularProgressIndicator())),
                  if (!s.search.state.loadingMore &&
                      s.search.state.nextPageToken != null)
                    TextButton.icon(
                        onPressed: s.search.loadMore,
                        icon: Icon(s.search.state.error.isEmpty
                            ? Icons.expand_more
                            : Icons.refresh),
                        label: Text(s.search.state.error.isEmpty
                            ? 'Load more results'
                            : 'Retry more results')),
                ]));
      });
}

Widget _searchHitTile(BuildContext context, SearchHit hit,
    {VoidCallback? onTap}) {
  final artwork = hit.artworkUrl;
  return ListTile(
    contentPadding: EdgeInsets.zero,
    leading: ClipRRect(
      borderRadius: BorderRadius.circular(
          hit.kind == 'artist' || hit.kind == 'profile' ? 32 : 8),
      child: artwork == null
          ? const SizedBox(
              width: 48,
              height: 48,
              child: ColoredBox(
                  color: Color(0xFF24373B),
                  child: Center(child: WaveMark(size: 24))))
          : Image(
              image: ResizeImage(
                  artworkImageProvider(sizedArtworkUrl(artwork,
                      (48 * MediaQuery.devicePixelRatioOf(context)).round())!),
                  width: (48 * MediaQuery.devicePixelRatioOf(context)).round(),
                  height:
                      (48 * MediaQuery.devicePixelRatioOf(context)).round()),
              width: 48,
              height: 48,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(child: WaveMark(size: 24)))),
    ),
    title: Text(hit.title, maxLines: 1, overflow: TextOverflow.ellipsis),
    subtitle: Text(hit.subtitle.isEmpty ? hit.kind : hit.subtitle,
        maxLines: 1, overflow: TextOverflow.ellipsis),
    onTap: onTap,
  );
}

void _openSearchHit(BuildContext context, MusicSession session, SearchHit hit) {
  final kind = switch (hit.kind) {
    'album' => 'Album',
    'artist' || 'profile' => 'Artist',
    'playlist' => 'Playlist',
    _ => null,
  };
  if (kind == null) return;
  openScreen(
      context,
      CollectionPage(
          s: session,
          title: hit.title,
          items: const [],
          kind: kind,
          providerId: hit.id));
}

List<Widget> _groupedSearchHits(
    Iterable<SearchHit> hits, Widget Function(SearchHit) build) {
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
