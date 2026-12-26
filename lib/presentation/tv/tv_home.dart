part of '../../app/app.dart';

/// Home on TV (docs/TV.md §5.6): a hero row, the Home chips, then the Home
/// sections as shelves in `home_feed.dart` order.
class TvHomePage extends StatelessWidget {
  const TvHomePage({super.key, required this.s});
  final MusicSession s;

  void _openMix(BuildContext context, String title, List<Song> tracks) =>
      openScreen(
          context,
          CollectionPage(
              s: s, title: title, items: tracks, generated: true, kind: 'Mix'),
          slide: false);

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [
        SessionAspect.catalog,
        SessionAspect.listening,
        SessionAspect.library,
        SessionAspect.preferences,
        SessionAspect.chips,
      ],
      builder: (context) {
        final feed = s.homeFeed;
        final chips = s.homeChips.state;
        final showChips = !s.offline && chips.chips.isNotEmpty;
        final chipSelected = showChips && chips.selected != null;
        final favorites = s.favoriteTracks;
        final loading = !s.offline && s.catalog.state.loading;
        final error = s.offline ? '' : s.catalog.state.error;
        final empty = feed.quickPicks.isEmpty &&
            feed.shelves.isEmpty &&
            feed.artists.isEmpty &&
            feed.collections.isEmpty;
        const gap = SizedBox(height: Space.s16);
        const gutter = EdgeInsets.symmetric(horizontal: TvShell.gutter);
        final sections = <Widget>[
          if (chipSelected)
            ..._chipShelves(context, s.chipPage, chips.loading)
          else ...[
            TvSongShelf(
                s: s,
                title: 'Quick picks',
                tracks: feed.quickPicks,
                onViewAll: () =>
                    _openMix(context, 'Quick picks', feed.quickPickPlaylist)),
            for (final shelf in feed.shelves)
              TvSongShelf(
                  s: s,
                  title: shelf.title,
                  hint: shelf.hint,
                  tracks: shelf.tracks.take(20).toList(),
                  onViewAll: () =>
                      _openMix(context, shelf.title, shelf.tracks)),
            TvCollectionShelf(
                s: s, title: 'Artists for you', items: feed.artists),
            TvCollectionShelf(
                s: s, title: 'Albums & playlists', items: feed.collections),
          ],
        ];
        return TvPage(
            title: 'Home',
            child: SingleChildScrollView(
                key: const PageStorageKey('tv-home'),
                padding: const EdgeInsets.only(bottom: TvTokens.safeVertical),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (loading)
                        const Padding(
                            padding: EdgeInsets.fromLTRB(TvShell.gutter, 0,
                                TvTokens.safeHorizontal, Space.s12),
                            child: LinearProgressIndicator(minHeight: 2)),
                      Padding(
                          padding: gutter,
                          child: TvRegion(
                              debugLabel: 'home-hero',
                              child: Wrap(
                                  spacing: Space.s16,
                                  runSpacing: Space.s12,
                                  children: [
                                    if (feed.quickPickPlaylist.isNotEmpty)
                                      TvButton(
                                          key: const ValueKey('tv-start'),
                                          label: 'Start listening',
                                          icon: 'play-fill',
                                          onSelect: () => s.playCollection(
                                              feed.quickPickPlaylist,
                                              source: const QueueSource(
                                                  'Home', 'Quick picks'))),
                                    if (favorites.isNotEmpty)
                                      TvButton(
                                          label: 'Shuffle favorites',
                                          icon: 'shuffle',
                                          onSelect: () => s.playCollection(
                                              favorites,
                                              shuffled: true,
                                              source: const QueueSource(
                                                  'Favorites', ''))),
                                    if (s.offline)
                                      TvButton(
                                          label: 'Go online',
                                          icon: 'wifi-high',
                                          onSelect: () => s.setOffline(false))
                                    else
                                      TvButton(
                                          label: 'Refresh',
                                          icon: 'arrow-clockwise',
                                          onSelect: () =>
                                              unawaited(s.refreshHome())),
                                  ]))),
                      if (error.isNotEmpty) ...[
                        gap,
                        Padding(
                            padding: gutter,
                            child: Text(error, style: TvType.meta(context))),
                      ],
                      if (showChips) ...[
                        gap,
                        _TvChipRow(s: s),
                      ],
                      gap,
                      for (final section in sections) ...[section, gap],
                      if (empty && !chipSelected && !loading)
                        Padding(
                            padding: gutter,
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      s.offline
                                          ? 'No music saved yet'
                                          : 'Find your first favorite',
                                      style: TvType.section(context)),
                                  const SizedBox(height: Space.s8),
                                  Text(
                                      s.offline
                                          ? 'Go online to browse music.'
                                          : 'Search for a song or artist. Home adapts as you listen.',
                                      style: TvType.meta(context)),
                                  const SizedBox(height: Space.s16),
                                  TvRegion(
                                      child: TvButton(
                                          label: 'Search music',
                                          icon: 'magnifying-glass',
                                          onSelect: () => s.selectTab(
                                              NavigationViewModel.search))),
                                ])),
                    ])));
      });

  List<Widget> _chipShelves(
      BuildContext context, HomeChipPage page, bool loading) {
    if (page.isEmpty && !loading) {
      return [
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: TvShell.gutter),
            child: Text(page.emptyMessage, style: TvType.meta(context))),
      ];
    }
    return [
      for (final shelf in page.shelves)
        TvSongShelf(
            s: s,
            title: shelf.title,
            hint: shelf.hint,
            tracks: shelf.tracks,
            onViewAll: () => _openMix(context, shelf.title, shelf.tracks)),
      TvCollectionShelf(s: s, title: 'Artists', items: page.artists),
      TvCollectionShelf(
          s: s, title: 'Albums & playlists', items: page.collections),
    ];
  }
}

/// The Home chips as a focusable first row: All, then the moods.
class _TvChipRow extends StatelessWidget {
  const _TvChipRow({required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) {
    final state = s.homeChips.state;
    return TvRegion(
        debugLabel: 'home-chips',
        child: SizedBox(
            height: TvButton.height + Space.s16,
            child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(TvShell.gutter, Space.s8,
                    TvTokens.safeHorizontal, Space.s8),
                children: [
                  TvButton(
                      label: 'All',
                      selected: state.selected == null,
                      onSelect: () => s.homeChips.select(null)),
                  for (final chip in state.chips) ...[
                    const SizedBox(width: Space.s12),
                    TvButton(
                        label: chip.title,
                        selected: chip == state.selected,
                        onSelect: () => s.homeChips.select(chip)),
                  ],
                ])));
  }
}
