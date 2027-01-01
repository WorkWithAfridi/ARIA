part of '../../../app/app.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, required this.s});
  final MusicSession s;
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  MusicSession get s => widget.s;
  LibraryBrowseViewModel get _browse => s.libraryBrowse;
  @override
  void initState() {
    super.initState();
    // The search text is never kept; filter, sort and layout are.
    _browse.query('');
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _createPlaylist() async {
    final title = await playlistNameDialog(context, s);
    if (!mounted || title == null) return;
    _search.clear();
    _browse.query('');
    _browse.filter(LibraryFilter.playlists);
  }

  Future<void> _importPlaylist() async {
    await importPlaylist(context, s);
    if (!mounted || s.playlistImport.state.playlist == null) return;
    _search.clear();
    _browse.query('');
    _browse.filter(LibraryFilter.playlists);
  }

  void _clearSearch() {
    _search.clear();
    _browse.query('');
  }

  /// Compact desktop: chips on the left; create, search, sort and layout on
  /// the right, all on one 36 px line.
  Widget _compactToolbar(
      BuildContext context, LibraryBrowseState state, LibraryFeed feed) {
    const labels = {
      LibraryFilter.all: 'All',
      LibraryFilter.playlists: 'Playlists',
      LibraryFilter.albums: 'Albums',
      LibraryFilter.artists: 'Artists',
    };
    return Wrap(
        spacing: 16,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ChipWrap(children: [
            for (final filter in LibraryFilter.values)
              ChoiceChip(
                  label: Text(labels[filter]!),
                  selected: state.filter == filter,
                  onSelected: (_) => _browse.filter(filter)),
          ]),
          Row(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
                width: 220,
                height: 32,
                child: TextField(
                    controller: _search,
                    focusNode: _searchFocus,
                    onChanged: _browse.query,
                    textInputAction: TextInputAction.search,
                    style: Theme.of(context).textTheme.bodyMedium,
                    decoration: InputDecoration(
                        hintText: 'Search your library',
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 8),
                        prefixIcon: const PhosphorAssetIcon(
                            name: 'magnifying-glass', size: 20),
                        prefixIconConstraints:
                            const BoxConstraints(minWidth: 32, minHeight: 32),
                        suffixIcon: state.query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear library search',
                                onPressed: _clearSearch,
                                icon: const PhosphorAssetIcon(
                                    name: 'x', size: 20)),
                        suffixIconConstraints: const BoxConstraints(
                            minWidth: 32, minHeight: 32)))),
            const SizedBox(width: 8),
            SelectButton(
                label: state.sort.label,
                tooltip: 'Sort collections',
                icon: 'sort-ascending',
                items: (_) => [
                      for (final sort in LibrarySort.values)
                        selectItem(sort.label,
                            selected: sort == state.sort,
                            onTap: () => _browse.sort(sort)),
                    ]),
            const SizedBox(width: 4),
            IconButton(
                tooltip: state.listLayout ? 'Show as grid' : 'Show as list',
                onPressed: () => _browse.setListLayout(!state.listLayout),
                icon: PhosphorAssetIcon(
                    name: state.listLayout ? 'squares-four' : 'list-bullets',
                    size: 20)),
            IconButton(
                tooltip: 'Create playlist',
                onPressed: _createPlaylist,
                icon: const PhosphorAssetIcon(name: 'plus', size: 20)),
            if (s.canImportPlaylists)
              IconButton(
                  tooltip: 'Import playlist',
                  onPressed: _importPlaylist,
                  icon: const PhosphorAssetIcon(
                      name: 'download-simple', size: 20)),
          ]),
        ]);
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [
        SessionAspect.catalog,
        SessionAspect.library,
        SessionAspect.downloads,
        SessionAspect.preferences,
        SessionAspect.listening
      ],
      builder: (context) => BlocBuilder<LibraryBrowseViewModel,
              LibraryBrowseState>(
          bloc: _browse,
          builder: (context, state) {
            final feed = s.libraryFeed;
            final signals = s.librarySignals;
            final items = _browse.visible(feed.collections, signals: signals);
            final saved = _browse.visible(feed.saved, signals: signals);
            final home =
                state.filter == LibraryFilter.all && state.query.trim().isEmpty;
            Widget collectionView(List<CollectionPreview> list) =>
                state.listLayout
                    ? _CollectionRows(s: s, items: list)
                    : CollectionPreviewGrid(s: s, items: list);
            // Changing the filter, layout or sort cascades the collections
            // in again; typing a query does not.
            final content = RevealScope(
                epoch: (state.filter, state.listLayout, state.sort),
                child: GutterScope(child: ListView(
                key: const PageStorageKey('library-scroll'),
                padding: pageListInsets(context),
                children: [
                  // The toolbar, search field and filters stay put.
                  ...guttered([
                  if (_compact)
                    _compactToolbar(context, state, feed)
                  else ...[
                    Text('Your favorites, collections and familiar sounds.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant)),
                    const SizedBox(height: 8),
                    Wrap(spacing: 12, runSpacing: 4, children: [
                      TextButton.icon(
                          onPressed: _createPlaylist,
                          icon: PhosphorAssetIcon.fromMaterialIcon(Icons.add),
                          label: const Text('Create playlist')),
                      if (s.canImportPlaylists)
                        TextButton.icon(
                            onPressed: _importPlaylist,
                            icon: const PhosphorAssetIcon(
                                name: 'download-simple', size: 20),
                            label: const Text('Import playlist')),
                      TextButton.icon(
                          onPressed: feed.liked.isEmpty
                              ? null
                              : () => s.playCollection(feed.liked,
                                  shuffled: true,
                                  source: const QueueSource('Liked Songs', '')),
                          icon:
                              PhosphorAssetIcon.fromMaterialIcon(Icons.shuffle),
                          label: const Text('Shuffle likes')),
                    ]),
                    const SizedBox(height: 12),
                    TextField(
                        controller: _search,
                        focusNode: _searchFocus,
                        onChanged: _browse.query,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                            labelText: 'Search your library',
                            prefixIcon: PhosphorAssetIcon.fromMaterialIcon(
                                Icons.search),
                            suffixIcon: state.query.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Clear library search',
                                    onPressed: _clearSearch,
                                    icon: PhosphorAssetIcon.fromMaterialIcon(
                                        Icons.close)))),
                    const SizedBox(height: 16),
                    ChipWrap(children: [
                      for (final filter in LibraryFilter.values)
                        ChoiceChip(
                            label: Text(switch (filter) {
                              LibraryFilter.all => 'All',
                              LibraryFilter.playlists => 'Playlists',
                              LibraryFilter.albums => 'Albums',
                              LibraryFilter.artists => 'Artists',
                            }),
                            selected: state.filter == filter,
                            onSelected: (_) => _browse.filter(filter)),
                    ]),
                  ],
                  const SizedBox(height: 20),
                  ]),
                  ...revealed(guttered([
                  if (home) ...[
                    CollectionPreviewGrid(s: s, items: feed.shortcuts),
                    const SizedBox(height: 20),
                    if (feed.smart.isNotEmpty) ...[
                      Text('Made from your listening',
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 12),
                      CollectionPreviewGrid(s: s, items: feed.smart),
                      const SizedBox(height: 20),
                    ],
                  ],
                  if (saved.isNotEmpty) ...[
                    Text('Saved',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 12),
                    collectionView(saved),
                    const SizedBox(height: 20),
                  ],
                  if (_compact)
                    Text('Collections',
                        style: Theme.of(context).textTheme.titleMedium)
                  else
                    Row(children: [
                      Expanded(
                          child: Text('Collections',
                              style: Theme.of(context).textTheme.titleLarge)),
                      IconButton(
                          tooltip: state.listLayout
                              ? 'Show as grid'
                              : 'Show as list',
                          onPressed: () =>
                              _browse.setListLayout(!state.listLayout),
                          icon: PhosphorAssetIcon.fromMaterialIcon(
                              state.listLayout
                                  ? Icons.grid_view
                                  : Icons.view_list)),
                      PopupMenuButton<LibrarySort>(
                          tooltip: 'Sort collections',
                          initialValue: state.sort,
                          onSelected: _browse.sort,
                          itemBuilder: (_) => [
                                for (final sort in LibrarySort.values)
                                  CheckedPopupMenuItem(
                                      value: sort,
                                      checked: sort == state.sort,
                                      child: Text(sort.label)),
                              ],
                          child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 8),
                              child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    PhosphorAssetIcon.fromMaterialIcon(
                                        Icons.sort,
                                        size: 18),
                                    const SizedBox(width: 6),
                                    Text(state.sort.label),
                                  ]))),
                    ]),
                  const SizedBox(height: 12),
                  if (items.isNotEmpty)
                    collectionView(items)
                  else if (saved.isEmpty || state.query.trim().isEmpty)
                    EmptyView(
                        title: state.query.trim().isNotEmpty
                            ? 'No matches in your library'
                            : state.filter == LibraryFilter.playlists
                                ? 'Your first playlist'
                                : state.filter == LibraryFilter.albums
                                    ? 'Your albums will live here'
                                    : state.filter == LibraryFilter.artists
                                        ? 'Your artists will live here'
                                        : 'Make this space yours',
                        message: state.query.trim().isNotEmpty
                            ? 'Try another title or artist.'
                            : 'Listen to music, like your favorites or create a playlist to build your collection.',
                        icon: Icons.library_music_outlined,
                        action: state.query.trim().isNotEmpty
                            ? TextButton(
                                onPressed: _clearSearch,
                                child: const Text('Clear search'))
                            : TextButton(
                                onPressed: () => s.selectTab(1),
                                child: const Text('Find music'))),
                  const SizedBox(height: 20),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  Wrap(spacing: 12, runSpacing: 8, children: [
                    if (Features.current.showsDownloads) ...[
                    TextButton.icon(
                        onPressed: () => openScreen(
                            context,
                            CollectionPage(
                                s: s,
                                title: 'Downloads',
                                items: const [],
                                kind: 'Downloads')),
                        icon: PhosphorAssetIcon.fromMaterialIcon(
                            Icons.download_outlined),
                        label: Text('Downloads · ${s.downloaded.length}')),
                    TextButton.icon(
                        onPressed: () => openScreen(
                            context,
                            CollectionPage(
                                s: s,
                                title: 'Offline library',
                                items: const [],
                                kind: 'Offline library')),
                        icon: PhosphorAssetIcon.fromMaterialIcon(
                            Icons.offline_pin_outlined),
                        label: const Text('Offline library')),
                    ],
                    if (LocalLibraryViewModel.available &&
                        s.repository.isOnline)
                      TextButton.icon(
                          onPressed: () =>
                              openScreen(context, LocalFilesPage(s: s)),
                          icon: PhosphorAssetIcon.fromMaterialIcon(
                              Icons.phone_android),
                          label: const Text('On this device')),
                  ]),
                  const SizedBox(height: 16),
                  ])),
                ])));
            return Page(
                title: 'Library',
                edgeToEdge: true,
                s: s,
                // The tab cross-fade brings the header; collections cascade.
                animateEntrance: false,
                child: Features.current.has(Feature.desktopInput)
                    ? _TypeToFilter(
                        field: _searchFocus,
                        controller: _search,
                        onChanged: _browse.query,
                        child: content)
                    : content);
          }));
}

