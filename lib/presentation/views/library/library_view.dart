part of '../../../app/app.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, required this.s});
  final MusicSession s;
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final _browse = LibraryBrowseViewModel();
  final _search = TextEditingController();
  MusicSession get s => widget.s;
  @override
  void dispose() {
    _search.dispose();
    unawaited(_browse.close());
    super.dispose();
  }

  Future<void> _createPlaylist() async {
    final title = await playlistNameDialog(context, s);
    if (!mounted || title == null) return;
    _search.clear();
    _browse.query('');
    _browse.filter(LibraryFilter.playlists);
  }

  void _clearSearch() {
    _search.clear();
    _browse.query('');
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.catalog, SessionAspect.library, SessionAspect.downloads, SessionAspect.preferences, SessionAspect.listening],
      builder: (context) => BlocBuilder<LibraryBrowseViewModel, LibraryBrowseState>(
          bloc: _browse,
          builder: (context, state) {
            final feed = s.libraryFeed;
            final items = _browse.visible(feed.collections);
            return Page(
                title: 'Library',
                child: ListView(key: const PageStorageKey('library-scroll'), padding: pagePadding, children: [
                  Text('Your favorites, collections and familiar sounds.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 12, runSpacing: 4, children: [
                    TextButton.icon(onPressed: _createPlaylist, icon: PhosphorAssetIcon.fromMaterialIcon(Icons.add), label: const Text('Create playlist')),
                    TextButton.icon(
                        onPressed: feed.liked.isEmpty ? null : () => s.playCollection(feed.liked, shuffled: true),
                        icon: PhosphorAssetIcon.fromMaterialIcon(Icons.shuffle),
                        label: const Text('Shuffle likes')),
                  ]),
                  const SizedBox(height: 12),
                  TextField(
                      controller: _search,
                      onChanged: _browse.query,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                          labelText: 'Search your library',
                          prefixIcon: PhosphorAssetIcon.fromMaterialIcon(Icons.search),
                          suffixIcon: state.query.isEmpty
                              ? null
                              : IconButton(tooltip: 'Clear library search', onPressed: _clearSearch, icon: PhosphorAssetIcon.fromMaterialIcon(Icons.close)))),
                  const SizedBox(height: 16),
                  SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: [
                        for (final filter in LibraryFilter.values)
                          Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                  label: Text(switch (filter) {
                                    LibraryFilter.all => 'All',
                                    LibraryFilter.playlists => 'Playlists',
                                    LibraryFilter.albums => 'Albums',
                                    LibraryFilter.artists => 'Artists',
                                  }),
                                  selected: state.filter == filter,
                                  onSelected: (_) => _browse.filter(filter))),
                      ])),
                  const SizedBox(height: 20),
                  if (state.filter == LibraryFilter.all && state.query.trim().isEmpty) ...[
                    CollectionPreviewGrid(s: s, items: feed.shortcuts),
                    const SizedBox(height: 20),
                  ],
                  if (state.filter == LibraryFilter.all && feed.saved.isNotEmpty) ...[
                    Text('Saved', style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 12),
                    CollectionPreviewGrid(s: s, items: _browse.visible(feed.saved)),
                    const SizedBox(height: 20),
                  ],
                  Row(children: [
                    Expanded(child: Text('Curated collections', style: Theme.of(context).textTheme.titleLarge)),
                    TextButton.icon(
                        onPressed: _browse.toggleSort,
                        icon: PhosphorAssetIcon.fromMaterialIcon(Icons.sort_by_alpha, size: 18),
                        label: Text(state.sortByTitle ? 'A–Z' : 'Library order')),
                  ]),
                  const SizedBox(height: 12),
                  if (items.isNotEmpty)
                    CollectionPreviewGrid(s: s, items: items)
                  else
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
                            ? TextButton(onPressed: _clearSearch, child: const Text('Clear search'))
                            : TextButton(onPressed: () => s.selectTab(1), child: const Text('Find music'))),
                  const SizedBox(height: 20),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  Wrap(spacing: 12, runSpacing: 8, children: [
                    TextButton.icon(
                        onPressed: () => openScreen(context, CollectionPage(s: s, title: 'Downloads', items: const [], kind: 'Downloads')),
                        icon: PhosphorAssetIcon.fromMaterialIcon(Icons.download_outlined),
                        label: Text('Downloads · ${s.downloaded.length}')),
                    TextButton.icon(
                        onPressed: () => openScreen(context, CollectionPage(s: s, title: 'Offline library', items: const [], kind: 'Offline library')),
                        icon: PhosphorAssetIcon.fromMaterialIcon(Icons.offline_pin_outlined),
                        label: const Text('Offline library')),
                  ]),
                  const SizedBox(height: 16),
                ]));
          }));
}

