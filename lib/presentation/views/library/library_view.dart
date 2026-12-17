part of '../../../app/app.dart';

class LibraryPage extends StatelessWidget {
  const LibraryPage({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [
        SessionAspect.catalog,
        SessionAspect.library,
        SessionAspect.downloads
      ],
      builder: (context) => Page(
          s: s,
          title: 'Library',
          child: ListView(padding: pagePadding, children: [
            ListTile(
                leading: const Icon(Icons.favorite_border),
                title: const Text('Liked Songs'),
                subtitle: Text('${s.likes.length} favorites'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openScreen(
                    context,
                    CollectionPage(
                        s: s,
                        title: 'Favorites',
                        items: const [],
                        kind: 'Favorites'))),
            for (final entry in <String, IconData>{
              'Albums': Icons.album_outlined,
              'Artists': Icons.person_outline,
              'Playlists': Icons.queue_music,
              'Downloads': Icons.download_outlined,
              'Offline library': Icons.offline_pin_outlined
            }.entries)
              ListTile(
                  leading: Icon(entry.value),
                  title: Text(entry.key),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openScreen(
                      context,
                      entry.key == 'Playlists'
                          ? PlaylistList(s: s)
                          : CollectionPage(
                              s: s,
                              title: entry.key,
                              items: s.knownTracks,
                              kind: entry.key))),
            const SizedBox(height: 16),
            const SectionTitle('Your playlists'),
            for (final p in s.playlists) PlaylistRow(s: s, name: p),
            TextButton.icon(
                onPressed: () => playlistNameDialog(context, s),
                icon: const Icon(Icons.add),
                label: const Text('Create playlist'))
          ])));
}

class PlaylistRow extends StatelessWidget {
  const PlaylistRow({super.key, required this.s, required this.name});
  final MusicSession s;
  final String name;
  @override
  Widget build(BuildContext context) {
    final tracks = s.tracksForPlaylist(name);
    return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
        leading: tracks.isEmpty
            ? Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                    color:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8)),
                child: const Icon(Icons.queue_music))
            : Art(song: tracks.first, size: 48),
        title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('${tracks.length} tracks'),
        onTap: () => openScreen(
            context,
            CollectionPage(
                s: s, title: name, items: tracks, kind: 'Playlist')));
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
            if (s.playlists.isEmpty)
              const EmptyView(
                  title: 'Your first playlist',
                  message: 'Collect your favorite sounds in a playlist.'),
            ...s.playlists.map((p) => PlaylistRow(s: s, name: p)),
            const SizedBox(height: 16),
            Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                    onPressed: () => playlistNameDialog(context, s),
                    child: const Text('Create playlist')))
          ])));
}

class CollectionPage extends StatefulWidget {
  const CollectionPage(
      {super.key,
      required this.s,
      required this.title,
      required this.items,
      this.kind,
      this.providerId});
  final MusicSession s;
  final String title;
  final List<Song> items;
  final String? kind;
  final String? providerId;
  @override
  State<CollectionPage> createState() => _CollectionPageState();
}