/// Collections as compact rows: cover, title, kind and count.
class _CollectionRows extends StatelessWidget {
  const _CollectionRows({required this.s, required this.items});
  final MusicSession s;
  final List<CollectionPreview> items;
  @override
  Widget build(BuildContext context) => Column(children: [
        for (final item in items)
          ListTile(
              key: ValueKey('row-${item.id}'),
              contentPadding: EdgeInsets.zero,
              minTileHeight: 72,
              leading: SizedBox.square(
                  dimension: 56,
                  child: CollectionArtwork(
                      kind: item.kind,
                      tracks: item.coverTrack == null
                          ? item.tracks
                          : [item.coverTrack!, ...item.tracks],
                      url: item.artworkUrl,
                      size: 56)),
              title: Text(item.title,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('${item.kind} · ${item.hint}',
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: () => openCollectionPreview(context, s, item),
              trailing: item.tracks.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Play ${item.title}',
                      onPressed: () => s.playFromCollection(
                          item.tracks.first, item.tracks,
                          source: QueueSource(item.kind, item.title,
                              id: item.providerId)),
                      icon: PhosphorAssetIcon.fromMaterialIcon(
                          Icons.play_arrow_rounded))),
      ]);
}

class PlaylistRow extends StatelessWidget {
  const PlaylistRow({super.key, required this.s, required this.name});
  final MusicSession s;
  final String name;
  @override
  Widget build(BuildContext context) {
    final tracks = s.tracksForPlaylist(name);
    final a = _compact ? 40.0 : 64.0;
    return SongDropTarget(
        onDrop: (song) {
          s.addPlaylistTrack(name, song);
          ScaffoldMessenger.maybeOf(context)
              ?.showSnackBar(SnackBar(content: Text('Added to $name')));
        },
        child: ListTile(
            minTileHeight: _compact ? 56 : 82,
            shape: _compact
                ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))
                : null,
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            leading: tracks.isEmpty
                ? collectionArtworkFrame(
                    kind: 'Playlist',
                    child: SizedBox(
                        width: a,
                        height: a,
                        child: ColoredBox(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                            child: PhosphorAssetIcon.fromMaterialIcon(
                                Icons.queue_music))))
                : SizedBox.square(
                    dimension: a,
                    child: collectionArtworkFrame(
                        kind: 'Playlist',
                        variant: collectionArtworkVariant(name),
                        child: Art(song: tracks.first, size: a))),
            title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(tracks.isEmpty
                ? '0 Songs'
                : 'By ${tracks.first.artist} · ${tracks.length} Songs'),
            onTap: () => openScreen(
                context,
                CollectionPage(
                    s: s, title: name, items: tracks, kind: 'Playlist')),
            trailing: IconButton.filledTonal(
                style: IconButton.styleFrom(shape: const CircleBorder()),
                tooltip: 'Play $name',
                onPressed: tracks.isEmpty
                    ? null
                    : () => s.playFromCollection(tracks.first, tracks,
                        source: QueueSource('Playlist', name)),
                icon: PhosphorAssetIcon.fromMaterialIcon(Icons.play_arrow_rounded))));
  }
}

class PlaylistList extends StatelessWidget {
  const PlaylistList({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      builder: (context) => DetailFrame(
          s: s,
          title: 'Playlists',
          section: true,
          // Built under the frame so it sees the mini player's clearance.
          child: Builder(
              builder: (context) =>
                  ListView(padding: pageInsets(context), children: [
            if (s.playlists.isEmpty)
              const EmptyView(
                  title: 'Your first playlist',
                  message: 'Collect your favorite sounds in a playlist.'),
            ...s.playlists.map((p) => PlaylistRow(s: s, name: p)),
            const SizedBox(height: 16),
            Align(
                alignment: Alignment.centerLeft,
                child: _compact
                    ? FilledButton.tonalIcon(
                        onPressed: () => playlistNameDialog(context, s),
                        icon: const PhosphorAssetIcon(name: 'plus', size: 20),
                        label: const Text('New playlist'))
                    : FilledButton(
                        onPressed: () => playlistNameDialog(context, s),
                        child: const Text('Create playlist')))
          ]))));
}

class CollectionPage extends StatefulWidget {
  const CollectionPage(
      {super.key,
      required this.s,
      required this.title,
      required this.items,
      this.kind,
      this.providerId,
      this.lookupArtist = false,
      this.generated = false,
      this.artworkTag,
      this.initialArtworkUrl});
  final MusicSession s;
  final String title;
  final List<Song> items;
  final String? kind;
  final String? providerId;
  final bool lookupArtist;
  final Object? artworkTag;
  final String? initialArtworkUrl;
  final bool generated;
  @override
  State<CollectionPage> createState() => _CollectionPageState();
}

class _CollectionPageState extends State<CollectionPage> {
  bool _popularAll = false;
  GeneratedPlaylistViewModel? _generated;
  StreamSubscription<GeneratedPlaylistState>? _generatedSubscription;
  late final String? _playlistId;
  late final ScrollController _scrollController;
  final List<Song> _providerTracks = [];
  final List<ProviderArtistSection> _artistSections = [];
  String? _providerTitle, _providerArtwork, _nextPageToken;
  String? _resolvedArtistId;
  String _providerDescription = '', _providerSubtitle = '';
  bool _providerLoading = false;
  bool _downloadingCollection = false;
  bool _selecting = false;
  final Set<String> _selected = {};

  /// The last row picked, for Shift+click ranges.
  String? _anchor;
  final _likedSearch = TextEditingController();
  final _likedSearchFocus = FocusNode();
  String _likedQuery = '';
  SongSort _songSort = SongSort.newest;
  Map<String, int> _sizes = {};