class PlaylistRow extends StatelessWidget {
  const PlaylistRow({super.key, required this.s, required this.name});
  final MusicSession s;
  final String name;
  @override
  Widget build(BuildContext context) {
    final tracks = s.tracksForPlaylist(name);
    return ListTile(
        minTileHeight: 82,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
        leading: tracks.isEmpty
            ? collectionArtworkFrame(
                kind: 'Playlist',
                child: SizedBox(
                    width: 64,
                    height: 64,
                    child: ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerHighest,
                        child: PhosphorAssetIcon.fromMaterialIcon(Icons.queue_music))))
            : SizedBox.square(
                dimension: 64,
                child: collectionArtworkFrame(kind: 'Playlist', variant: collectionArtworkVariant(name),
                    child: Art(song: tracks.first, size: 64))),
        title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(tracks.isEmpty
            ? '0 Songs'
            : 'By ${tracks.first.artist} · ${tracks.length} Songs'),
        onTap: () => openScreen(context, CollectionPage(s: s, title: name, items: tracks, kind: 'Playlist')),
        trailing: IconButton.filledTonal(
            style: IconButton.styleFrom(shape: const CircleBorder()),
            tooltip: 'Play $name',
            onPressed: tracks.isEmpty
                ? null
                : () => s.playFromCollection(tracks.first, tracks),
            icon: PhosphorAssetIcon.fromMaterialIcon(Icons.play_arrow_rounded)));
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
          child: ListView(padding: pagePadding, children: [
            if (s.playlists.isEmpty) const EmptyView(title: 'Your first playlist', message: 'Collect your favorite sounds in a playlist.'),
            ...s.playlists.map((p) => PlaylistRow(s: s, name: p)),
            const SizedBox(height: 16),
            Align(alignment: Alignment.centerLeft, child: FilledButton(onPressed: () => playlistNameDialog(context, s), child: const Text('Create playlist')))
          ])));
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

  Future<void> _downloadCollection() async {
    if (_downloadingCollection) return;
    setState(() => _downloadingCollection = true);
    try {
      while (_nextPageToken != null && !_providerLoading) {
        final previous = _nextPageToken;
        await _loadProviderPage(pageToken: previous);
        if (!mounted) return;
        if (_providerError.isNotEmpty || _nextPageToken == previous) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not load every track. Try downloading the collection again.')));
          return;
        }
      }
      for (final song in tracks) {
        if (!s.downloaded.contains(song.id) && !s.downloading.containsKey(song.id)) s.download(song);
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Downloads queued. View progress in Library → Downloads.')));
    } finally {
      if (mounted) setState(() => _downloadingCollection = false);
    }
  }
  String _providerError = '';
  String get title => _providerTitle?.isNotEmpty == true
      ? _providerTitle!
      : s.playlistIds.entries.where((e) => e.value == _playlistId).map((e) => e.key).firstOrNull ?? widget.title;
  MusicSession get s => widget.s;
  @override
  void initState() {
    super.initState();
    _playlistId = widget.providerId == null && (widget.kind == null || widget.kind == 'Playlist') ? s.playlistIds[widget.title] : null;
    _scrollController = ScrollController()..addListener(_maybeLoadMore);
    if (widget.generated) {
      _generated = GeneratedPlaylistViewModel(s.repository, widget.items, register: s.catalog.register, canLoad: () => !s.offline);
      _generatedSubscription = _generated!.stream.listen((_) {
        if (mounted) setState(() {});
      });
      unawaited(_generated!.loadMore(fillInitial: true));
    }
    if (widget.lookupArtist ||
        widget.providerId != null &&
            (kind == 'Album' || kind == 'Artist' || kind == 'Playlist')) {
      unawaited(_loadProviderPage());
    }
  }

  @override
  void dispose() {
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
    if (!_scrollController.hasClients || _providerLoading || _nextPageToken == null) return;
    if (_scrollController.position.pixels > 0 && _scrollController.position.extentAfter < 320) {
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
        final artist = results.items.where((hit) =>
            hit.kind == 'artist' &&
            hit.id.trim().isNotEmpty &&
            hit.title.trim().toLowerCase() == name.toLowerCase()).firstOrNull;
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
        if (page.description.isNotEmpty) _providerDescription = page.description;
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

  String get kind => widget.kind ?? (s.playlists.contains(title) ? 'Playlist' : title);
  List<Song> get tracks {
    if (_generated != null) return _generated!.state.tracks;
    if (kind == 'Favorites') return s.resolveIds(s.likes);
    if (kind == 'Recently played') return s.recentTracks;
    if (kind == 'Downloads' || kind == 'Offline library')
      return s.knownTracks.where((x) => s.downloaded.contains(x.id) || kind == 'Downloads' && (s.downloading.containsKey(x.id) || s.downloads.state.errors.containsKey(x.id))).toList();
    if (kind == 'Playlist') {
      if (widget.providerId != null) {
        return _providerTracks.isNotEmpty ? List.unmodifiable(_providerTracks) : widget.items;
      }
      return s.tracksForPlaylist(title);
    }
    return _providerTracks.isNotEmpty ? List.unmodifiable(_providerTracks) : widget.items;
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      builder: (context) {
        final list = tracks;
        final groups = kind == 'Albums' || kind == 'Artists';
        final downloads = kind == 'Downloads' || kind == 'Offline library';
        return DetailFrame(
            s: s,
            section: groups || kind == 'Favorites',
            title: kind == 'Mix'
                ? 'Playlist'
                : kind == 'Album' || kind == 'Artist' || kind == 'Playlist'
                    ? kind
                    : title,
            actions: [
              if (kind == 'Playlist' && widget.providerId == null)
                PopupMenuButton<String>(
                    tooltip: 'Edit playlist',
                    onSelected: (v) async {
                      if (v == 'Rename') {
                        await playlistNameDialog(context, s, current: title);
                      } else {
                        final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (c) => AlertDialog(
                                    title: Text('Delete "$title"?'),
                                    content: const Text('This removes the playlist. Your songs stay in your library.'),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                                      FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete'))
                                    ]));
                        if (confirmed == true && mounted) {
                          s.deletePlaylist(title);
                          Navigator.pop(context);
                        }
                      }
                    },
                    itemBuilder: (_) => const [PopupMenuItem(value: 'Rename', child: Text('Rename')), PopupMenuItem(value: 'Delete', child: Text('Delete'))])
            ],
            child: groups
                ? _catalogGrid(context)
                : ListView(controller: _scrollController, padding: pagePadding, children: [
                    if (!downloads && kind != 'Favorites' && kind != 'Recently played')
                      CollectionHeader(
                          s: s,
                          title: title,
                          kind: kind,
                          tracks: list,
                          artworkUrl: _providerArtwork ?? widget.initialArtworkUrl,
                          artworkTag: widget.artworkTag,
                          subtitle: _providerSubtitle,
                          description: kind == 'Artist' ? '' : _providerDescription,
                          hasMore: _generated?.state.hasMore ?? (_nextPageToken != null),
                          onAddTracks: kind == 'Playlist' && widget.providerId == null ? () => _addTracks(context) : null,
                          onSave: (kind == 'Album' || kind == 'Playlist') && widget.providerId != null
                              ? () => s.library.saveCollection(SavedCollection(
                                    kind: kind,
                                    providerId: widget.providerId!,
                                    title: title,
                                    subtitle: _providerSubtitle,
                                    artworkUrl: _providerArtwork,
                                  ))
                              : null,
                          onDelete: (kind == 'Album' || kind == 'Playlist') && widget.providerId != null
                              ? () => s.library.removeSavedCollection(kind, widget.providerId!)
                              : null,
                          onDownload: (kind == 'Album' || kind == 'Playlist') ? _downloadCollection : null,
                          downloadLoading: _downloadingCollection || _providerLoading,
                          isSaved: widget.providerId != null &&
                              s.library.hasSavedCollection(kind, widget.providerId!)),
                    if (_providerLoading && list.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
                    if (_providerError.isNotEmpty)
                      TextButton.icon(
                          onPressed: _providerLoading ? null : () => _loadProviderPage(pageToken: _nextPageToken),
                          icon: PhosphorAssetIcon.fromMaterialIcon(Icons.refresh),
                          label: Text(_providerError)),
                    if (downloads) ...[
                      Text(kind == 'Downloads' ? 'Your downloads' : 'Available offline', style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 8),
                      Text('${s.downloaded.length} tracks saved on this device'),
                      const SizedBox(height: 4),
                      Text('Music/Stillwave', style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 16)
                    ],
                    if (list.isEmpty && !(kind == 'Artist' && _artistSections.isNotEmpty))
                      EmptyView(
                          title: downloads
                              ? 'No downloads yet'
                              : kind == 'Favorites'
                                  ? 'Your favorites live here'
                                  : kind == 'Recently played'
                                      ? 'Nothing played yet'
                                      : 'Make it your own',
                          message: downloads
                              ? 'Download a song from its track menu to listen offline.'
                              : kind == 'Favorites'
                                  ? 'Tap the heart on a song to add it here.'
                                  : kind == 'Recently played'
                                      ? 'Play a song and it will show up here.'
                                      : 'Add songs to start building your playlist.',
                          icon: downloads ? Icons.download_outlined : Icons.library_music_outlined),
                    if (list.isNotEmpty && !(kind == 'Artist' && _artistSections.isNotEmpty) && !downloads && kind != 'Favorites')
                      SectionTitle(kind == 'Artist' ? 'Top songs' : 'Tracks'),
                    if (kind == 'Artist' && _artistSections.isNotEmpty)
                      ..._buildArtistSections(context, list)
                    else
                      ...list.indexed.map((entry) => Row(children: [
                            Expanded(
                                child: TrackRow(
                                    song: entry.$2,
                                    s: s,
                                    showDownload: kind == 'Album' ||
                                        kind == 'Playlist' || kind == 'Artist' || downloads,
                                    onPlay: () {
                                      s.playFromCollection(entry.$2, list);
                                    })),
                            if (kind == 'Playlist' && widget.providerId == null)
                              IconButton(
                                  tooltip: 'Remove ${entry.$2.title} from playlist',
                                  onPressed: () => s.removePlaylistTrack(title, entry.$2),
                                  icon: PhosphorAssetIcon.fromMaterialIcon(Icons.remove_circle_outline))
                          ])),
                    if (kind == 'Artist' && _providerDescription.isNotEmpty) ...[
                      const SizedBox(height: 28),
                      const SectionTitle('About the artist'),
                      CollectionDescription(text: _providerDescription),
                      const SizedBox(height: 16),
                    ],
                    if (_generated != null) ...[
                      const SizedBox(height: 16),
                      if (_generated!.state.loading)
                        const Center(child: CircularProgressIndicator())
                      else if (_generated!.state.error.isNotEmpty || _generated!.state.hasMore)
                        TextButton.icon(
                            onPressed: () => _generated!.loadMore(),
                            icon: PhosphorAssetIcon.fromMaterialIcon(_generated!.state.error.isEmpty ? Icons.expand_more : Icons.refresh),
                            label: Text(_generated!.state.error.isEmpty ? 'Load more songs' : _generated!.state.error)),
                      const SizedBox(height: 24),
                    ],
                    if (_providerLoading && list.isNotEmpty) const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
                  ]));
      });

  List<Widget> _buildArtistSections(BuildContext context, List<Song> allTracks) {
    final music = <Widget>[], browse = <Widget>[];
    final displayed = <String>{};
    for (final section in _artistSections) {
      final songs = section.items.map((hit) => hit.song).whereType<Song>().toList();
      if (songs.isNotEmpty) {
        music.add(SectionTitle(section.title.isEmpty ? 'Top songs' : section.title));
        for (final entry in songs.indexed) {
          displayed.add(entry.$2.id);
          music.add(Row(children: [
            Expanded(child: TrackRow(song: entry.$2, s: s, showDownload: true, onPlay: () => s.playFromCollection(entry.$2, songs))),
          ]));
        }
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
            id: '${hit.kind}:${hit.id}', kind: kind, title: hit.title, hint: hit.subtitle, familiar: false, providerId: hit.id, artworkUrl: hit.artworkUrl));
      }
      if (previews.isNotEmpty || other.isNotEmpty) {
        browse.add(SectionTitle(section.title.isEmpty ? 'More from $title' : section.title));
        if (previews.isNotEmpty) browse.add(CollectionPreviewGrid(s: s, items: previews));
        for (final hit in other) {
          browse.add(_searchHitTile(context, hit, onTap: () => _openSearchHit(context, s, hit)));
        }
        browse.add(const SizedBox(height: 24));
      }
    }
    final more = allTracks.where((song) => !displayed.contains(song.id)).toList();
    if (more.isNotEmpty) {
      music.add(SectionTitle(displayed.isEmpty ? 'Top songs' : 'More top tracks'));
      for (final entry in more.indexed) {
        music.add(Row(children: [
          Expanded(child: TrackRow(song: entry.$2, s: s, showDownload: true, onPlay: () => s.playFromCollection(entry.$2, allTracks))),
        ]));
      }
      music.add(const SizedBox(height: 24));
    }
    return [...music, ...browse];
  }

  Widget _catalogGrid(BuildContext context) {
    final entries = kind == 'Artists' ? s.artistGroups.map((a) => a.tracks.first).toList() : s.albumGroups.map((a) => a.tracks.first).toList();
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
          padding: pagePadding,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 12,
              mainAxisSpacing: 16,
              mainAxisExtent: size + max(54, MediaQuery.textScalerOf(context).scale(32) + 20)),
          itemCount: entries.length,
          itemBuilder: (context, i) {
            final artworkTag = entries[i].albumId;
            return ArtworkCard(
                song: entries[i],
                order: i,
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
    showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (c) => SafeArea(
            child: SizedBox(
                height: min(540, MediaQuery.sizeOf(c).height * .7),
                child: SessionView(
                    session: s,
                    builder: (c) => ListView(children: [
                          const ListTile(title: Text('Add tracks')),
                          for (final x in s.knownTracks)
                            ListTile(
                                leading: Art(song: x, size: 44),
                                title: Text(x.title),
                                subtitle: Text(x.artist),
                                trailing: PhosphorAssetIcon.fromMaterialIcon((s.playlistTracks[title] ?? []).contains(x.id) ? Icons.check : Icons.add),
                                onTap: () {
                                  s.addPlaylistTrack(title, x);
                                  Navigator.pop(c);
                                })
                        ])))));
  }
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
      this.downloadLoading = false,
      this.isSaved = false});
  final MusicSession s;
  final String title, kind, subtitle, description;
  final List<Song> tracks;
  final String? artworkUrl;
  final Object? artworkTag;
  final bool hasMore;
  final VoidCallback? onAddTracks;
  final VoidCallback? onSave, onDelete, onDownload;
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
    final count = '${tracks.length} ${kind == 'Artist' ? 'songs available' : 'tracks'}${hasMore ? ' loaded' : ''}';
    if (kind == 'Artist' || hasMore || tracks.isEmpty || tracks.any((song) => song.duration <= 0)) return count;
    final minutes = (tracks.fold<int>(0, (sum, song) => sum + song.duration) / 60).ceil();
    return '$count · ${minutes < 60 ? '$minutes min' : '${minutes ~/ 60} hr ${minutes % 60} min'}';
  }

  @override
  Widget build(BuildContext context) {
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
                kind: kind, tracks: tracks, url: artworkUrl, size: side));
        final details =
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(kind == 'Mix' ? 'PLAYLIST' : kind.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 1.6, color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 6),
          Text(title, maxLines: 3, overflow: TextOverflow.ellipsis, style: theme.textTheme.headlineLarge),
          if (subtitle.trim().isNotEmpty && subtitle.toLowerCase() != kind.toLowerCase()) ...[
            const SizedBox(height: 10),
            Text(subtitle, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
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
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Align(alignment: Alignment.center, child: art),
                    const SizedBox(height: 20),
                    details,
                  ]));
      }),
      if (description.trim().isNotEmpty) ...[
        CollectionDescription(text: description),
        const SizedBox(height: 12),
      ],
      if (onAddTracks != null ||
          (onSave != null && !isSaved) ||
          (onDelete != null && isSaved) ||
          onDownload != null)
        Row(spacing: 12, children: [
          if (onAddTracks != null) TextButton.icon(onPressed: onAddTracks, icon: PhosphorAssetIcon.fromMaterialIcon(Icons.add), label: const Text('Add tracks')),
          if (onSave != null && !isSaved)
            FilledButton.tonalIcon(
                onPressed: onSave,
                style: FilledButton.styleFrom(
                    shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(artworkCornerRadius))),
                icon: PhosphorAssetIcon.fromMaterialIcon(Icons.bookmark_add_outlined),
                label: const Text('Save')),
          if (onDelete != null && isSaved)
            FilledButton.tonalIcon(
                onPressed: onDelete,
                style: FilledButton.styleFrom(
                    shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(artworkCornerRadius))),
                icon: PhosphorAssetIcon.fromMaterialIcon(Icons.check),
                label: const Text('Added to library')),
          if (onDownload != null) ...[
            const Spacer(),
            _downloadButton(),
          ],
        ]),
      const SizedBox(height: 24),
    ]);
  }
}

