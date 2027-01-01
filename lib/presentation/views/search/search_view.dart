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
  String? _keyboardSuggestion;

  KeyEventResult _suggestionKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isShiftPressed ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final state = widget.s.search.state;
    final suggestions = state.suggestions;
    if (state.submitted || suggestions.isEmpty) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final index = suggestions.indexOf(_keyboardSuggestion ?? '');
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      final next = key == LogicalKeyboardKey.arrowDown
          ? min(index + 1, suggestions.length - 1)
          : index - 1;
      setState(() => _keyboardSuggestion = next < 0 ? null : suggestions[next]);
      return KeyEventResult.handled;
    }
    if (index >= 0 && key == LogicalKeyboardKey.escape) {
      setState(() => _keyboardSuggestion = null);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  static const _mainCategories = [
    'All',
    'Songs',
    'Albums',
    'Artists',
    'Playlists'
  ];
  static const _moreCategoryNames = [
    'Community Playlists',
    'Profiles',
    'Videos',
    'Podcasts',
    'Episodes'
  ];
  @override
  void initState() {
    super.initState();
    ctrl = TextEditingController(text: widget.s.search.state.query);
    scrollController = ScrollController()..addListener(_loadMoreWhenNearEnd);
    DesktopSearch.instance.picked.addListener(_pickedChanged);
  }

  /// The top bar field's arrow keys moved over the suggestions.
  void _pickedChanged() {
    if (mounted && _compact) {
      setState(() => _keyboardSuggestion = DesktopSearch.instance.picked.value);
    }
  }

  void _loadMoreWhenNearEnd() {
    if (!scrollController.hasClients) return;
    final state = widget.s.search.state;
    if (state.submitted &&
        state.category != 'All' &&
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
    DesktopSearch.instance.picked.removeListener(_pickedChanged);
    ctrl.dispose();
    scrollController
      ..removeListener(_loadMoreWhenNearEnd)
      ..dispose();
    super.dispose();
  }

  void search(String text) {
    ctrl.text = text;
    _keyboardSuggestion = null;
    widget.s.search.query(text);
  }

  void submitSearch(String text) {
    ctrl.text = text;
    _keyboardSuggestion = null;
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
          _keyboardSuggestion = null;
          ctrl.value = TextEditingValue(
              text: s.search.state.query,
              selection:
                  TextSelection.collapsed(offset: s.search.state.query.length));
        }
        final hits = q.isNotEmpty
            ? s.personalizeSearchHits(s.search.state.items)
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
        final top = category == 'All' &&
                q.isNotEmpty &&
                s.search.state.submitted &&
                !s.search.state.loading
            ? bestSearchMatch(q, hits)
            : null;
        final listHits = top == null
            ? hits
            : hits.where((hit) => !identical(hit, top)).toList();
        final submittedResults =
            s.search.state.submitted && !s.search.state.loading;
        // Owned music is a footnote under real results, but the main answer
        // when the provider has nothing (offline, errors, no hits).
        final mineAll = q.isEmpty || s.offline
            ? SearchLibraryMatches.empty
            : s.libraryMatches(q);
        final mine = !s.search.state.submitted || hits.isEmpty
            ? mineAll
            : category == 'All'
                ? withoutProviderHits(mineAll, hits)
                : SearchLibraryMatches.empty;
        final desktop = Features.current.has(Feature.desktopInput);
        final sideBySide = _compact &&
            MediaQuery.sizeOf(context).width >= 1100 &&
            category == 'All';
        final suggestions = s.search.state.suggestions;
        final field = TextField(
            controller: ctrl,
            onChanged: (text) {
              _keyboardSuggestion = null;
              s.search.query(text);
            },
            onSubmitted: (text) {
              final selected = _keyboardSuggestion;
              if (desktop &&
                  !s.search.state.submitted &&
                  selected != null &&
                  suggestions.contains(selected)) {
                submitSearch(selected);
              } else {
                s.search.submit(text);
              }
            },
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
                hintText: 'Songs, albums, artists',
                prefixIcon: PhosphorAssetIcon.fromMaterialIcon(Icons.search),
                suffixIcon: ctrl.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () => search(''),
                        icon:
                            PhosphorAssetIcon.fromMaterialIcon(Icons.close))));
        Widget suggestionTile(String suggestion) => ListTile(
            contentPadding: EdgeInsets.zero,
            selected: desktop && _keyboardSuggestion == suggestion,
            leading: PhosphorAssetIcon.fromMaterialIcon(Icons.search),
            title: Text(suggestion),
            trailing: IconButton(
                tooltip: 'Use suggestion',
                onPressed: () => search(suggestion),
                icon: PhosphorAssetIcon.fromMaterialIcon(Icons.north_west)),
            onTap: () => submitSearch(suggestion));
        // A new answer cascades in; typing and paging do not replay it.
        final revealEpoch = submittedResults
            ? ('results', q, category)
            : q.isEmpty
                ? ('idle', category)
                : 'typing';
        return Page(
            title: 'Search',
            edgeToEdge: true,
            // The tab cross-fade brings the header; results cascade below.
            animateEntrance: false,
            child: RevealScope(
                epoch: revealEpoch,
                child: GutterScope(child: ListView(
                controller: scrollController,
                padding: pageListInsets(context),
                children: [
                  // The field and chips stay put; what they find cascades.
                  ...guttered([
                  if (_compact)
                    const SizedBox.shrink()
                  else if (desktop)
                    Focus(
                        canRequestFocus: false,
                        skipTraversal: true,
                        onKeyEvent: _suggestionKey,
                        child: field)
                  else
                    field,
                  if (desktop &&
                      q.isNotEmpty &&
                      !s.search.state.submitted &&
                      suggestions.isNotEmpty) ...[
                    const SectionTitle('Suggestions'),
                    ...suggestions.map(suggestionTile),
                  ],
                  SizedBox(height: _compact ? 4 : 12),
                  ChipWrap(children: [
                    for (final c in [
                      ..._mainCategories,
                      if (_moreCategories ||
                          _moreCategoryNames.contains(category))
                        ..._moreCategoryNames
                    ])
                      ChoiceChip(
                          label: Text(c),
                          selected: category == c,
                          onSelected: (_) => s.search.category(c)),
                    if (!_moreCategories &&
                        !_moreCategoryNames.contains(category))
                      ActionChip(
                          label: const Text('More'),
                          onPressed: () =>
                              setState(() => _moreCategories = true)),
                  ]),
                  const SizedBox(height: 20),
                  ]),
                  ...revealed(guttered([
                  if (s.offline)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Row(children: [
                          PhosphorAssetIcon.fromMaterialIcon(
                              Icons.offline_pin_outlined,
                              size: 20),
                          const SizedBox(width: 8),
                          const Expanded(
                              child: Text('Searching your offline library'))
                        ])),
                  if (top != null && !sideBySide) ...[
                    const SectionTitle('Top result'),
                    _TopResultCard(
                        s: s,
                        hit: top,
                        found: found,
                        onOpened: () => s.rememberSearch(ctrl.text)),
                    const SizedBox(height: 16),
                  ],
                  if (q.isEmpty) ...[
                    if (s.search.state.recentItems.isNotEmpty) ...[
                      const SectionTitle('Recently opened'),
                      ...s.search.state.recentItems
                          .take(5)
                          .map((hit) => _recentItemTile(context, s, hit)),
                      const SizedBox(height: 16),
                    ],
                    if (s.topArtistSongs().isNotEmpty) ...[
                      const SectionTitle('Your artists'),
                      ChipWrap(spacing: 16, children: [
                        for (final song in s.topArtistSongs())
                          InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => openArtist(context, s, song),
                              child: SizedBox(
                                  width: 80,
                                  child: Column(children: [
                                    ClipOval(child: Art(song: song, size: 72)),
                                    const SizedBox(height: 6),
                                    Text(song.artist,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.center,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall),
                                  ]))),
                      ]),
                      const SizedBox(height: 16),
                    ],
                    if (s.recentTracks.isNotEmpty) ...[
                      const SectionTitle('Recently played'),
                      ...s.recentTracks
                          .take(s.topArtistSongs().isNotEmpty ? 4 : 8)
                          .map((song) => TrackRow(
                                song: song,
                                s: s,
                                onPlay: () => s.playFromCollection(
                                    song, s.recentTracks,
                                    source: const QueueSource(
                                        'Recently played', '')),
                              )),
                      const SizedBox(height: 16),
                    ],
                    Row(children: [
                      const Expanded(child: SectionTitle('Recent searches')),
                      if (s.recent.isNotEmpty ||
                          s.search.state.recentItems.isNotEmpty)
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
                    ..._recentLayout(s.recent.map((text) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading:
                            PhosphorAssetIcon.fromMaterialIcon(Icons.history),
                        title: Text(text),
                        onTap: () => submitSearch(text),
                        trailing: IconButton(
                            tooltip: 'Remove recent search',
                            onPressed: () {
                              s.removeRecent(text);
                            },
                            icon: PhosphorAssetIcon.fromMaterialIcon(
                                Icons.close,
                                size: 18)))).toList()),
                    const SizedBox(height: 12),
                    if (s.supportsMoods && !s.offline) ...[
                      _MoodBrowse(s: s),
                      const SizedBox(height: 16),
                    ],
                    if (!s.hasListeningTaste)
                      const SectionTitle('Explore your sound'),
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
                          ]
                              .map((t) => ActionChip(
                                  label: Text(t), onPressed: () => search(t)))
                              .toList()),
                    const SizedBox(height: 24)
                  ],
                  if (q.isNotEmpty && !s.search.state.submitted) ...[
                    if (s.search.state.loading)
                      const LinearProgressIndicator(minHeight: 2),
                    ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading:
                            PhosphorAssetIcon.fromMaterialIcon(Icons.search),
                        title: Text('Search for "${ctrl.text.trim()}"'),
                        onTap: () => submitSearch(ctrl.text.trim())),
                    ...s.matchingRecentSearches(q).map((text) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading:
                            PhosphorAssetIcon.fromMaterialIcon(Icons.history),
                        title: Text(text),
                        onTap: () => submitSearch(text))),
                    if (!desktop && suggestions.isNotEmpty) ...[
                      const SectionTitle('Suggestions'),
                      ...suggestions.map(suggestionTile),
                    ],
                    if (s.search.state.related.isNotEmpty) ...[
                      const SectionTitle('Related items'),
                      ...s.search.state.related.map((song) => TrackRow(
                            song: song,
                            s: s,
                            onPlay: () {
                              s.rememberSearch(ctrl.text);
                              s.rememberSearchSong(song);
                              s.playFromCollection(song, s.search.state.related,
                                  source: _searchSource(s));
                            },
                          )),
                    ],
                  ],
                  if (s.search.state.loading)
                    const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(child: CircularProgressIndicator())),
                  if (s.search.state.error.isNotEmpty &&
                      hits.isEmpty &&
                      mine.isEmpty)
                    EmptyView(
                        title: 'Search unavailable',
                        message: s.search.state.error,
                        action: TextButton(
                            onPressed: s.search.retry,
                            child: const Text('Retry'))),
                  if (q.isNotEmpty &&
                      s.search.state.submitted &&
                      empty &&
                      mine.isEmpty &&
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
                    if (category == 'All' && q.isNotEmpty)
                      ..._allResults(context, s, listHits,
                          topCard: sideBySide && top != null
                              ? _TopResultCard(
                                  s: s,
                                  hit: top,
                                  found: found,
                                  onOpened: () => s.rememberSearch(ctrl.text))
                              : null)
                    else ...[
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
                                s.playFromCollection(song, found,
                                    source: _searchSource(s));
                              });
                        })
                      else if (category == 'Albums' ||
                          category == 'Artists' ||
                          category == 'Profiles' ||
                          category == 'Playlists' ||
                          category == 'Community Playlists')
                        ..._browseHits(
                            context,
                            s,
                            category == 'Albums'
                                ? albumResults
                                : category == 'Artists'
                                    ? artistResults
                                    : category == 'Profiles'
                                        ? hits
                                        : playlistHits,
                            category: category,
                            providerGroups: providerPlaylistGroups,
                            localPlaylists: playlistResults)
                      else
                        ..._groupedSearchHits(
                            listHits,
                            (hit) => hit.song != null
                                ? TrackRow(
                                    song: hit.song!,
                                    s: s,
                                    onPlay: () {
                                      s.rememberSearch(ctrl.text);
                                      s.rememberSearchSong(hit.song!);
                                      s.playFromCollection(hit.song!, found,
                                          source: _searchSource(s));
                                    })
                                : _searchHitTile(context, hit,
                                    onTap: () =>
                                        _openSearchHit(context, s, hit)))
                    ],
                  ],
                  if (q.isNotEmpty &&
                      !mine.isEmpty &&
                      (s.search.state.submitted ? submittedResults : true))
                    ..._libraryMatchesBlock(context, s, mine,
                        all: _allMine,
                        onToggle: () => setState(() => _allMine = !_allMine)),
                  if (s.search.state.loadingMore)
                    const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(child: CircularProgressIndicator())),
                  if (!s.search.state.loadingMore &&
                      s.search.state.nextPageToken != null &&
                      category != 'All')
                    TextButton.icon(
                        onPressed: s.search.loadMore,
                        icon: PhosphorAssetIcon.fromMaterialIcon(
                            s.search.state.error.isEmpty
                                ? Icons.expand_more
                                : Icons.refresh),
                        label: Text(s.search.state.error.isEmpty
                            ? 'Load more results'
                            : 'Retry more results')),
                  ])),
                ]))));
      });

  void _seeAll(String name) => widget.s.search.category(name);

  Widget _sectionHeader(String title, {VoidCallback? onSeeAll}) =>
      Row(children: [
        Expanded(child: SectionTitle(title)),
        if (onSeeAll != null)
          TextButton(onPressed: onSeeAll, child: const Text('See all')),
      ]);

  void _openHit(BuildContext context, MusicSession s, SearchHit hit) {
    s.rememberSearch(ctrl.text);
    _openSearchHit(context, s, hit);
  }

  /// The "All" page: Songs, Artists, Albums, Playlists, then Videos, each a
  /// short preview of its own category with a See all link.
  List<Widget> _allResults(
      BuildContext context, MusicSession s, List<SearchHit> hits,
      {Widget? topCard}) {
    bool isVideo(SearchHit hit) =>
        hit.sectionTitle.toLowerCase().contains('video');
    final songHits =
        hits.where((hit) => hit.song != null && !isVideo(hit)).toList();
    final videoHits =
        hits.where((hit) => hit.song != null && isVideo(hit)).toList();
    final artists = hits.where((hit) => hit.kind == 'artist').toList();
    final albums = hits.where((hit) => hit.kind == 'album').toList();
    final playlists = hits.where((hit) => hit.kind == 'playlist').toList();
    final songs = songHits.map((hit) => hit.song!).toList();
    Widget track(Song song, List<Song> queue) => TrackRow(
        song: song,
        s: s,
        onPlay: () {
          s.rememberSearch(ctrl.text);
          s.rememberSearchSong(song);
          s.playFromCollection(song, queue, source: _searchSource(s));
        });
    const songCap = 5, artistCap = 8, rowCap = 4, videoCap = 3;
    return [
      if (topCard != null) ...[
        // A wide window: the best match beside the top songs.
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 400,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [const SectionTitle('Top result'), topCard])),
          const SizedBox(width: 24),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                _sectionHeader('Songs',
                    onSeeAll: songs.length > 4 ? () => _seeAll('Songs') : null),
                ...songs.take(4).map((song) => track(song, songs)),
              ])),
        ]),
        const SizedBox(height: 16),
      ] else if (songs.isNotEmpty) ...[
        _sectionHeader('Songs',
            onSeeAll: songs.length > songCap ? () => _seeAll('Songs') : null),
        ...songs.take(songCap).map((song) => track(song, songs)),
        const SizedBox(height: 16),
      ],
      if (artists.isNotEmpty) ...[
        _sectionHeader('Artists',
            onSeeAll:
                artists.length > artistCap ? () => _seeAll('Artists') : null),
        ChipWrap(spacing: 16, children: [
          for (final hit in artists.take(artistCap))
            InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _openHit(context, s, hit),
                child: SizedBox(
                    width: 80,
                    child: Column(children: [
                      ClipOval(
                          child: SizedBox.square(
                              dimension: 72,
                              child: _hitImage(context, hit, 72))),
                      const SizedBox(height: 6),
                      Text(hit.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall),
                    ]))),
        ]),
        const SizedBox(height: 16),
      ],
      if (albums.isNotEmpty) ...[
        _sectionHeader('Albums',
            onSeeAll: albums.length > rowCap ? () => _seeAll('Albums') : null),
        ...albums.take(rowCap).map((hit) => _searchHitTile(context, hit,
            onTap: () => _openHit(context, s, hit))),
        const SizedBox(height: 16),
      ],
      if (playlists.isNotEmpty) ...[
        _sectionHeader('Playlists',
            onSeeAll:
                playlists.length > rowCap ? () => _seeAll('Playlists') : null),
        ...playlists.take(rowCap).map((hit) => _searchHitTile(context, hit,
            onTap: () => _openHit(context, s, hit))),
        const SizedBox(height: 16),
      ],
      if (videoHits.isNotEmpty) ...[
        _sectionHeader('Videos',
            onSeeAll:
                videoHits.length > videoCap ? () => _seeAll('Videos') : null),
        ...videoHits.take(videoCap).map(
            (hit) => track(hit.song!, videoHits.map((v) => v.song!).toList())),
        const SizedBox(height: 16),
      ],
    ];
  }

  /// Results of one non-song category as plain rows.
  List<Widget> _browseHits(
      BuildContext context, MusicSession s, List<SearchHit> hits,
      {required String category,
      required Map<String, List<Song>> providerGroups,
      required List<String> localPlaylists}) {
    final playlistCategory =
        category == 'Playlists' || category == 'Community Playlists';
    if (hits.isNotEmpty) {
      return _groupedSearchHits(
          hits,
          (hit) => _searchHitTile(context, hit,
              onTap: () => _openHit(context, s, hit)));
    }
    if (!playlistCategory) return const [];
    if (localPlaylists.isNotEmpty) {
      return localPlaylists
          .map((p) => ListTile(
              leading: PhosphorAssetIcon.fromMaterialIcon(Icons.queue_music),
              title: Text(p),
              subtitle: Text('${s.playlistTracks[p]?.length ?? 0} tracks'),
              onTap: () {
                s.rememberSearch(ctrl.text);
                openScreen(
                    context,
                    CollectionPage(
                        s: s, title: p, items: const [], kind: 'Playlist'));
              }))
          .toList();
    }
    return providerGroups.entries.map((entry) {
      final tracks = entry.value, sample = tracks.first;
      return ListTile(
        leading: Art(song: sample, size: 48),
        title: Text(sample.providerPlaylistName ?? sample.title),
        subtitle: Text('${tracks.length} tracks'),
        onTap: () {
          s.rememberSearch(ctrl.text);
          openScreen(
              context,
              CollectionPage(
                  s: s,
                  title: sample.providerPlaylistName ?? sample.title,
                  items: tracks,
                  kind: 'Playlist',
                  providerId: entry.key));
        },
      );
    }).toList();
  }
}

