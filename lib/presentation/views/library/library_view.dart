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
      this.kind});
  final MusicSession s;
  final String title;
  final List<Song> items;
  final String? kind;
  @override
  State<CollectionPage> createState() => _CollectionPageState();
}

class _CollectionPageState extends State<CollectionPage> {
  late final String? _playlistId;
  String get title =>
      s.playlistIds.entries
          .where((e) => e.value == _playlistId)
          .map((e) => e.key)
          .firstOrNull ??
      widget.title;
  MusicSession get s => widget.s;
  @override
  void initState() {
    super.initState();
    _playlistId = s.playlistIds[widget.title];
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
    if (kind == 'Playlist') return s.tracksForPlaylist(title);
    return widget.items;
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
              if (kind == 'Playlist')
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
                : ListView(padding: pagePadding, children: [
                    if (!downloads &&
                        kind != 'Favorites' &&
                        kind != 'Recently played')
                      CollectionHeader(
                          s: s, title: title, kind: kind, tracks: list),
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
                    if (list.isEmpty)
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
                    if (list.isNotEmpty && !downloads && kind != 'Favorites')
                      SectionTitle(kind == 'Artist' ? 'Top songs' : 'Tracks'),
                    ...list.map((song) => Row(children: [
                          Expanded(
                              child: TrackRow(
                                  song: song,
                                  s: s,
                                  onPlay: () {
                                    s.playFromCollection(song, list);
                                  })),
                          if (kind == 'Playlist')
                            IconButton(
                                tooltip: 'Remove ${song.title} from playlist',
                                onPressed: () =>
                                    s.removePlaylistTrack(title, song),
                                icon: const Icon(Icons.remove_circle_outline))
                        ])),
                    if (kind == 'Playlist')
                      Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                              onPressed: () => _addTracks(context),
                              icon: const Icon(Icons.add),
                              label: const Text('Add tracks'))),
                  ]));
      });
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
      required this.tracks});
  final MusicSession s;
  final String title, kind;
  final List<Song> tracks;
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        LayoutBuilder(
            builder: (context, box) =>
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (tracks.isNotEmpty)
                    Art(song: tracks.first, size: min(104, box.maxWidth * .35))
                  else
                    Container(
                        width: 88,
                        height: 88,
                        decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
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
                        Text(title,
                            style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 8),
                        Text(kind == 'Playlist'
                            ? '${tracks.length} tracks'
                            : kind == 'Artist'
                                ? 'Artist'
                                : tracks.isEmpty
                                    ? ''
                                    : tracks.first.artist)
                      ]))
                ])),
        const SizedBox(height: 12),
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