  Future<void> _downloadCollection() async {
    if (_downloadingCollection) return;
    setState(() => _downloadingCollection = true);
    try {
      while (_nextPageToken != null && !_providerLoading) {
        final previous = _nextPageToken;
        await _loadProviderPage(pageToken: previous);
        if (!mounted) return;
        if (_providerError.isNotEmpty || _nextPageToken == previous) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text(
                  'Could not load every track. Try downloading the collection again.')));
          return;
        }
      }
      for (final song in tracks) {
        if (!s.downloaded.contains(song.id) &&
            !s.downloading.containsKey(song.id)) s.download(song);
      }
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Downloads queued. View progress in Library → Downloads.')));
    } finally {
      if (mounted) setState(() => _downloadingCollection = false);
    }
  }

  String _providerError = '';
  String get title => _providerTitle?.isNotEmpty == true
      ? _providerTitle!
      : s.playlistIds.entries
              .where((e) => e.value == _playlistId)
              .map((e) => e.key)
              .firstOrNull ??
          widget.title;
  MusicSession get s => widget.s;
  @override
  void initState() {
    super.initState();
    _playlistId = widget.providerId == null &&
            (widget.kind == null || widget.kind == 'Playlist')
        ? s.playlistIds[widget.title]
        : null;
    _scrollController = ScrollController()..addListener(_maybeLoadMore);
    if (widget.generated) {
      _generated = GeneratedPlaylistViewModel(s.repository, widget.items,
          register: s.catalog.register, canLoad: () => !s.offline);
      _generatedSubscription = _generated!.stream.listen((_) {
        if (mounted) setState(() {});
      });
      unawaited(_generated!.loadMore(fillInitial: true));
    }
    if (widget.kind == 'Downloads') unawaited(_loadSizes());
    if (widget.lookupArtist ||
        widget.providerId != null &&
            (kind == 'Album' || kind == 'Artist' || kind == 'Playlist')) {
      unawaited(_loadProviderPage());
    }
  }

  @override
  void dispose() {
    _likedSearch.dispose();
    _likedSearchFocus.dispose();
    _generatedSubscription?.cancel();
    _generated?.close();
    _scrollController
      ..removeListener(_maybeLoadMore)
      ..dispose();
    super.dispose();
  }

  void _maybeLoadMore() {
    if (_generated != null) {
      if (_generated!.state.error.isEmpty &&
          _scrollController.hasClients &&
          _scrollController.position.pixels > 0 &&
          _scrollController.position.extentAfter < 400) {
        unawaited(_generated!.loadMore());
      }
      return;
    }
    if (!_scrollController.hasClients ||
        _providerLoading ||
        _nextPageToken == null) return;
    if (_scrollController.position.pixels > 0 &&
        _scrollController.position.extentAfter < 320) {
      unawaited(_loadProviderPage(pageToken: _nextPageToken));
    }
  }

  Future<void> _loadProviderPage({String? pageToken}) async {
    var id = widget.providerId ?? _resolvedArtistId;
    final repository = s.repository;
    final canLookup = widget.lookupArtist &&
        !s.offline &&
        repository is TypedMusicSearchRepository &&
        repository is ProviderCollectionRepository;
    if (_providerLoading || (id == null && !canLookup)) return;
    setState(() {
      _providerLoading = true;
      _providerError = '';
    });
    try {
      if (id == null) {
        final name = widget.title.trim();
        final results = await (repository as TypedMusicSearchRepository)
            .searchItems(name, 'Artists');
        if (!mounted) return;
        final artist = results.items
            .where((hit) =>
                hit.kind == 'artist' &&
                hit.id.trim().isNotEmpty &&
                hit.title.trim().toLowerCase() == name.toLowerCase())
            .firstOrNull;
        if (artist == null) {
          setState(() => _providerLoading = false);
          return;
        }
        id = _resolvedArtistId = artist.id;
      }
      final page = await s.loadProviderCollection(
        kind.toLowerCase(),
        id,
        pageToken: pageToken,
      );
      if (!mounted) return;
      if (page == null) {
        setState(() {
          _providerError = 'Could not load this collection. Pull to retry.';
          _providerLoading = false;
        });
        return;
      }
      setState(() {
        if (page.title.isNotEmpty) _providerTitle = page.title;
        if (page.description.isNotEmpty)
          _providerDescription = page.description;
        if (page.subtitle.isNotEmpty) _providerSubtitle = page.subtitle;
        _providerArtwork ??= page.artworkUrl;
        if (page.sections.isNotEmpty) {
          _artistSections
            ..clear()
            ..addAll(page.sections);
        }
        final known = _providerTracks.map((song) => song.id).toSet();
        _providerTracks.addAll(page.tracks.where((song) => known.add(song.id)));
        _nextPageToken = page.nextPageToken;
        _providerLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _providerError = 'Could not load this collection. Pull to retry.';
        _providerLoading = false;
      });
    }
  }

  String get kind =>
      widget.kind ?? (s.playlists.contains(title) ? 'Playlist' : title);

  /// "Playing from" for songs started on this page.
  QueueSource get _queueSource => kind == title
      ? QueueSource(title, '', id: widget.providerId)
      : QueueSource(kind, title, id: widget.providerId);
  List<Song> get tracks {
    if (_generated != null) return _generated!.state.tracks;
    if (kind == 'Favorites') {
      return _orderSongs(s.resolveIds(s.likes.toList().reversed),
          query: _likedQuery);
    }
    if (kind == 'Recently played') return s.recentTracks;
    if (kind == 'Downloads' || kind == 'Offline library') {
      return _orderSongs(
          s.knownTracks
              .where((x) =>
                  s.downloaded.contains(x.id) ||
                  kind == 'Downloads' &&
                      (s.downloading.containsKey(x.id) ||
                          s.downloads.state.errors.containsKey(x.id)))
              .toList(),
          query: '',
          keepNewest: _songSort == SongSort.newest);
    }
    if (kind == 'Playlist') {
      final songs = _localPlaylist
          ? s.tracksForPlaylist(title)
          : _providerTracks.isNotEmpty
              ? List<Song>.unmodifiable(_providerTracks)
              : widget.items;
      return _orderSongs(songs, query: _likedQuery);
    }
    return _providerTracks.isNotEmpty
        ? List.unmodifiable(_providerTracks)
        : widget.items;
  }

  List<Song> _orderSongs(List<Song> songs,
      {required String query, bool keepNewest = false}) {
    final q = query.trim();
    var out = q.isEmpty
        ? songs
        : songs
            .where((song) => searchTextMatches(
                '${song.title} ${song.artist} ${song.album}', q))
            .toList();
    switch (_songSort) {
      case SongSort.newest:
        break;
      case SongSort.title:
        out = [...out]..sort(
            (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      case SongSort.artist:
        out = [...out]..sort((a, b) {
            final byArtist =
                a.artist.toLowerCase().compareTo(b.artist.toLowerCase());
            return byArtist != 0
                ? byArtist
                : a.title.toLowerCase().compareTo(b.title.toLowerCase());
          });
      case SongSort.album:
        out = [...out]..sort((a, b) {
            final byAlbum =
                a.album.toLowerCase().compareTo(b.album.toLowerCase());
            return byAlbum != 0
                ? byAlbum
                : a.title.toLowerCase().compareTo(b.title.toLowerCase());
          });
      case SongSort.mostPlayed:
        out = [...out]..sort((a, b) =>
            (s.playCounts[b.id] ?? 0).compareTo(s.playCounts[a.id] ?? 0));
      case SongSort.size:
        out = [...out]
          ..sort((a, b) => (_sizes[b.id] ?? 0).compareTo(_sizes[a.id] ?? 0));
    }
    return out;
  }

  bool get _localPlaylist => kind == 'Playlist' && widget.providerId == null;
  bool get _canReorderPlaylist =>
      _localPlaylist &&
      _songSort == SongSort.newest &&
      _likedQuery.trim().isEmpty;

  bool get _canSelect =>
      !(kind == 'Artist' && _artistSections.isNotEmpty) &&
      kind != 'Albums' &&
      kind != 'Artists' &&
      _generated == null;

  void _toggleSelecting() => setState(() {
        _selecting = !_selecting;
        _anchor = null;
        _selected.clear();
      });

  Future<void> _loadSizes() async {
    final sizes = await s.downloads.fileSizes();
    if (mounted) setState(() => _sizes = sizes);
  }

  Future<void> _editDescription() async {
    final controller =
        TextEditingController(text: s.playlistMeta(title).description);
    final text = await showAppDialog<String>(
        context: context,
        builder: (c) => AppDialog(
            title: 'Playlist description',
            message: 'Shown under the playlist name.',
            width: 480,
            content: TextField(
                autofocus: true,
                controller: controller,
                maxLength: 240,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(labelText: 'Description')),
            secondary: DialogAction.close(c),
            primary: DialogAction('Save',
                onPressed: () => Navigator.pop(c, controller.text))));
    Future<void>.delayed(const Duration(milliseconds: 300), controller.dispose);
    if (text != null && mounted) s.setPlaylistDescription(title, text);
  }

  void _chooseCover() {
    final songs = s.tracksForPlaylist(title);
    showAdaptiveSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
                child: ListView(shrinkWrap: true, children: [
              const ListTile(title: Text('Playlist cover')),
              ListTile(
                  leading: PhosphorAssetIcon.fromMaterialIcon(Icons.grid_view),
                  title: const Text('Use a mosaic of the songs'),
                  onTap: () {
                    s.setPlaylistCover(title, null);
                    Navigator.pop(c);
                  }),
              for (final song in songs)
                ListTile(
                    leading: Art(song: song, size: 44),
                    title: Text(song.title,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(song.artist,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: s.playlistMeta(title).coverSongId == song.id
                        ? PhosphorAssetIcon.fromMaterialIcon(Icons.check)
                        : null,
                    onTap: () {
                      s.setPlaylistCover(title, song.id);
                      Navigator.pop(c);
                    }),
            ])));
  }

  Future<void> _saveCopy(List<Song> loaded) async {
    // A provider playlist is paged; load every page before copying.
    while (_nextPageToken != null && !_providerLoading) {
      final previous = _nextPageToken;
      await _loadProviderPage(pageToken: previous);
      if (!mounted) return;
      if (_providerError.isNotEmpty || _nextPageToken == previous) break;
    }
    if (!mounted) return;
    final songs =
        _providerTracks.isNotEmpty ? List<Song>.of(_providerTracks) : loaded;
    if (songs.isEmpty) return;
    final name = s.copyToPlaylist(title, songs);
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved ${songs.length} songs as "$name"')));
  }

  List<Widget> _selectionBar(BuildContext context, List<Song> list) {
    final chosen = list.where((song) => _selected.contains(song.id)).toList();
    final none = chosen.isEmpty;
    void done(String message) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
      _toggleSelecting();
    }

    return [
      Material(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          child: SafeArea(
              top: false,
              child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Wrap(
                      spacing: 4,
                      runSpacing: 0,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('${chosen.length} selected',
                            style: Theme.of(context).textTheme.labelLarge),
                        TextButton(
                            onPressed: () => setState(() {
                                  if (_selected.length == list.length) {
                                    _selected.clear();
                                  } else {
                                    _selected
                                        .addAll(list.map((song) => song.id));
                                  }
                                }),
                            child: Text(_selected.length == list.length
                                ? 'Clear'
                                : 'Select all')),
                        TextButton(
                            onPressed: none
                                ? null
                                : () => _pickPlaylistFor(context, chosen, done),
                            child: const Text('Add to playlist')),
                        TextButton(
                            onPressed: none
                                ? null
                                : () {
                                    for (final song in chosen) {
                                      s.addToQueue(song);
                                    }
                                    done('Added ${chosen.length} to the queue');
                                  },
                            child: const Text('Add to queue')),
                        if (!s.offline &&
                            Features.current.has(Feature.downloads))
                          TextButton(
                              onPressed: none
                                  ? null
                                  : () {
                                      final todo = chosen
                                          .where((song) =>
                                              !s.downloaded.contains(song.id) &&
                                              !s.downloading
                                                  .containsKey(song.id))
                                          .toList();
                                      for (final song in todo) {
                                        s.download(song);
                                      }
                                      done(todo.isEmpty
                                          ? 'Already downloaded'
                                          : 'Downloading ${todo.length} songs');
                                    },
                              child: const Text('Download')),
                        if (_localPlaylist || kind == 'Favorites')
                          TextButton(
                              onPressed: none
                                  ? null
                                  : () {
                                      final ids = chosen
                                          .map((song) => song.id)
                                          .toList();
                                      if (_localPlaylist) {
                                        s.removePlaylistTracks(title, ids);
                                      } else {
                                        s.unlikeMany(ids);
                                      }
                                      done('Removed ${ids.length}');
                                    },
                              child: const Text('Remove')),
                        TextButton(
                            onPressed: _toggleSelecting,
                            child: const Text('Done')),
                      ])))),
    ];
  }

  void _pickPlaylistFor(
      BuildContext context, List<Song> songs, void Function(String) done) {
    showAdaptiveSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
                child: ListView(shrinkWrap: true, children: [
              const ListTile(title: Text('Add to playlist')),
              for (final p in s.playlists)
                if (!(_localPlaylist && p == title))
                  ListTile(
                      title: Text(p),
                      subtitle:
                          Text('${s.playlistTracks[p]?.length ?? 0} tracks'),
                      onTap: () {
                        Navigator.pop(c);
                        final added = s.addPlaylistTracks(p, songs);
                        done(added == songs.length
                            ? 'Added $added to $p'
                            : 'Added $added to $p (${songs.length - added} already there)');
                      }),
              ListTile(
                  leading: PhosphorAssetIcon.fromMaterialIcon(Icons.add),
                  title: const Text('New playlist'),
                  onTap: () async {
                    Navigator.pop(c);
                    final name = await playlistNameDialog(context, s);
                    if (name == null) return;
                    s.addPlaylistTracks(name, songs);
                    done('Added ${songs.length} to $name');
                  }),
            ])));
  }

  /// Picks [song]; with [range] (Shift) everything between the last pick and
  /// it joins, as in a file list.
  void _pick(List<Song> list, Song song, {bool range = false}) {
    setState(() {
      _selecting = true;
      final from = range && _anchor != null
          ? list.indexWhere((x) => x.id == _anchor)
          : -1;
      if (from >= 0) {
        final to = list.indexWhere((x) => x.id == song.id);
        for (var i = min(from, to); i <= max(from, to); i++) {
          _selected.add(list[i].id);
        }
      } else if (!_selected.remove(song.id)) {
        _selected.add(song.id);
      }
      _anchor = song.id;
    });
  }

  Widget _selectableRow(BuildContext context, Song song, List<Song> list) {
    final on = _selected.contains(song.id);
    return CheckboxListTile(
        key: ValueKey('select-${song.id}'),
        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
        value: on,
        controlAffinity: ListTileControlAffinity.leading,
        onChanged: (_) =>
            _pick(list, song, range: HardwareKeyboard.instance.isShiftPressed),
        secondary: Art(song: song, size: 48),
        title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle:
            Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis));
  }

  bool get _showDownloads =>
      Features.current.showsDownloads &&
      (kind == 'Album' ||
          kind == 'Playlist' ||
          kind == 'Artist' ||
          kind == 'Downloads' ||
          kind == 'Offline library');

  /// A wide desktop window shows song lists as a table.
  bool _table(BuildContext context) =>
      Features.current.has(Feature.desktopLayouts) &&
      MediaQuery.sizeOf(context).width >= 1000;

  Widget _songRow(BuildContext context, Song song, List<Song> list,
          {bool table = true, int? index}) =>
      TrackRow(
          song: song,
          s: s,
          columns: table && _table(context),
          index: _compact && table && _table(context) ? index : null,
          // Ctrl+click (⌘-click on macOS) or Shift+click starts picking several songs.
          onSelect: Features.current.has(Feature.desktopInput)
              ? (range) => _pick(list, song, range: range)
              : null,
          showDownload: _showDownloads,
          sizeLabel: _compact && _offlineKind && _sizes[song.id] != null
              ? formatBytes(_sizes[song.id]!)
              : null,
          onPlay: () => s.playFromCollection(song, list, source: _queueSource));

  bool get _offlineKind => kind == 'Downloads' || kind == 'Offline library';

  /// A local playlist only reorders while showing its saved order.
  Widget _playlistRows(List<Song> list) => ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      itemCount: list.length,
      onReorderItem: (from, to) => s.reorderPlaylistTrack(title, from, to),
      itemBuilder: (context, i) => _playlistRow(list, i, reorder: true));

  Widget _playlistRow(List<Song> list, int i, {required bool reorder}) {
    final song = list[i];
    void removeRow(BuildContext context) {
      final playlist = title;
      final savedIndex = reorder
          ? i
          : s
              .tracksForPlaylist(playlist)
              .indexWhere((item) => item.id == song.id);
      if (savedIndex < 0) return;
      s.removePlaylistTrack(playlist, song);
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(
          content: Text('Removed ${song.title}'),
          action: SnackBarAction(
              label: 'Undo',
              onPressed: () =>
                  s.insertPlaylistTrack(playlist, song, savedIndex))));
    }

    return InputModalityBuilder(
        key: ValueKey('playlist-row-${song.id}'),
        builder: (context, pointer) => CallbackShortcuts(
                bindings: {
                  if (pointer) ...{
                    const SingleActivator(LogicalKeyboardKey.delete): () =>
                        removeRow(context),
                  },
                  if (pointer && reorder) ...{
                    const SingleActivator(LogicalKeyboardKey.arrowUp,
                        alt: true): () {
                      if (i > 0) s.reorderPlaylistTrack(title, i, i - 1);
                    },
                    const SingleActivator(LogicalKeyboardKey.arrowDown,
                        alt: true): () {
                      if (i < list.length - 1)
                        s.reorderPlaylistTrack(title, i, i + 1);
                    },
                  },
                },
                child: Dismissible(
                    key: ValueKey('playlist-dismiss-${song.id}'),
                    direction: pointer
                        ? DismissDirection.none
                        : DismissDirection.endToStart,
                    background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 24),
                        color: Theme.of(context).colorScheme.errorContainer,
                        child: PhosphorAssetIcon.fromMaterialIcon(
                            Icons.delete_outline)),
                    onDismissed: (_) => removeRow(context),
                    child: Row(children: [
                      Expanded(
                          child: _songRow(context, song, list, index: i + 1)),
                      IconButton(
                          tooltip: 'Remove ${song.title} from playlist',
                          onPressed: () => removeRow(context),
                          icon: PhosphorAssetIcon.fromMaterialIcon(
                              Icons.remove_circle_outline)),
                      if (reorder)
                        ReorderableDragStartListener(
                            index: i,
                            child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: Semantics(
                                    label: 'Reorder ${song.title}',
                                    child: PhosphorAssetIcon.fromMaterialIcon(
                                        Icons.drag_handle)))),
                    ]))));
  }

  /// Sort, filter and select above the table (compact desktop). Favorites has
  /// no hero, so its play and shuffle sit here too.
  Widget _compactSongControls(BuildContext context, List<Song> list,
      {required bool search, required List<SongSort> sorts}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(spacing: 8, children: [
          if (kind != 'Playlist' && kind != 'Favorites') ...[
            IconButton(
                key: const ValueKey('collection-play'),
                tooltip: 'Play',
                onPressed: list.isEmpty
                    ? null
                    : () => s.playFromCollection(list.first, list,
                        source: _queueSource),
                style: IconButton.styleFrom(
                    backgroundColor: scheme.primary,
                    foregroundColor: scheme.onPrimary,
                    shape: const CircleBorder(),
                    minimumSize: const Size.square(48),
                    maximumSize: const Size.square(48)),
                icon: PhosphorAssetIcon(
                    name: 'play-fill',
                    size: 28,
                    fixed: true,
                    color: scheme.onPrimary)),
            IconButton(
                tooltip: 'Shuffle',
                onPressed: list.isEmpty
                    ? null
                    : () => s.playCollection(list,
                        shuffled: true, source: _queueSource),
                icon: const PhosphorAssetIcon(
                    name: 'shuffle', size: 24, fixed: true)),
          ],
          Text('${list.length} songs', style: theme.textTheme.bodySmall),
          const Spacer(),
          if (search)
            SizedBox(
                width: 240,
                child: TextField(
                    controller: _likedSearch,
                    focusNode: _likedSearchFocus,
                    onChanged: (value) => setState(() => _likedQuery = value),
                    style: theme.textTheme.bodyMedium,
                    decoration: InputDecoration(
                        hintText: kind == 'Playlist'
                            ? 'Search this playlist'
                            : 'Search your favorites',
                        prefixIcon: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 10),
                            child: PhosphorAssetIcon(
                                name: 'magnifying-glass', size: 20)),
                        prefixIconConstraints:
                            const BoxConstraints(minWidth: 36, minHeight: 32),
                        suffixIcon: _likedQuery.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                onPressed: () {
                                  _likedSearch.clear();
                                  setState(() => _likedQuery = '');
                                },
                                icon: const PhosphorAssetIcon(
                                    name: 'x', size: 20))))),
          SelectButton(
              label: _songSort.label(kind),
              tooltip: 'Sort songs',
              items: (_) => [
                    for (final sort in sorts)
                      selectItem(sort.label(kind),
                          selected: sort == _songSort,
                          onTap: () => setState(() => _songSort = sort)),
                  ]),
          if (kind != 'Playlist')
            IconButton(
                tooltip: _selecting ? 'Stop selecting' : 'Select songs',
                onPressed: list.isEmpty ? null : _toggleSelecting,
                icon:
                    PhosphorAssetIcon(name: _selecting ? 'x' : 'check-circle')),
        ]));
  }

  Widget _songControls(BuildContext context, List<Song> list,
      {required bool search, required List<SongSort> sorts}) {
    if (_compact) {
      return _compactSongControls(context, list, search: search, sorts: sorts);
    }
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
                onPressed: list.isEmpty
                    ? null
                    : () => s.playFromCollection(list.first, list,
                        source: _queueSource),
                icon: PhosphorAssetIcon.fromMaterialIcon(
                    Icons.play_arrow_rounded),
                label: const Text('Play')),
            FilledButton.tonalIcon(
                onPressed: list.isEmpty
                    ? null
                    : () => s.playCollection(list,
                        shuffled: true, source: _queueSource),
                icon: PhosphorAssetIcon.fromMaterialIcon(Icons.shuffle),
                label: const Text('Shuffle')),
            PopupMenuButton<SongSort>(
                tooltip: 'Sort songs',
                initialValue: _songSort,
                onSelected: (value) => setState(() => _songSort = value),
                itemBuilder: (_) => [
                      for (final sort in sorts)
                        CheckedPopupMenuItem(
                            value: sort,
                            checked: sort == _songSort,
                            child: Text(sort.label(kind)))
                    ],
                child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      PhosphorAssetIcon.fromMaterialIcon(Icons.sort, size: 18),
                      const SizedBox(width: 6),
                      Text(_songSort.label(kind)),
                    ]))),
            if (kind != 'Playlist')
              IconButton(
                  tooltip: _selecting ? 'Stop selecting' : 'Select songs',
                  onPressed: list.isEmpty ? null : _toggleSelecting,
                  icon: PhosphorAssetIcon.fromMaterialIcon(
                      _selecting ? Icons.close : Icons.checklist)),
          ]),
      if (search) ...[
        const SizedBox(height: 8),
        TextField(
            controller: _likedSearch,
            focusNode: _likedSearchFocus,
            onChanged: (value) => setState(() => _likedQuery = value),
            decoration: InputDecoration(
                labelText: kind == 'Playlist'
                    ? 'Search this playlist'
                    : 'Search your favorites',
                prefixIcon: PhosphorAssetIcon.fromMaterialIcon(Icons.search),
                suffixIcon: _likedQuery.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          _likedSearch.clear();
                          setState(() => _likedQuery = '');
                        },
                        icon:
                            PhosphorAssetIcon.fromMaterialIcon(Icons.close)))),
      ],
      const SizedBox(height: 12),
      Text('${list.length} songs', style: theme.textTheme.bodySmall),
      const SizedBox(height: 8),
    ]);
  }

  Future<void> _removeAllDownloads() async {
    final songs =
        tracks.where((song) => s.downloaded.contains(song.id)).toList();
    if (songs.isEmpty) return;
    final confirmed = await showConfirmDialog(context,
        title: 'Remove all downloads?',
        message: 'This deletes ${songs.length} files from this device. Your '
            'library is not changed.',
        icon: 'trash',
        destructive: true,
        confirmLabel: 'Remove all');
    if (!confirmed || !mounted) return;
    for (final song in songs) {
      await s.downloads.toggle(song);
    }
    if (mounted) unawaited(_loadSizes());
  }

  @override
  Widget build(BuildContext context) =>
      TvLayout.of(context) ? tvBody(context) : _phoneBody(context);

  Widget _phoneBody(BuildContext context) => SessionView(
      session: s,
      builder: (context) {
        final list = tracks;
        final groups = kind == 'Albums' || kind == 'Artists';
        final downloads = kind == 'Downloads' || kind == 'Offline library';
        final meta =
            _localPlaylist ? s.playlistMeta(title) : const PlaylistMeta();
        final cover = meta.coverSongId == null
            ? null
            : list.where((song) => song.id == meta.coverSongId).firstOrNull;
        final artistId = widget.providerId ?? _resolvedArtistId;
        final saveable = (kind == 'Album' || kind == 'Playlist') &&
                widget.providerId != null ||
            kind == 'Artist' && artistId != null;
        final saveId = kind == 'Artist' ? artistId : widget.providerId;
        final body = groups
            ? _catalogGrid(context)
            : Builder(
                // Built under the frame so it sees the mini player's
                // clearance.
                // Tracks cascade in when they arrive from the provider.
                builder: (context) => RevealScope(
                epoch: list.isEmpty,
                child: ListView(
                controller: _scrollController,
                padding: pageInsets(context),
                children: [
                    if (!downloads &&
                        (kind != 'Favorites' || _compact) &&
                        kind != 'Recently played')
                      // The rows slide up over the receding cover.
                      ScrollParallax(
                      controller: _scrollController,
                      child: CollectionHeader(
                          s: s,
                          title: title,
                          kind: kind,
                          tracks: list,
                          coverTrack: cover,
                          onPlay: list.isEmpty
                              ? null
                              : () => s.playFromCollection(list.first, list,
                                  source: _queueSource),
                          onShuffle: list.isEmpty
                              ? null
                              : () => s.playCollection(list,
                                  shuffled: true, source: _queueSource),
                          artworkUrl:
                              _providerArtwork ?? widget.initialArtworkUrl,
                          artworkTag: widget.artworkTag,
                          subtitle: _providerSubtitle,
                          description: _localPlaylist
                              ? meta.description
                              : kind == 'Artist'
                                  ? ''
                                  : _providerDescription,
                          hasMore: _generated?.state.hasMore ??
                              (_nextPageToken != null),
                          onAddTracks:
                              _localPlaylist ? () => _addTracks(context) : null,
                          onSave: saveable
                              ? () => s.library.saveCollection(SavedCollection(
                                    kind: kind,
                                    providerId: saveId!,
                                    title: title,
                                    subtitle: _providerSubtitle,
                                    artworkUrl: _providerArtwork,
                                  ))
                              : null,
                          onDelete: saveable
                              ? () =>
                                  s.library.removeSavedCollection(kind, saveId!)
                              : null,
                          onDownload: (kind == 'Album' ||
                                      kind == 'Playlist') &&
                                  Features.current.has(Feature.downloads)
                              ? _downloadCollection
                              : null,
                          onCopy: (kind == 'Album' || kind == 'Playlist') &&
                                  widget.providerId != null &&
                                  !s.offline
                              ? () => _saveCopy(list)
                              : null,
                          downloadLoading:
                              _downloadingCollection || _providerLoading,
                          isSaved: saveId != null &&
                              s.library.hasSavedCollection(kind, saveId))),
                    ...revealed([
                    if (_providerLoading && list.isEmpty)
                      const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator())),
                    if (_providerError.isNotEmpty)
                      TextButton.icon(
                          onPressed: _providerLoading
                              ? null
                              : () =>
                                  _loadProviderPage(pageToken: _nextPageToken),
                          icon:
                              PhosphorAssetIcon.fromMaterialIcon(Icons.refresh),
                          label: Text(_providerError)),
                    if (kind == 'Favorites')
                      _songControls(context, list, search: true, sorts: const [
                        SongSort.newest,
                        SongSort.title,
                        SongSort.artist,
                        SongSort.mostPlayed
                      ]),
                    if (kind == 'Playlist' &&
                        Features.current.has(Feature.desktopLayouts))
                      _songControls(context, list, search: true, sorts: const [
                        SongSort.newest,
                        SongSort.title,
                        SongSort.artist,
                        SongSort.album
                      ]),
                    if (downloads) ...[
                      if (_compact)
                        Text(
                            '${s.downloaded.length} tracks saved on this device${_sizes.isEmpty ? '' : ' · ${formatBytes(_sizes.values.fold(0, (a, b) => a + b))}'} · Music/ARIA',
                            style: Theme.of(context).textTheme.bodySmall)
                      else ...[
                      Text(
                          kind == 'Downloads'
                              ? 'Your downloads'
                              : 'Available offline',
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 8),
                      Text(
                          '${s.downloaded.length} tracks saved on this device${_sizes.isEmpty ? '' : ' · ${formatBytes(_sizes.values.fold(0, (a, b) => a + b))}'}'),
                      const SizedBox(height: 4),
                      Text('Music/ARIA',
                          style: Theme.of(context).textTheme.bodySmall),
                      ],
                      const SizedBox(height: 8),
                      if (kind == 'Downloads' && list.isNotEmpty)
                        Wrap(
                            spacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              PopupMenuButton<SongSort>(
                                  tooltip: 'Sort downloads',
                                  initialValue: _songSort,
                                  onSelected: (value) =>
                                      setState(() => _songSort = value),
                                  itemBuilder: (_) => [
                                        for (final sort in const [
                                          SongSort.newest,
                                          SongSort.title,
                                          SongSort.artist,
                                          SongSort.size
                                        ])
                                          CheckedPopupMenuItem(
                                              value: sort,
                                              checked: sort == _songSort,
                                              child: Text(sort.label(kind))),
                                      ],
                                  child: Padding(
                                      padding: const EdgeInsets.all(8),
                                      child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            PhosphorAssetIcon.fromMaterialIcon(
                                                Icons.sort,
                                                size: 18),
                                            const SizedBox(width: 6),
                                            Text(_songSort.label(kind)),
                                          ]))),
                              TextButton.icon(
                                  onPressed: _removeAllDownloads,
                                  icon: PhosphorAssetIcon.fromMaterialIcon(
                                      Icons.delete_outline,
                                      size: 18),
                                  label: const Text('Remove all')),
                            ]),
                      const SizedBox(height: 8),
                    ],
                    if (list.isEmpty &&
                        !(kind == 'Artist' && _artistSections.isNotEmpty))
                      EmptyView(
                          title: downloads
                              ? 'No downloads yet'
                              : kind == 'Favorites'
                                  ? (_likedQuery.isNotEmpty
                                      ? 'No matching favorites'
                                      : 'Your favorites live here')
                                  : kind == 'Recently played'
                                      ? 'Nothing played yet'
                                      : 'Make it your own',
                          message: downloads
                              ? 'Download a song from its track menu to listen offline.'
                              : kind == 'Favorites'
                                  ? (_likedQuery.isNotEmpty
                                      ? 'Try another title or artist.'
                                      : 'Tap the heart on a song to add it here.')
                                  : kind == 'Recently played'
                                      ? 'Play a song and it will show up here.'
                                      : 'Add songs to start building your playlist.',
                          icon: downloads
                              ? Icons.download_outlined
                              : Icons.library_music_outlined),
                    if (list.isNotEmpty &&
                        !(kind == 'Artist' && _artistSections.isNotEmpty) &&
                        !downloads &&
                        kind != 'Favorites')
                      if (!(_compact && _table(context)) || kind == 'Artist')
                        SectionTitle(kind == 'Artist' ? 'Top songs' : 'Tracks'),
                    if (kind == 'Artist' && _artistSections.isNotEmpty)
                      ..._buildArtistSections(context, list)
                    else if (_selecting)
                      ...list.map((song) => _selectableRow(context, song, list))
                    else ...[
                      if (_table(context) && list.isNotEmpty)
                        TrackTableHeader(
                            showDownload: _showDownloads,
                            numbered: _compact,
                            sizeColumn: _compact && _offlineKind,
                            trailingWidth: _localPlaylist
                                ? (_compact
                                    ? (_canReorderPlaylist ? 64 : 32)
                                    : (_canReorderPlaylist ? 84 : 48))
                                : 0,
                            sort: _songSort,
                            onSort: kind == 'Playlist' || kind == 'Favorites'
                                ? (sort) => setState(() => _songSort = sort)
                                : null),
                      if (_canReorderPlaylist && list.isNotEmpty)
                        _playlistRows(list)
                      else if (_localPlaylist)
                        for (var i = 0; i < list.length; i++)
                          _playlistRow(list, i, reorder: false)
                      else
                        for (var i = 0; i < list.length; i++)
                          _songRow(context, list[i], list, index: i + 1),
                    ],
                    if (kind == 'Artist' &&
                        _providerDescription.isNotEmpty) ...[
                      const SizedBox(height: 28),
                      const SectionTitle('About the artist'),
                      CollectionDescription(text: _providerDescription),
                      const SizedBox(height: 16),
                    ],
                    if (_generated != null) ...[
                      const SizedBox(height: 16),
                      if (_generated!.state.loading)
                        const Center(child: CircularProgressIndicator())
                      else if (_generated!.state.error.isNotEmpty ||
                          _generated!.state.hasMore)
                        TextButton.icon(
                            onPressed: () => _generated!.loadMore(),
                            icon: PhosphorAssetIcon.fromMaterialIcon(
                                _generated!.state.error.isEmpty
                                    ? Icons.expand_more
                                    : Icons.refresh),
                            label: Text(_generated!.state.error.isEmpty
                                ? 'Load more songs'
                                : _generated!.state.error)),
                      const SizedBox(height: 24),
                    ],
                    if (_providerLoading && list.isNotEmpty)
                      const Padding(
                          padding: EdgeInsets.all(20),
                          child: Center(child: CircularProgressIndicator())),
                    ]),
                  ])));
        // Albums and playlists wash their own cover behind the header;
        // artists and lists stay on the canvas.
        final backdrop = kind == 'Album' || kind == 'Playlist' || kind == 'Mix'
            ? cover ?? list.firstOrNull
            : null;
        return DetailFrame(
            s: s,
            backdropSong: backdrop,
            showTitle: groups || (kind == 'Favorites' && !_compact) || downloads,
            section: groups || (kind == 'Favorites' && !_compact),
            title: kind == 'Mix'
                ? 'Playlist'
                : kind == 'Album' || kind == 'Artist' || kind == 'Playlist'
                    ? kind
                    : title,
            actions: [
              if (_canSelect && list.isNotEmpty)
                IconButton(
                    tooltip: _selecting ? 'Stop selecting' : 'Select songs',
                    onPressed: _toggleSelecting,
                    icon: PhosphorAssetIcon.fromMaterialIcon(
                        _selecting ? Icons.close : Icons.checklist)),
              if (_localPlaylist)
                PopupMenuButton<String>(
                    tooltip: 'Edit playlist',
                    onSelected: (v) async {
                      if (v == 'Play its vibe') {
                        if (!s.playVibe(title)) {
                          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                              const SnackBar(
                                  content: Text(
                                      'Nothing in this playlist can play right now')));
                        }
                      } else if (v == 'Rename') {
                        await playlistNameDialog(context, s, current: title);
                      } else if (v == 'Edit description') {
                        await _editDescription();
                      } else if (v == 'Change cover') {
                        _chooseCover();
                      } else {
                        final confirmed = await showConfirmDialog(context,
                            title: 'Delete "$title"?',
                            message: 'This removes the playlist. Your songs '
                                'stay in your library.',
                            icon: 'trash',
                            destructive: true,
                            confirmLabel: 'Delete playlist');
                        if (confirmed && mounted) {
                          s.deletePlaylist(title);
                          Navigator.pop(context);
                        }
                      }
                    },
                    itemBuilder: (_) => [
                          if (list.isNotEmpty)
                            const PopupMenuItem(
                                value: 'Play its vibe',
                                child: Text('Play its vibe')),
                          const PopupMenuItem(
                              value: 'Rename', child: Text('Rename')),
                          const PopupMenuItem(
                              value: 'Edit description',
                              child: Text('Edit description')),
                          const PopupMenuItem(
                              value: 'Change cover',
                              child: Text('Change cover')),
                          const PopupMenuItem(
                              value: 'Delete', child: Text('Delete'))
                        ])
            ],
            child: _selecting && !groups
                ? CallbackShortcuts(
                    bindings: {
                        if (Features.current.has(Feature.desktopInput)) ...{
                          const SingleActivator(LogicalKeyboardKey.keyA,
                              control:
                                  true): () => setState(() =>
                              _selected.addAll(list.map((song) => song.id))),
                          const SingleActivator(LogicalKeyboardKey.escape):
                              _toggleSelecting,
                        },
                      },
                    child: Focus(
                        autofocus: true,
                        child: Column(children: [
                          Expanded(child: body),
                          ..._selectionBar(context, list)
                        ])))
                : Features.current.has(Feature.desktopInput) &&
                        (kind == 'Playlist' || kind == 'Favorites')
                    ? _TypeToFilter(
                        field: _likedSearchFocus,
                        controller: _likedSearch,
                        onChanged: (value) =>
                            setState(() => _likedQuery = value),
                        child: body)
                    : body);
      });

  List<Widget> _buildArtistSections(
      BuildContext context, List<Song> allTracks) {
    final music = <Widget>[], browse = <Widget>[];
    final displayed = <String>{};
    for (final section in _artistSections) {
      final songs =
          section.items.map((hit) => hit.song).whereType<Song>().toList();
      if (songs.isNotEmpty) {
        music.add(
            SectionTitle(section.title.isEmpty ? 'Top songs' : section.title));
        final capped = _compact && !_popularAll && songs.length > 5;
        displayed.addAll(songs.map((song) => song.id));
        for (final entry in (capped ? songs.take(5).toList() : songs).indexed) {
          displayed.add(entry.$2.id);
          music.add(Row(children: [
            Expanded(
                child: TrackRow(
                    song: entry.$2,
                    s: s,
                    showDownload: Features.current.showsDownloads,
                    onPlay: () => s.playFromCollection(entry.$2, songs,
                        source: _queueSource))),
          ]));
        }
        if (_compact && songs.length > 5)
          music.add(Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                  onPressed: () => setState(() => _popularAll = !_popularAll),
                  child: Text(_popularAll ? 'Show less' : 'Show more'))));
        music.add(const SizedBox(height: 20));
      }
      final previews = <CollectionPreview>[];
      final other = <SearchHit>[];
      for (final hit in section.items.where((hit) => hit.song == null)) {
        if (hit.id.trim().isEmpty || hit.title.trim().isEmpty) continue;
        final kind = switch (hit.kind) {
          'album' => 'Album',
          'playlist' => 'Playlist',
          'artist' => 'Artist',
          _ => null,
        };
        if (kind == null) {
          other.add(hit);
          continue;
        }
        previews.add(CollectionPreview(
            id: '${hit.kind}:${hit.id}',
            kind: kind,
            title: hit.title,
            hint: hit.subtitle,
            familiar: false,
            providerId: hit.id,
            artworkUrl: hit.artworkUrl));
      }
      if (previews.isNotEmpty || other.isNotEmpty) {
        browse.add(SectionTitle(
            section.title.isEmpty ? 'More from $title' : section.title));
        if (previews.isNotEmpty)
          browse.add(CollectionPreviewGrid(s: s, items: previews));
        for (final hit in other) {
          browse.add(_searchHitTile(context, hit,
              onTap: () => _openSearchHit(context, s, hit)));
        }
        browse.add(const SizedBox(height: 24));
      }
    }
    final more =
        allTracks.where((song) => !displayed.contains(song.id)).toList();
    if (more.isNotEmpty) {
      music.add(
          SectionTitle(displayed.isEmpty ? 'Top songs' : 'More top tracks'));
      for (final entry in more.indexed) {
        music.add(Row(children: [
          Expanded(
              child: TrackRow(
                  song: entry.$2,
                  s: s,
                  showDownload: Features.current.showsDownloads,
                  onPlay: () => s.playFromCollection(entry.$2, allTracks,
                      source: _queueSource))),
        ]));
      }
      music.add(const SizedBox(height: 24));
    }
    return [...music, ...browse];
  }

  Widget _catalogGrid(BuildContext context) {
    final groups = kind == 'Artists'
        ? s.artistGroups.map((a) => a.tracks).toList()
        : s.albumGroups.map((a) => a.tracks).toList();
    final entries = [for (final group in groups) group.first];
    return LayoutBuilder(builder: (context, box) {
      final columns = box.maxWidth >= 1000
          ? 5
          : box.maxWidth >= 720
              ? 4
              : box.maxWidth >= 520
                  ? 3
                  : 2;
      final size = (box.maxWidth - 32 - (columns - 1) * 12) / columns;
      return GridView.builder(
          padding: pageInsets(context),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 12,
              mainAxisSpacing: 16,
              mainAxisExtent: size +
                  max(54, MediaQuery.textScalerOf(context).scale(32) + 20)),
          itemCount: entries.length,
          itemBuilder: (context, i) {
            final artworkTag = entries[i].albumId;
            final tracks = groups[i];
            final source = QueueSource(kind == 'Artists' ? 'Artist' : 'Album',
                kind == 'Artists' ? entries[i].artist : entries[i].album);
            void open() => kind == 'Artists'
                ? openArtist(context, s, entries[i])
                : openAlbum(context, s, entries[i], artworkTag: artworkTag);
            return ArtworkCard(
                song: entries[i],
                order: i,
                onPlay: () => s.playCollection(tracks, source: source),
                actions: (menuContext) => [
                      (
                        label: 'Play',
                        run: () => s.playCollection(tracks, source: source)
                      ),
                      (
                        label: 'Shuffle',
                        run: () => s.playCollection(tracks,
                            shuffled: true, source: source)
                      ),
                      (label: 'Open', run: open),
                    ],
                artist: kind == 'Artists',
                collectionKind: kind == 'Artists' ? 'Artist' : 'Album',
                artworkTag: kind == 'Albums' ? artworkTag : null,
                onTap: () => kind == 'Artists'
                    ? openArtist(context, s, entries[i])
                    : openAlbum(context, s, entries[i],
                        artworkTag: artworkTag));
          });
    });
  }

  void _addTracks(BuildContext context) {
    showAdaptiveSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (c) => SafeArea(
            child: SizedBox(
                height: min(600, MediaQuery.sizeOf(c).height * .75),
                child: _AddTracksSheet(s: s, playlist: title))));
  }
}