/// Provider artwork at [size], or the wave mark when there is none.
QueueSource _searchSource(MusicSession s) {
  final query = s.search.state.query.trim();
  return QueueSource('Search', query.isEmpty ? '' : '"$query"');
}

Widget _hitImage(BuildContext context, SearchHit hit, double size) {
  final url = hit.artworkUrl;
  if (url == null) return ArtworkPlaceholder(size: size);
  final pixels = (size * MediaQuery.devicePixelRatioOf(context)).round();
  return Image(
      image: ResizeImage(artworkImageProvider(sizedArtworkUrl(url, pixels)!),
          width: pixels, height: pixels),
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => ArtworkPlaceholder(size: size));
}

Widget _searchHitTile(BuildContext context, SearchHit hit,
    {VoidCallback? onTap, Widget? trailing}) {
  return ListTile(
    contentPadding: EdgeInsets.zero,
    leading: collectionArtworkFrame(
      kind: switch (hit.kind) {
        'artist' || 'profile' => 'Artist',
        'playlist' => 'Playlist',
        _ => 'Album',
      },
      variant: collectionArtworkVariant(hit.id),
      child: SizedBox.square(dimension: 48, child: _hitImage(context, hit, 48)),
    ),
    title: Text(hit.title, maxLines: 1, overflow: TextOverflow.ellipsis),
    subtitle: Text(hit.subtitle.isEmpty ? hit.kind : hit.subtitle,
        maxLines: 1, overflow: TextOverflow.ellipsis),
    onTap: onTap,
    trailing: trailing,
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

Widget _recentItemTile(BuildContext context, MusicSession s, SearchHit hit) {
  final song = hit.song;
  if (song != null) {
    return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Art(song: song, size: 48),
        title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle:
            Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
        onTap: () =>
            s.playFromCollection(song, [song], source: _searchSource(s)),
        trailing: IconButton(
            tooltip: 'Remove from recently opened',
            onPressed: () => s.search.removeRecentItem(hit),
            icon: PhosphorAssetIcon.fromMaterialIcon(Icons.close, size: 18)));
  }
  return _searchHitTile(context, hit,
      onTap: () => _openSearchHit(context, s, hit),
      trailing: IconButton(
          tooltip: 'Remove from recently opened',
          onPressed: () => s.search.removeRecentItem(hit),
          icon: PhosphorAssetIcon.fromMaterialIcon(Icons.close, size: 18)));
}

List<Widget> _libraryMatchesBlock(
    BuildContext context, MusicSession s, SearchLibraryMatches mine,
    {required bool all, required VoidCallback onToggle}) {
  final more = mine.songs.length > 3 || mine.collections.length > 3;
  return [
    Row(children: [
      const Expanded(child: SectionTitle('In your library')),
      if (more)
        TextButton(
            onPressed: onToggle, child: Text(all ? 'Show less' : 'See all')),
    ]),
    ...mine.songs.take(all ? 20 : 3).map((song) => TrackRow(
        song: song,
        s: s,
        onPlay: () {
          s.rememberSearchSong(song);
          s.playFromCollection(song, mine.songs,
              source: const QueueSource('Your library', ''));
        })),
    ...mine.collections.take(all ? 12 : 3).map((item) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: collectionArtworkFrame(
            kind: item.kind,
            variant: collectionArtworkVariant(item.id),
            child: item.tracks.isNotEmpty
                ? Art(song: item.tracks.first, size: 48)
                : const ArtworkPlaceholder(size: 48)),
        title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
            item.hint.trim().isEmpty
                ? item.kind
                : '${item.kind} · ${item.hint}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis),
        onTap: () => openCollectionPreview(context, s, item))),
    const SizedBox(height: 16),
  ];
}