class _CollectionPageState extends State<CollectionPage> {
  late final String? _playlistId;
  late final ScrollController _scrollController;
  final List<Song> _providerTracks = [];
  final List<ProviderArtistSection> _artistSections = [];
  String? _providerTitle, _providerArtwork, _nextPageToken;
  String _providerDescription = '', _providerSubtitle = '';
  bool _providerLoading = false;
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
    _playlistId = s.playlistIds[widget.title];
    _scrollController = ScrollController()..addListener(_maybeLoadMore);
    if (widget.providerId != null &&
        (kind == 'Album' || kind == 'Artist' || kind == 'Playlist')) {
      unawaited(_loadProviderPage());
    }
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_maybeLoadMore)
      ..dispose();
    super.dispose();
  }

  void _maybeLoadMore() {
    if (!_scrollController.hasClients ||
        _providerLoading ||
        _nextPageToken == null) return;
    if (_scrollController.position.pixels > 0 &&
        _scrollController.position.extentAfter < 320) {
      unawaited(_loadProviderPage(pageToken: _nextPageToken));
    }
  }

  Future<void> _loadProviderPage({String? pageToken}) async {
    final id = widget.providerId;
    if (id == null || _providerLoading) return;
    setState(() {
      _providerLoading = true;
      _providerError = '';
    });
    try {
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
  List<Song> get tracks {
    if (kind == 'Favorites') return s.resolveIds(s.likes);
    if (kind == 'Recently played') return s.recentTracks;
    if (kind == 'Downloads' || kind == 'Offline library')
      return s.knownTracks
          .where((x) =>
              s.downloaded.contains(x.id) ||
              kind == 'Downloads' && s.downloading.containsKey(x.id))
          .toList();
    if (kind == 'Playlist') {
      if (widget.providerId != null) {
        return _providerTracks.isNotEmpty
            ? List.unmodifiable(_providerTracks)
            : widget.items;
      }
      return s.tracksForPlaylist(title);
    }
    return _providerTracks.isNotEmpty
        ? List.unmodifiable(_providerTracks)
        : widget.items;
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
            title: kind == 'Album' || kind == 'Artist' || kind == 'Playlist'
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
                                    content: const Text(
                                        'This removes the playlist. Your songs stay in your library.'),
                                    actions: [
                                      TextButton(
                                          onPressed: () =>
                                              Navigator.pop(c, false),
                                          child: const Text('Cancel')),
                                      FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(c, true),
                                          child: const Text('Delete'))
                                    ]));
                        if (confirmed == true && mounted) {
                          s.deletePlaylist(title);
                          Navigator.pop(context);
                        }
                      }
                    },
                    itemBuilder: (_) => const [
                          PopupMenuItem(value: 'Rename', child: Text('Rename')),
                          PopupMenuItem(value: 'Delete', child: Text('Delete'))
                        ])
            ],
            child: groups
                ? _catalogGrid(context)
                : ListView(
                    controller: _scrollController,
                    padding: pagePadding,
                    children: [
                        if (!downloads &&
                            kind != 'Favorites' &&
                            kind != 'Recently played')
                          CollectionHeader(
                              s: s,
                              title: title,
                              kind: kind,
                              tracks: list,
                              artworkUrl: _providerArtwork,
                              subtitle: _providerSubtitle,
                              description: _providerDescription),
                        if (_providerLoading && list.isEmpty)
                          const Padding(
                              padding: EdgeInsets.all(24),
                              child:
                                  Center(child: CircularProgressIndicator())),
                        if (_providerError.isNotEmpty)
                          TextButton.icon(
                              onPressed: _providerLoading
                                  ? null
                                  : () => _loadProviderPage(
                                      pageToken: _nextPageToken),
                              icon: const Icon(Icons.refresh),
                              label: Text(_providerError)),
                        if (downloads) ...[
                          Text(
                              kind == 'Downloads'
                                  ? 'Your downloads'
                                  : 'Available offline',
                              style: Theme.of(context).textTheme.titleLarge),
                          const SizedBox(height: 8),
                          Text(
                              '${s.downloaded.length} tracks saved on this device'),
                          const SizedBox(height: 16)
                        ],
                        if (list.isEmpty &&
                            !(kind == 'Artist' && _artistSections.isNotEmpty))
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
                              icon: downloads
                                  ? Icons.download_outlined
                                  : Icons.library_music_outlined),
                        if (list.isNotEmpty &&
                            !(kind == 'Artist' && _artistSections.isNotEmpty) &&
                            !downloads &&
                            kind != 'Favorites')
                          SectionTitle(
                              kind == 'Artist' ? 'Top songs' : 'Tracks'),
                        if (kind == 'Artist' && _artistSections.isNotEmpty)
                          ..._buildArtistSections(context, list)
                        else
                          ...list.map((song) => Row(children: [
                                Expanded(
                                    child: TrackRow(
                                        song: song,
                                        s: s,
                                        onPlay: () {
                                          s.playFromCollection(song, list);
                                        })),
                                if (kind ==
                                        'Playlist' &&
                                    widget.providerId == null)
                                  IconButton(
                                      tooltip:
                                          'Remove ${song.title} from playlist',
                                      onPressed: () =>
                                          s.removePlaylistTrack(title, song),
                                      icon: const Icon(
                                          Icons.remove_circle_outline))
                              ])),
                        if (kind == 'Playlist' && widget.providerId == null)
                          Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                  onPressed: () => _addTracks(context),
                                  icon: const Icon(Icons.add),
                                  label: const Text('Add tracks'))),
                        if (_providerLoading && list.isNotEmpty)
                          const Padding(
                              padding: EdgeInsets.all(20),
                              child:
                                  Center(child: CircularProgressIndicator())),
                      ]));
      });

  List<Widget> _buildArtistSections(
      BuildContext context, List<Song> allTracks) {
    final widgets = <Widget>[];
    final displayedSongIds = <String>{};
    for (final section in _artistSections) {
      widgets.add(SectionTitle(
          section.title.isEmpty ? 'More from $title' : section.title));
      final sectionTracks =
          section.items.map((hit) => hit.song).whereType<Song>().toList();
      for (final song in sectionTracks) {
        displayedSongIds.add(song.id);
        widgets.add(TrackRow(
            song: song,
            s: s,
            onPlay: () => s.playFromCollection(song, sectionTracks)));
      }
      for (final hit in section.items.where((hit) => hit.song == null)) {
        widgets.add(_searchHitTile(context, hit,
            onTap: () => _openSearchHit(context, s, hit)));
      }
    }
    final moreTracks =
        allTracks.where((song) => !displayedSongIds.contains(song.id)).toList();
    if (moreTracks.isNotEmpty) {
      widgets.add(const SectionTitle('More top tracks'));
      widgets.addAll(moreTracks.map((song) => TrackRow(
          song: song,
          s: s,
          onPlay: () => s.playFromCollection(song, allTracks))));
    }
    return widgets;
  }

  Widget _catalogGrid(BuildContext context) {
    final entries = kind == 'Artists'
        ? s.artistGroups.map((a) => a.tracks.first).toList()
        : s.albumGroups.map((a) => a.tracks.first).toList();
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
              mainAxisExtent: size +
                  max(54, MediaQuery.textScalerOf(context).scale(32) + 20)),
          itemCount: entries.length,
          itemBuilder: (context, i) => ArtworkCard(
              song: entries[i],
              order: i,
              artist: kind == 'Artists',
              onTap: () => kind == 'Artists'
                  ? openArtist(context, s, entries[i])
                  : openAlbum(context, s, entries[i])));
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
                                trailing: Icon((s.playlistTracks[title] ?? [])
                                        .contains(x.id)
                                    ? Icons.check
                                    : Icons.add),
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
      this.subtitle = '',
      this.description = ''});
  final MusicSession s;
  final String title, kind;
  final List<Song> tracks;
  final String? artworkUrl;
  final String subtitle, description;
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        LayoutBuilder(builder: (context, box) {
          final imageSize = min(104.0, box.maxWidth * .35).toDouble();
          final imagePixels =
              (imageSize * MediaQuery.devicePixelRatioOf(context)).round();
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (artworkUrl != null)
              ClipRRect(
                  borderRadius:
                      BorderRadius.circular(kind == 'Artist' ? 64 : 12),
                  child: Image(
                      image: ResizeImage(
                          artworkImageProvider(
                              sizedArtworkUrl(artworkUrl, imagePixels)!),
                          width: imagePixels,
                          height: imagePixels),
                      width: imageSize,
                      height: imageSize,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink()))
            else if (tracks.isNotEmpty)
              Art(song: tracks.first, size: imageSize)
            else
              Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                      color:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.queue_music, size: 40)),
            const SizedBox(width: 16),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(kind.toUpperCase(),
                      style: Theme.of(context).textTheme.labelMedium),
                  const SizedBox(height: 8),
                  Text(title, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Text(subtitle.isNotEmpty
                      ? subtitle
                      : kind == 'Playlist'
                          ? '${tracks.length} tracks'
                          : kind == 'Artist'
                              ? 'Artist'
                              : tracks.isEmpty
                                  ? ''
                                  : tracks.first.artist)
                ]))
          ]);
        }),
        const SizedBox(height: 12),
        if (description.isNotEmpty) ...[
          if (kind == 'Artist') const SectionTitle('About'),
          Text(description,
              maxLines: kind == 'Artist' ? 8 : 4,
              overflow: TextOverflow.ellipsis),
          const SizedBox(height: 12)
        ],
        Wrap(spacing: 12, runSpacing: 8, children: [
          FilledButton(
              onPressed: tracks.isEmpty ? null : () => s.playCollection(tracks),
              child: const Text('Play')),
          FilledButton.tonal(
              onPressed: tracks.isEmpty
                  ? null
                  : () => s.playCollection(tracks, shuffled: true),
              child: const Text('Shuffle'))
        ]),
        const SizedBox(height: 16)
      ]);
}