/// Adds songs to a local playlist without closing: search your music and the
/// catalog, take suggestions from related music, tap again to take one back.
class _AddTracksSheet extends StatefulWidget {
  const _AddTracksSheet({required this.s, required this.playlist});
  final MusicSession s;
  final String playlist;
  @override
  State<_AddTracksSheet> createState() => _AddTracksSheetState();
}

class _AddTracksSheetState extends State<_AddTracksSheet> {
  final _controller = TextEditingController();
  Timer? _debounce;
  int _generation = 0;
  List<Song> _remote = const [];
  bool _searching = false;
  String _query = '';
  MusicSession get s => widget.s;

  @override
  void dispose() {
    _generation++;
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQuery(String value) {
    setState(() {
      _query = value;
      _remote = const [];
    });
    _debounce?.cancel();
    final text = value.trim();
    if (text.length < 2 || s.offline || !s.repository.isOnline) {
      setState(() => _searching = false);
      return;
    }
    final generation = ++_generation;
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final songs = await s.repository
            .search(text)
            .timeout(const Duration(seconds: 15));
        if (!mounted || generation != _generation) return;
        setState(() {
          _remote = songs.where((song) => song.isStream).toList();
          _searching = false;
        });
      } catch (_) {
        if (mounted && generation == _generation)
          setState(() => _searching = false);
      }
    });
  }

  void _toggle(Song song, bool inside) {
    if (inside) {
      s.removePlaylistTrack(widget.playlist, song);
    } else {
      s.addPlaylistTrack(widget.playlist, song);
    }
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      builder: (c) {
        final inside =
            (s.playlistTracks[widget.playlist] ?? const <String>[]).toSet();
        final seen = <String>{};
        bool fresh(Song song) => seen.add(song.id);
        final suggestions = _query.trim().isEmpty
            ? s.suggestedForPlaylist(widget.playlist).where(fresh).toList()
            : <Song>[];
        final mine = [
          for (final song in s.knownTracks)
            if ((_query.trim().isEmpty ||
                    searchTextMatches(
                        '${song.title} ${song.artist} ${song.album}',
                        _query)) &&
                fresh(song))
              song
        ];
        final more = _remote.where(fresh).toList();
        Widget tile(Song song) => ListTile(
            key: ValueKey('add-${song.id}'),
            leading: Art(song: song, size: 44),
            title:
                Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle:
                Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: PhosphorAssetIcon.fromMaterialIcon(
                inside.contains(song.id) ? Icons.check : Icons.add),
            onTap: () => _toggle(song, inside.contains(song.id)));
        return Column(children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
              child: Row(children: [
                Expanded(
                    child: Text('Add tracks',
                        style: Theme.of(context).textTheme.titleLarge)),
                TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('Done')),
              ])),
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                  controller: _controller,
                  onChanged: _onQuery,
                  decoration: InputDecoration(
                      labelText: 'Search songs',
                      prefixIcon:
                          PhosphorAssetIcon.fromMaterialIcon(Icons.search)))),
          if (_searching) const LinearProgressIndicator(minHeight: 2),
          Expanded(
              child: ListView(children: [
            if (suggestions.isNotEmpty) ...[
              const Padding(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text('Suggested for this playlist')),
              ...suggestions.take(8).map(tile),
            ],
            if (mine.isNotEmpty) ...[
              if (suggestions.isNotEmpty || more.isNotEmpty)
                const Padding(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text('Your music')),
              ...mine.map(tile),
            ],
            if (more.isNotEmpty) ...[
              const Padding(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text('More songs')),
              ...more.map(tile),
            ],
            if (mine.isEmpty &&
                more.isEmpty &&
                suggestions.isEmpty &&
                !_searching)
              const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('No songs found'))),
          ])),
        ]);
      });
}