/// Compact variant of the theme's filled buttons for use inside cards.
final _cardButton = FilledButton.styleFrom(
    minimumSize: const Size(0, 40),
    padding: const EdgeInsets.symmetric(horizontal: 14),
    textStyle: const TextStyle(
        fontFamily: StudioFonts.body, fontSize: 14, fontWeight: FontWeight.w600));

/// The best match for the query: large artwork, its kind, and quick actions.
/// Flat, like [TrackRow]; only the buttons carry fill.
class _TopResultCard extends StatelessWidget {
  const _TopResultCard(
      {required this.s,
      required this.hit,
      required this.found,
      required this.onOpened});
  final MusicSession s;
  final SearchHit hit;
  final List<Song> found;
  final VoidCallback onOpened;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final song = hit.song;
    final artist = hit.kind == 'artist' || hit.kind == 'profile';
    final kindLabel = switch (hit.kind) {
      'artist' || 'profile' => 'Artist',
      'album' => 'Album',
      'playlist' => 'Playlist',
      _ => 'Song',
    };
    void open() {
      onOpened();
      if (song != null) {
        s.rememberSearchSong(song);
        s.playFromCollection(song, found, source: _searchSource(s));
      } else {
        _openSearchHit(context, s, hit);
      }
    }

    final art = song != null
        ? Art(song: song, size: 96)
        : SizedBox.square(
            dimension: 96,
            child: collectionArtworkFrame(
                kind: artist ? 'Artist' : kindLabel,
                variant: collectionArtworkVariant(hit.id),
                child: hit.artworkUrl == null
                    ? ArtworkPlaceholder(person: artist)
                    : Image(
                        image: ResizeImage(
                            artworkImageProvider(
                                sizedArtworkUrl(hit.artworkUrl, 192)!),
                            width: 192,
                            height: 192),
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            const Center(child: WaveMark(size: 32)))));
    final id = hit.id;
    final followed = artist && s.library.hasSavedCollection('Artist', id);
    // Flat like TrackRow: no filled card over the shared artwork backdrop.
    return Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(Radii.control),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            key: const ValueKey('top-result'),
            borderRadius: BorderRadius.circular(Radii.control),
            onTap: open,
            child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(children: [
                  ClipRRect(
                      borderRadius: BorderRadius.circular(artist ? 48 : 12),
                      child: art),
                  const SizedBox(width: 16),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(hit.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge),
                        const SizedBox(height: 4),
                        Text(_topResultSubtitle(kindLabel, hit.subtitle),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant)),
                        const SizedBox(height: 10),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          FilledButton.icon(
                              style: _cardButton,
                              onPressed: open,
                              icon: PhosphorAssetIcon.fromMaterialIcon(
                                  song != null
                                      ? Icons.play_arrow_rounded
                                      : switch (hit.kind) {
                                          'artist' || 'profile' => Icons.person,
                                          'album' => Icons.album,
                                          _ => Icons.queue_music
                                        },
                                  size: 20),
                              label: Text(song != null ? 'Play' : 'Open')),
                          if (song != null)
                            FilledButton.tonalIcon(
                                style: _cardButton,
                                onPressed: () => s.addToQueue(song),
                                icon: PhosphorAssetIcon.fromMaterialIcon(
                                    Icons.queue_music,
                                    size: 20),
                                label: const Text('Queue')),
                          if (artist && !followed)
                            FilledButton.tonalIcon(
                                style: _cardButton,
                                onPressed: () => s.library.saveCollection(
                                    SavedCollection(
                                        kind: 'Artist',
                                        providerId: id,
                                        title: hit.title,
                                        artworkUrl: hit.artworkUrl)),
                                icon: PhosphorAssetIcon.fromMaterialIcon(
                                    Icons.bookmark_add_outlined,
                                    size: 20),
                                label: const Text('Follow')),
                          if (artist && followed)
                            FilledButton.tonalIcon(
                                style: _cardButton,
                                onPressed: () => s.library
                                    .removeSavedCollection('Artist', id),
                                icon: PhosphorAssetIcon.fromMaterialIcon(
                                    Icons.check,
                                    size: 20),
                                label: const Text('Following')),
                        ]),
                      ])),
                ]))));
  }
}