class CollectionArtwork extends StatelessWidget {
  const CollectionArtwork({super.key, required this.kind, required this.tracks, required this.size, this.url});
  final String kind;
  final List<Song> tracks;
  final double size;
  final String? url;

  @override
  Widget build(BuildContext context) {
    final artist = kind == 'Artist';
    final placeholder = ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Center(child: PhosphorAssetIcon.fromMaterialIcon(artist ? Icons.person_outline : Icons.queue_music, size: 48, color: Theme.of(context).colorScheme.onSurfaceVariant)));
    final covers = <String, Song>{};
    for (final song in tracks) {
      covers.putIfAbsent(song.providerAlbumId ?? song.artworkUrl ?? song.artworkId, () => song);
      if (covers.length == 4) break;
    }
    final distinct = covers.values.toList();
    Widget fallback() {
      if (artist || distinct.isEmpty) return placeholder;
      if ((kind == 'Mix' || kind == 'Playlist') && distinct.length == 4) {
        return Column(children: [
          for (var row = 0; row < 2; row++)
            Expanded(
                child: Row(children: [
              for (var col = 0; col < 2; col++) Expanded(child: ClipRect(child: Art(song: distinct[row * 2 + col], size: size / 2))),
            ])),
        ]);
      }
      return Art(song: distinct.first, size: size);
    }

    final pixels = (size * MediaQuery.devicePixelRatioOf(context)).round();
    final art = SizedBox.square(
        dimension: size,
        child: url?.trim().isNotEmpty == true
            ? Image(
                image: ResizeImage(artworkImageProvider(sizedArtworkUrl(url, pixels)!), width: pixels, height: pixels),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => fallback())
            : fallback());
    final framedArt = const ['Artist', 'Album', 'Playlist', 'Mix'].contains(kind)
        ? collectionArtworkFrame(
            kind: kind,
            variant: collectionArtworkVariant(tracks.isNotEmpty ? tracks.first.id : url ?? kind),
            child: art)
        : ClipRRect(
            borderRadius: BorderRadius.circular(min(artworkCornerRadius, size * .2)),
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
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.text,
            maxLines: _expanded ? null : 3,
            overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        if (widget.text.length > 150) TextButton(onPressed: () => setState(() => _expanded = !_expanded), child: Text(_expanded ? 'Show less' : 'Read more')),
      ]);
}