class CollectionHeader extends StatelessWidget {
  const CollectionHeader(
      {super.key,
      required this.s,
      required this.title,
      required this.kind,
      required this.tracks,
      this.artworkUrl,
      this.artworkTag,
      this.subtitle = '',
      this.description = '',
      this.hasMore = false,
      this.onAddTracks,
      this.onSave,
      this.onDelete,
      this.onDownload,
      this.onCopy,
      this.coverTrack,
      this.onPlay,
      this.onShuffle,
      this.downloadLoading = false,
      this.isSaved = false});
  final MusicSession s;
  final String title, kind, subtitle, description;

  /// Play and shuffle in the compact desktop action row.
  final VoidCallback? onPlay, onShuffle;
  final List<Song> tracks;
  final String? artworkUrl;
  final Object? artworkTag;
  final bool hasMore;
  final VoidCallback? onAddTracks;
  final VoidCallback? onSave, onDelete, onDownload, onCopy;

  /// A chosen cover for a local playlist; otherwise artwork is derived.
  final Song? coverTrack;
  final bool isSaved;
  final bool downloadLoading;

  Widget _downloadButton() {
    final downloaded =
        tracks.where((song) => s.downloaded.contains(song.id)).length;
    final active =
        tracks.map((song) => s.downloading[song.id]).whereType<double>();
    final complete =
        tracks.isNotEmpty && downloaded == tracks.length && !hasMore;
    final progress = active.isEmpty
        ? null
        : (downloaded + active.fold(0.0, (total, value) => total + value)) /
            tracks.length;
    return IconButton(
        tooltip: complete ? 'Collection downloaded' : 'Download collection',
        onPressed:
            downloadLoading || complete || tracks.isEmpty ? null : onDownload,
        icon: _DownloadMotionIcon(downloaded: complete, progress: progress));
  }