/// "Browse all": the provider's mood and genre tiles plus a charts tile.
class _MoodBrowse extends StatefulWidget {
  const _MoodBrowse({required this.s});
  final MusicSession s;
  @override
  State<_MoodBrowse> createState() => _MoodBrowseState();
}

class _MoodBrowseState extends State<_MoodBrowse> {
  List<MoodGroup> _groups = const [];
  bool _loaded = false;
  @override
  void initState() {
    super.initState();
    unawaited(widget.s.loadMoodGroups().then((groups) {
      if (mounted)
        setState(() {
          _groups = groups;
          _loaded = true;
        });
    }));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final charts = s.chartSections;
    if (_groups.isEmpty && charts.isEmpty) {
      return _loaded
          ? const SizedBox.shrink()
          : const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(minHeight: 2));
    }
    // Neutral surface tiles; the provider's colour survives as a small
    // marker so moods stay recognisable without tinting the shell.
    Widget tile(String title, VoidCallback onTap, {int? color}) {
      final studio = context.studio;
      final radius = BorderRadius.circular(_compact ? 8 : Radii.control);
      final label = Text(title,
          maxLines: _compact ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleSmall);
      return Material(
          color: studio.surface,
          borderRadius: radius,
          child: InkWell(
              borderRadius: radius,
              onTap: onTap,
              child: Padding(
                  padding: _compact
                      ? const EdgeInsets.all(12)
                      : const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  child: Row(
                      crossAxisAlignment: _compact
                          ? CrossAxisAlignment.start
                          : CrossAxisAlignment.center,
                      children: [
                        Container(
                            width: 4,
                            height: _compact ? 40 : 20,
                            decoration: BoxDecoration(
                                color: color != null
                                    ? Color(color | 0xFF000000)
                                    : studio.borderStrong,
                                borderRadius: BorderRadius.circular(2))),
                        const SizedBox(width: Space.s12),
                        Expanded(
                            child: _compact
                                ? SizedBox(
                                    height: 48,
                                    child: Align(
                                        alignment: Alignment.topLeft,
                                        child: label))
                                : label),
                      ]))));
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SectionTitle('Browse all'),
      LayoutBuilder(builder: (context, box) {
        final columns = _compact
            ? DesktopTokens.compact.gridColumns(box.maxWidth, minCard: 200)
            : box.maxWidth >= 720
            ? 4
            : box.maxWidth >= 480
                ? 3
                : 2;
        final width = (box.maxWidth - (columns - 1) * 10) / columns;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          if (charts.isNotEmpty)
            SizedBox(
                width: width,
                child: tile('Top charts', () {
                  final tracks = <String, Song>{
                    for (final section in charts)
                      for (final song in section.tracks) song.id: song
                  }.values.toList();
                  openScreen(
                      context,
                      CollectionPage(
                          s: s,
                          title: 'Top charts',
                          items: tracks,
                          kind: 'Mix'));
                })),
          for (final group in _groups)
            for (final mood in group.tiles.take(_groups.length == 1 ? 40 : 14))
              SizedBox(
                  width: width,
                  child: tile(mood.title,
                      () => openScreen(context, MoodPage(s: s, tile: mood)),
                      color: mood.color)),
        ]);
      }),
    ]);
  }
}

