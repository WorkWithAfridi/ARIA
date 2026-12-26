part of '../../app/app.dart';

/// Library on TV (docs/TV.md §5.6): sub-tabs in a column at the left, a grid
/// of cards or a list of songs at the right.
class TvLibraryPage extends StatefulWidget {
  const TvLibraryPage({super.key, required this.s});
  final MusicSession s;

  @override
  State<TvLibraryPage> createState() => _TvLibraryPageState();
}

enum _TvLibraryTab {
  playlists('Playlists', 'list-bullets'),
  favorites('Favorites', 'heart'),
  recent('Recently played', 'clock-counter-clockwise'),
  saved('Saved', 'bookmark-simple'),
  albums('Albums', 'vinyl-record'),
  artists('Artists', 'user'),
  device('On this device', 'folder-simple');

  const _TvLibraryTab(this.label, this.icon);
  final String label, icon;
}

class _TvLibraryPageState extends State<TvLibraryPage> {
  MusicSession get s => widget.s;
  _TvLibraryTab _tab = _TvLibraryTab.playlists;

  List<_TvLibraryTab> get _tabs => [
        for (final tab in _TvLibraryTab.values)
          if (tab != _TvLibraryTab.device || LocalLibraryViewModel.available)
            tab,
      ];

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [
        SessionAspect.library,
        SessionAspect.listening,
        SessionAspect.catalog
      ],
      builder: (context) => TvPage(
          title: 'Library',
          child: Padding(
              padding: const EdgeInsets.only(left: TvShell.gutter),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                    width: 240,
                    child: TvRegion(
                        debugLabel: 'library-tabs',
                        child: SingleChildScrollView(
                            padding: const EdgeInsets.all(Space.s4),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (final tab in _tabs)
                                    Padding(
                                        padding: const EdgeInsets.only(
                                            bottom: Space.s8),
                                        child: Align(
                                            alignment: Alignment.centerLeft,
                                            child: TvButton(
                                                key: ValueKey(
                                                    'tv-library-${tab.name}'),
                                                label: tab.label,
                                                icon: tab.icon,
                                                selected: _tab == tab,
                                                onSelect: () => tab ==
                                                        _TvLibraryTab.device
                                                    ? openScreen(context,
                                                        LocalFilesPage(s: s))
                                                    : setState(
                                                        () => _tab = tab),
                                                // Moving down the tabs
                                                // shows each one.
                                                onFocusChange: (focused) {
                                                  if (focused &&
                                                      tab !=
                                                          _TvLibraryTab
                                                              .device &&
                                                      _tab != tab) {
                                                    setState(() => _tab = tab);
                                                  }
                                                }))),
                                ])))),
                const SizedBox(width: Space.s24),
                Expanded(
                    child: KeyedSubtree(
                        key: ValueKey(_tab), child: _content(context))),
              ]))));

  Widget _content(BuildContext context) => switch (_tab) {
        _TvLibraryTab.playlists => _playlists(context),
        _TvLibraryTab.favorites => _songs(
            context, s.favoriteTracks, const QueueSource('Favorites', ''),
            empty: 'Songs you favorite show up here'),
        _TvLibraryTab.recent => _songs(
            context, s.recentTracks, const QueueSource('Recently played', ''),
            empty: 'Nothing played yet'),
        _TvLibraryTab.saved => _saved(context),
        _TvLibraryTab.albums => _groups(context, artists: false),
        _TvLibraryTab.artists => _groups(context, artists: true),
        _TvLibraryTab.device => const SizedBox.shrink(),
      };

  Widget _empty(BuildContext context, String text) => Align(
      alignment: Alignment.topLeft,
      child: Text(text, style: TvType.meta(context)));

  Widget _cards(BuildContext context, int count,
          Widget Function(BuildContext, int, FocusNode) builder) =>
      LayoutBuilder(
          builder: (context, box) => TvGrid(
              debugLabel: 'library-${_tab.name}',
              columns: tvGridColumns(
                  box.maxWidth - Space.s12 - TvTokens.safeHorizontal,
                  spacing: Space.s16),
              itemCount: count,
              mainExtent: TvTokens.card + 64,
              spacing: Space.s16,
              padding: const EdgeInsets.fromLTRB(
                  Space.s12, Space.s12, TvTokens.safeHorizontal, Space.s12),
              itemBuilder: (context, index, node) => Align(
                  alignment: Alignment.topLeft,
                  child: builder(context, index, node))));

  Widget _playlists(BuildContext context) {
    final names = s.playlists;
    return _cards(context, names.length + 1, (context, index, node) {
      if (index == names.length) {
        return TvCard(
            key: const ValueKey('tv-new-playlist'),
            focusNode: node,
            title: 'New playlist',
            icon: 'plus',
            onSelect: () async {
              final name = await playlistNameDialog(context, s);
              if (name != null) s.createPlaylist(name);
            });
      }
      final name = names[index];
      final tracks = s.tracksForPlaylist(name);
      final meta = s.playlistMeta(name);
      final cover = meta.coverSongId == null
          ? tracks.firstOrNull
          : tracks.where((song) => song.id == meta.coverSongId).firstOrNull ??
              tracks.firstOrNull;
      return TvCard(
          focusNode: node,
          song: cover,
          icon: 'list-bullets',
          title: name,
          subtitle: '${tracks.length} song${tracks.length == 1 ? '' : 's'}',
          onSelect: () => openScreen(
              context,
              CollectionPage(
                  s: s, title: name, items: tracks, kind: 'Playlist')),
          onMenu: () => showTvPanel<void>(context,
              title: name,
              builder: (_) => TvActionList(actions: [
                    (
                      label: 'Play',
                      run: () => s.playCollection(tracks,
                          source: QueueSource('Playlist', name))
                    ),
                    (
                      label: 'Shuffle',
                      run: () => s.playCollection(tracks,
                          shuffled: true, source: QueueSource('Playlist', name))
                    ),
                    (
                      label: 'Delete playlist',
                      run: () => s.deletePlaylist(name)
                    ),
                  ])));
    });
  }

  Widget _songs(BuildContext context, List<Song> songs, QueueSource source,
      {required String empty}) {
    if (songs.isEmpty) return _empty(context, empty);
    return TvGrid(
        debugLabel: 'library-${_tab.name}',
        itemCount: songs.length,
        mainExtent: TvTokens.row,
        spacing: Space.s4,
        padding: const EdgeInsets.only(right: TvTokens.safeHorizontal),
        itemBuilder: (context, index, node) {
          final song = songs[index];
          return TvRow(
              focusNode: node,
              song: song,
              playing: s.current.id == song.id,
              liked: s.likes.contains(song.id),
              onSelect: () => s.playFromCollection(song, songs, source: source),
              onMenu: () => showTvTrackActions(context, s, song));
        });
  }

  Widget _saved(BuildContext context) {
    final saved = s.savedCollections;
    if (saved.isEmpty) {
      return _empty(
          context, 'Albums, playlists and artists you save show up here');
    }
    return _cards(context, saved.length, (context, index, node) {
      final item = saved[index];
      return TvCard(
          focusNode: node,
          artworkUrl: item.artworkUrl,
          icon: item.kind == 'Artist' ? 'user' : 'vinyl-record',
          circle: item.kind == 'Artist',
          title: item.title,
          subtitle: item.subtitle.isEmpty ? item.kind : item.subtitle,
          onSelect: () => openScreen(
              context,
              CollectionPage(
                  s: s,
                  title: item.title,
                  items: const [],
                  kind: item.kind,
                  providerId: item.providerId,
                  initialArtworkUrl: item.artworkUrl)));
    });
  }

  Widget _groups(BuildContext context, {required bool artists}) {
    final groups = artists
        ? s.artistGroups
            .map((a) => a.tracks)
            .where((t) => t.isNotEmpty)
            .toList()
        : s.albumGroups
            .map((a) => a.tracks)
            .where((t) => t.isNotEmpty)
            .toList();
    if (groups.isEmpty) {
      return _empty(
          context,
          artists
              ? 'Artists you play show up here'
              : 'Albums you play show up here');
    }
    return _cards(context, groups.length, (context, index, node) {
      final first = groups[index].first;
      return TvCard(
          focusNode: node,
          song: first,
          circle: artists,
          title: artists ? first.artist : first.album,
          subtitle: artists ? '${groups[index].length} songs' : first.artist,
          onSelect: () => artists
              ? openArtist(context, s, first)
              : openAlbum(context, s, first),
          onMenu: () => showTvPanel<void>(context,
              title: artists ? first.artist : first.album,
              builder: (_) => TvActionList(actions: [
                    (label: 'Play', run: () => s.playCollection(groups[index])),
                    (
                      label: 'Shuffle',
                      run: () => s.playCollection(groups[index], shuffled: true)
                    ),
                  ])));
    });
  }
}