  String get summary {
    final count =
        '${tracks.length} ${kind == 'Artist' ? 'songs available' : 'tracks'}${hasMore ? ' loaded' : ''}';
    if (kind == 'Artist' ||
        hasMore ||
        tracks.isEmpty ||
        tracks.any((song) => song.duration <= 0)) return count;
    final minutes =
        (tracks.fold<int>(0, (sum, song) => sum + song.duration) / 60).ceil();
    return '$count · ${minutes < 60 ? '$minutes min' : '${minutes ~/ 60} hr ${minutes % 60} min'}';
  }

  /// A display size that fits the title on one or two lines.
  double _displaySize(double width) {
    final length = title.length;
    final size = length <= 12
        ? 64.0
        : length <= 24
            ? 52.0
            : 40.0;
    return min(size, max(32.0, width / 12));
  }

  /// The hero of the compact desktop (docs/DESKTOP_COMPACT.md §5.4): art,
  /// kind, a display title and a meta line, then one row of actions.
  Widget _compactHeader(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final artist = kind == 'Artist';
    final tokens = DesktopTokens.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      LayoutBuilder(builder: (context, box) {
        final side = box.maxWidth >= 1500 ? 232.0 : 192.0;
        final art = _artworkHero(
            context,
            artworkTag,
            CollectionArtwork(
                kind: kind,
                tracks: tracks,
                url: artworkUrl,
                size: side,
                coverTrack: coverTrack,
                circle: artist));
        return Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 20),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              art,
              const SizedBox(width: 24),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(kind == 'Mix' || kind == 'Favorites' ? 'Playlist' : kind,
                        style: theme.textTheme.labelLarge
                            ?.copyWith(color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 6),
                    Text(title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.displaySmall
                            ?.copyWith(fontSize: _displaySize(box.maxWidth))),
                    if (subtitle.trim().isNotEmpty &&
                        subtitle.toLowerCase() != kind.toLowerCase()) ...[
                      const SizedBox(height: 10),
                      Text(subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(color: scheme.onSurfaceVariant)),
                    ],
                    if (kind != 'Mix' && (tracks.isNotEmpty || !artist)) ...[
                      const SizedBox(height: 8),
                      Text(summary, style: theme.textTheme.bodyMedium),
                    ],
                  ])),
            ]));
      }),
      if (description.trim().isNotEmpty) ...[
        CollectionDescription(text: description),
        const SizedBox(height: 8),
      ],
      Row(spacing: 8, children: [
        Tooltip(
            message: 'Play',
            child: IconButton(
                key: const ValueKey('collection-play'),
                onPressed: onPlay,
                style: IconButton.styleFrom(
                    backgroundColor: scheme.primary,
                    foregroundColor: scheme.onPrimary,
                    disabledBackgroundColor:
                        scheme.onSurface.withValues(alpha: .12),
                    shape: const CircleBorder(),
                    minimumSize: const Size.square(48),
                    maximumSize: const Size.square(48)),
                icon: PhosphorAssetIcon(
                    name: 'play-fill',
                    size: 28,
                    fixed: true,
                    color: onPlay == null
                        ? scheme.onSurface.withValues(alpha: .38)
                        : scheme.onPrimary))),
        IconButton(
            tooltip: 'Shuffle',
            onPressed: onShuffle,
            icon: const PhosphorAssetIcon(
                name: 'shuffle', size: 24, fixed: true)),
        if (onSave != null && !isSaved)
          IconButton(
              tooltip: artist ? 'Follow' : 'Save to library',
              onPressed: onSave,
              icon: PhosphorAssetIcon(
                  name: artist ? 'user-plus' : 'bookmark-simple',
                  size: 24,
                  fixed: true)),
        if (onDelete != null && isSaved)
          IconButton(
              tooltip: artist ? 'Following' : 'Saved to library',
              onPressed: onDelete,
              icon: PhosphorAssetIcon(
                  name: artist ? 'user-check' : 'check-circle',
                  size: 24,
                  fixed: true,
                  color: scheme.primary)),
        if (onAddTracks != null)
          IconButton(
              tooltip: 'Add songs',
              onPressed: onAddTracks,
              icon:
                  const PhosphorAssetIcon(name: 'plus', size: 24, fixed: true)),
        if (onDownload != null) _downloadButton(),
        if (onCopy != null)
          IconButton(
              tooltip: 'Save a copy',
              onPressed: onCopy,
              icon:
                  const PhosphorAssetIcon(name: 'copy', size: 24, fixed: true)),
      ]),
      SizedBox(height: tokens.sectionGap - 8),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (_compact) return _compactHeader(context);
    final theme = Theme.of(context);
    final artist = kind == 'Artist';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      LayoutBuilder(builder: (context, box) {
        final wide = box.maxWidth >= 640;
        final side = wide
            ? 200.0
            : artist
                ? 144.0
                : 164.0;
        final art = _artworkHero(
            context,
            artworkTag,
            CollectionArtwork(
                kind: kind,
                tracks: tracks,
                url: artworkUrl,
                size: side,
                coverTrack: coverTrack));
        final details =
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(kind == 'Mix' ? 'Playlist' : kind,
              style: theme.textTheme.labelLarge
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: Space.s4),
          Text(title,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: wide
                  ? theme.textTheme.displayMedium
                  : theme.textTheme.headlineLarge),
          if (subtitle.trim().isNotEmpty &&
              subtitle.toLowerCase() != kind.toLowerCase()) ...[
            const SizedBox(height: 10),
            Text(subtitle,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
          if (kind != 'Mix' && (tracks.isNotEmpty || !artist)) ...[
            const SizedBox(height: 8),
            Text(summary, style: theme.textTheme.bodySmall),
          ],
        ]);
        return Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 20),
            child: wide
                ? Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                    art,
                    const SizedBox(width: 28),
                    Expanded(child: details),
                  ])
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        Align(alignment: Alignment.center, child: art),
                        const SizedBox(height: 20),
                        details,
                      ]));
      }),
      if (description.trim().isNotEmpty) ...[
        CollectionDescription(text: description),
        const SizedBox(height: 12),
      ],
      if (onPlay != null ||
          onAddTracks != null ||
          (onSave != null && !isSaved) ||
          (onDelete != null && isSaved) ||
          onCopy != null ||
          onDownload != null)
        Wrap(
            spacing: Space.s8,
            runSpacing: Space.s8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
          if (onPlay != null)
            FilledButton.icon(
                onPressed: tracks.isEmpty ? null : onPlay,
                icon: const PhosphorAssetIcon(name: 'play-fill', size: 20),
                label: const Text('Play')),
          if (onShuffle != null)
            FilledButton.tonalIcon(
                onPressed: tracks.isEmpty ? null : onShuffle,
                icon: const PhosphorAssetIcon(name: 'shuffle', size: 20),
                label: const Text('Shuffle')),
          if (onAddTracks != null)
            TextButton.icon(
                onPressed: onAddTracks,
                icon: PhosphorAssetIcon.fromMaterialIcon(Icons.add),
                label: const Text('Add tracks')),
          if (onSave != null && !isSaved)
            FilledButton.tonalIcon(
                onPressed: onSave,
                icon: const PhosphorAssetIcon(name: 'bookmark-simple', size: 20),
                label: Text(artist ? 'Follow' : 'Save')),
          if (onDelete != null && isSaved)
            FilledButton.tonalIcon(
                onPressed: onDelete,
                icon: const PhosphorAssetIcon(
                    name: 'bookmark-simple-fill', size: 20),
                label: Text(artist ? 'Following' : 'Added to library')),
          if (onCopy != null)
            TextButton.icon(
                onPressed: onCopy,
                icon:
                    PhosphorAssetIcon.fromMaterialIcon(Icons.copy_all_outlined),
                label: const Text('Save a copy')),
          if (onDownload != null) _downloadButton(),
        ]),
      const SizedBox(height: Space.s24),
    ]);
  }
}