/// One mood or genre: the provider's shelves, led by searches over your
/// artists and limited to music that fits what you play.
class MoodPage extends StatefulWidget {
  const MoodPage({super.key, required this.s, required this.tile});
  final MusicSession s;
  final MoodTile tile;
  @override
  State<MoodPage> createState() => _MoodPageState();
}

class _MoodPageState extends State<MoodPage> {
  HomeChipPage? _page;
  String _error = '';
  bool _loading = true;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final page = await widget.s.moodPage(widget.tile);
      if (!mounted || generation != _generation) return;
      setState(() {
        _page = page;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = error.toString().contains('empty')
            ? 'Nothing to show for ${widget.tile.title} right now.'
            : 'Could not load ${widget.tile.title}. Check your connection.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => DetailFrame(
      s: widget.s,
      title: widget.tile.title,
      edgeToEdge: true,
      // Built under the frame so it sees the mini player's clearance.
      child: Builder(
          builder: (context) =>
              GutterScope(child: ListView(padding: pageListInsets(context), children: guttered([
                ..._chipPageWidgets(context, widget.s, _page ?? HomeChipPage(),
                    loading: _loading, error: _error, onRetry: _load),
                const SizedBox(height: 16),
              ])))));
}

/// "Artist · 124m monthly audience": the provider's subtitle often already
/// starts with the kind, so the label is not repeated.
String _topResultSubtitle(String kindLabel, String subtitle) {
  final cleaned = subtitle
      .replaceFirst(
          RegExp(
              r'^\s*(artist|album|playlist|song|single|ep|video)\s*[•·\-]\s*',
              caseSensitive: false),
          '')
      .trim();
  return cleaned.isEmpty || cleaned.toLowerCase() == kindLabel.toLowerCase()
      ? kindLabel
      : '$kindLabel · $cleaned';
}

/// Recent searches as one column, or two on the compact desktop.
List<Widget> _recentLayout(List<Widget> tiles) {
  if (!_compact || tiles.length < 2) return tiles;
  return [
    LayoutBuilder(
        builder: (context, box) => Wrap(runSpacing: 0, spacing: 16, children: [
              for (final tile in tiles)
                SizedBox(width: (box.maxWidth - 16) / 2 - .5, child: tile),
            ]))
  ];
}