class CollectionArtwork extends StatelessWidget {
  const CollectionArtwork(
      {super.key,
      required this.kind,
      required this.tracks,
      required this.size,
      this.url,
      this.coverTrack,
      this.circle = false});

  /// A round portrait instead of the collection silhouette (artists on the
  /// compact desktop).
  final bool circle;
  final Song? coverTrack;
  final String kind;
  final List<Song> tracks;
  final double size;
  final String? url;

  @override
  Widget build(BuildContext context) {
    final artist = kind == 'Artist';
    final placeholder = ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Center(
            child: PhosphorAssetIcon.fromMaterialIcon(
                artist ? Icons.person_outline : Icons.queue_music,
                size: 48,
                color: Theme.of(context).colorScheme.onSurfaceVariant)));
    final covers = <String, Song>{};
    for (final song in tracks) {
      covers.putIfAbsent(
          song.providerAlbumId ?? song.artworkUrl ?? song.artworkId,
          () => song);
      if (covers.length == 4) break;
    }
    final distinct = covers.values.toList();
    Widget fallback() {
      if (coverTrack != null && !artist)
        return Art(song: coverTrack!, size: size);
      if (artist || distinct.isEmpty) return placeholder;
      if ((kind == 'Mix' || kind == 'Playlist') && distinct.length == 4) {
        return Column(children: [
          for (var row = 0; row < 2; row++)
            Expanded(
                child: Row(children: [
              for (var col = 0; col < 2; col++)
                Expanded(
                    child: ClipRect(
                        child: Art(
                            song: distinct[row * 2 + col], size: size / 2))),
            ])),
        ]);
      }
      return Art(song: distinct.first, size: size);
    }

    final pixels = (size * MediaQuery.devicePixelRatioOf(context)).round();
    final art = SizedBox.square(
        dimension: size,
        child: url?.trim().isNotEmpty == true && coverTrack == null
            ? Image(
                image: ResizeImage(
                    artworkImageProvider(sizedArtworkUrl(url, pixels)!),
                    width: pixels,
                    height: pixels),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => fallback())
            : fallback());
    final framedArt = circle
        ? ClipOval(child: art)
        : const ['Artist', 'Album', 'Playlist', 'Mix'].contains(kind)
            ? collectionArtworkFrame(
                kind: kind,
                variant: collectionArtworkVariant(
                    tracks.isNotEmpty ? tracks.first.id : url ?? kind),
                child: art)
            : ClipRRect(
                borderRadius:
                    BorderRadius.circular(min(artworkCornerRadius, size * .2)),
                child: art);
    return Semantics(
        image: true,
        label: artist ? 'Artist portrait' : 'Collection artwork',
        child: framedArt);
  }
}

class CollectionDescription extends StatefulWidget {
  const CollectionDescription({super.key, required this.text});
  final String text;
  @override
  State<CollectionDescription> createState() => _CollectionDescriptionState();
}

class _CollectionDescriptionState extends State<CollectionDescription> {
  bool _expanded = false;
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.text,
            maxLines: _expanded ? null : 3,
            overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
        if (widget.text.length > 150)
          TextButton(
              onPressed: () => setState(() => _expanded = !_expanded),
              child: Text(_expanded ? 'Show less' : 'Read more')),
      ]);
}

/// Orderings offered on song lists (Liked Songs, Downloads).
enum SongSort { newest, title, artist, album, mostPlayed, size }

extension SongSortLabel on SongSort {
  String label(String kind) => switch (this) {
        SongSort.newest => switch (kind) {
            'Downloads' => 'Download order',
            'Playlist' => 'Playlist order',
            _ => 'Recently liked',
          },
        SongSort.title => 'Title',
        SongSort.artist => 'Artist',
        SongSort.album => 'Album',
        SongSort.mostPlayed => 'Most played',
        SongSort.size => 'Largest first',
      };
}

/// "12.3 MB" style size for the downloads summary.
String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(value >= 100 ? 0 : 1)} ${units[unit]}';
}
