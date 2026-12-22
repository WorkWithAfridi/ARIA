part of '../../../app/app.dart';

class Art extends StatelessWidget {
  const Art(
      {super.key,
      required this.song,
      this.size = 64,
      this.showFallbackMark = true});
  final Song song;
  final double size;
  final bool showFallbackMark;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final availableSize =
              min(constraints.maxWidth, constraints.maxHeight).toDouble();
          final logicalSize = size.isFinite
              ? size
              : availableSize.isFinite
                  ? availableSize
                  : 256.0;
          final pixelSize =
              (logicalSize * MediaQuery.devicePixelRatioOf(context))
                  .round()
                  .clamp(1, 640)
                  .toInt();
          final fallback = SizedBox(
              width: logicalSize,
              height: logicalSize,
              child: ColoredBox(
                  color: const Color(0xFF24373B),
                  child: showFallbackMark
                      ? const Center(child: WaveMark(size: 26))
                      : const SizedBox.shrink()));
          final image = song.artworkUrl != null
              ? Image(
                  image: ResizeImage(
                      artworkImageProvider(
                          sizedArtworkUrl(song.artworkUrl, pixelSize)!),
                      width: pixelSize,
                      height: pixelSize),
                  width: logicalSize,
                  height: logicalSize,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                  semanticLabel: '${song.album} artwork',
                  errorBuilder: (_, __, ___) => fallback)
              : song.isStream
                  ? fallback
                  : Image.asset('assets/artwork/${song.artworkId}.png',
                      width: logicalSize,
                      height: logicalSize,
                      fit: BoxFit.cover,
                      semanticLabel: '${song.album} artwork');
          return ClipRRect(
              borderRadius: BorderRadius.circular(DesktopTokens.enabled
                  ? (logicalSize <= 64
                      ? 4
                      : logicalSize <= 240
                          ? 6
                          : 8)
                  : min(artworkCornerRadius, logicalSize * .2)),
              child: image);
        },
      );
}

class ArtistProfileStrip extends StatelessWidget {
  const ArtistProfileStrip({super.key, required this.s, required this.artists});
  final MusicSession s;
  final List<SearchHit> artists;

  @override
  Widget build(BuildContext context) => AdaptiveShelf(
      shelfHeight: 154,
      itemCount: artists.length,
      spacing: 14,
      itemWidth: 104,
      heightFor: (_) => 154,
      rows: 1,
      itemBuilder: (context, index) {
        final artist = artists[index];
        return SizedBox(
          width: 104,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => openScreen(
                context,
                CollectionPage(
                    s: s,
                    title: artist.title,
                    items: const [],
                    kind: 'Artist',
                    providerId: artist.id)),
            child: Column(children: [
              collectionArtworkFrame(
                kind: 'Artist',
                variant: index,
                child: artist.artworkUrl == null
                    ? SizedBox(
                        width: 88,
                        height: 88,
                        child: ColoredBox(
                            color: Color(0xFF24373B),
                            child: PhosphorAssetIcon.fromMaterialIcon(
                                Icons.person,
                                color: Colors.white,
                                size: 38)))
                    : Image(
                        image: ResizeImage(artworkImageProvider(sizedArtworkUrl(artist.artworkUrl, (88 * MediaQuery.devicePixelRatioOf(context)).round())!),
                            width: (88 * MediaQuery.devicePixelRatioOf(context))
                                .round(),
                            height:
                                (88 * MediaQuery.devicePixelRatioOf(context))
                                    .round()),
                        width: 88,
                        height: 88,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => SizedBox(
                            width: 88,
                            height: 88,
                            child: ColoredBox(
                                color: Color(0xFF24373B),
                                child: PhosphorAssetIcon.fromMaterialIcon(
                                    Icons.person,
                                    color: Colors.white,
                                    size: 38)))),
              ),
              const SizedBox(height: 8),
              Text(artist.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelLarge),
              Text(artist.subtitle.isEmpty ? 'Artist' : artist.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall),
            ]),
          ),
        );
      });
}

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [
        SessionAspect.catalog,
        SessionAspect.listening,
        SessionAspect.library,
        SessionAspect.downloads,
        SessionAspect.preferences,
        SessionAspect.chips,
      ],
      builder: (context) {
        final feed = s.homeFeed;
        final chipsState = s.homeChips.state;
        final showChips = !s.offline && chipsState.chips.isNotEmpty;
        final chipSelected = showChips && chipsState.selected != null;
        final jumpBackIndex =
            feed.shelves.indexWhere((shelf) => shelf.title == 'Jump back in');
        final quickPickIndex = _compact
            ? -2
            : jumpBackIndex >= 0
                ? jumpBackIndex
                : (feed.shelves.isEmpty ? -1 : 0);
        final shelfWidgets = <Widget>[];
        void addQuickPicks() {
          if (feed.quickPicks.isEmpty) return;
          shelfWidgets.addAll([
            SectionHeading(
                title: 'Quick picks',
                action: 'View all',
                onAction: () => openScreen(
                    context,
                    CollectionPage(
                        s: s,
                        title: 'Quick picks',
                        items: feed.quickPickPlaylist,
                        generated: true,
                        kind: 'Mix'),
                    slide: false)),
            const SizedBox(height: 2),
            QuickPickGrid(s: s, tracks: feed.quickPicks),
            const SizedBox(height: 24),
          ]);
        }

        for (var index = 0; index < feed.shelves.length; index++) {
          final shelf = feed.shelves[index];
          shelfWidgets.addAll([
            SectionHeading(
                title: shelf.title,
                action: 'View all',
                onAction: () => openScreen(
                    context,
                    CollectionPage(
                        s: s,
                        title: shelf.title,
                        items: shelf.tracks,
                        generated: true,
                        kind: 'Mix'),
                    slide: false)),
            const SizedBox(height: 2),
            HomeTrackStrip(s: s, tracks: shelf.tracks.take(8).toList()),
            const SizedBox(height: 24),
          ]);
          if (index == quickPickIndex) addQuickPicks();
        }
        if (quickPickIndex == -1) addQuickPicks();
        // The compact desktop opens with quick picks, then the mixes.
        final compactQuickPicks = <Widget>[];
        if (_compact) {
          final before = shelfWidgets.length;
          addQuickPicks();
          compactQuickPicks.addAll(shelfWidgets.sublist(before));
          shelfWidgets.removeRange(before, shelfWidgets.length);
        }
        return Page(
            title: 'Home',
            action: Features.current.has(Feature.desktopInput)
                ? IconButton(
                    key: const ValueKey('home-refresh'),
                    tooltip: 'Refresh (F5)',
                    onPressed: s.refreshHome,
                    icon: const PhosphorAssetIcon(name: 'arrow-clockwise'))
                : null,
            animateEntrance: false,
            child: MediaQuery(
                // Suppress shared motion primitives in lazily built Home items,
                // including artwork and cards first built during scrolling.
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: RefreshIndicator(
                    onRefresh: s.refreshHome,
                    child: ListView(
                        key: const PageStorageKey('home-scroll'),
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: pagePadding,
                        children: [
                          if (!s.offline && s.catalog.state.loading)
                            const Padding(
                                padding: EdgeInsets.only(bottom: 12),
                                child: LinearProgressIndicator(minHeight: 2)),
                          if (!s.offline && s.catalog.state.error.isNotEmpty)
                            Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Surface(
                                    child: Row(children: [
                                  const PhosphorAssetIcon(
                                      name: 'cloud-slash', size: 20),
                                  const SizedBox(width: 10),
                                  Expanded(child: Text(s.catalog.state.error)),
                                  TextButton(
                                      onPressed: s.refreshHome,
                                      child: const Text('Retry')),
                                ]))),
                          if (s.offline)
                            Padding(
                                padding: const EdgeInsets.only(bottom: 16),
                                child: Surface(
                                    child: Row(children: [
                                  const PhosphorAssetIcon(
                                      name: 'music-notes', size: 20),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                      child: Text('Offline library')),
                                  TextButton(
                                      onPressed: () => s.setOffline(false),
                                      child: const Text('Go online')),
                                ]))),
                          if (s.updates != null) UpdateNotice(s: s),
                          if (s.showExploreHint && !s.offline)
                            ExploreHint(s: s),
                          if (showChips) _HomeChipRow(s: s),
                          if (chipSelected) ..._chipContent(context, s),
                          if (chipSelected)
                            const SizedBox.shrink()
                          else if (feed.mix.isNotEmpty) ...[
                            ...compactQuickPicks,
                            _CuratedPlaylistCarousel(s: s, feed: feed),
                            const SizedBox(height: 24),
                            ...shelfWidgets,
                          ] else if (!s.catalog.state.loading || s.offline)
                            EmptyView(
                                title: s.offline
                                    ? 'No music saved yet'
                                    : 'Find your first favorite',
                                message: s.offline
                                    ? 'Turn off offline mode and download a few favorites.'
                                    : 'Search for a song or artist. Your home will adapt as you listen and like tracks.',
                                illustration: PhosphorAssetIcon(
                                    name:
                                        s.offline ? 'wifi-slash' : 'headphones',
                                    size: 36),
                                action: TextButton(
                                    onPressed: () => s.offline
                                        ? s.setOffline(false)
                                        : s.selectTab(1),
                                    child: Text(s.offline
                                        ? 'Browse music'
                                        : 'Search music'))),
                          if (!chipSelected && feed.artists.isNotEmpty) ...[
                            const SectionTitle('Artists for you'),
                            const SizedBox(height: 2),
                            CollectionPreviewGrid(
                                s: s,
                                items: feed.artists,
                                slideNavigation: false),
                            const SizedBox(height: 24),
                          ],
                          if (!chipSelected && feed.collections.isNotEmpty) ...[
                            const SectionTitle('Albums & playlists'),
                            const SizedBox(height: 2),
                            CollectionPreviewGrid(
                                s: s,
                                items: feed.collections,
                                slideNavigation: false),
                          ],
                          const SizedBox(height: 24),
                        ]))));
      });
}

/// Mood and activity filters. "All" returns to the personal feed.
class _HomeChipRow extends StatelessWidget {
  const _HomeChipRow({required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) {
    final state = s.homeChips.state;
    Widget chip(String label, bool selected, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
            label: Text(label),
            selected: selected,
            showCheckmark: false,
            onSelected: (_) => onTap()));
    return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Features.current.has(Feature.desktopLayouts)
            ? ChipWrap(children: [
                chip('All', state.selected == null,
                    () => s.homeChips.select(null)),
                for (final item in state.chips)
                  chip(item.title, item == state.selected,
                      () => s.homeChips.select(item)),
              ])
            : SizedBox(
                height: 40,
                child: ShelfScroller(
                    child: ListView(
                        primary: true,
                        key: const PageStorageKey('home-chips'),
                        scrollDirection: Axis.horizontal,
                        children: [
                      chip('All', state.selected == null,
                          () => s.homeChips.select(null)),
                      for (final item in state.chips)
                        chip(item.title, item == state.selected,
                            () => s.homeChips.select(item)),
                    ]))));
  }
}

/// The selected chip's shelves, ordered for this listener.
List<Widget> _chipContent(BuildContext context, MusicSession s) {
  final state = s.homeChips.state;
  return _chipPageWidgets(context, s, s.chipPage,
      loading: state.loading, error: state.error, onRetry: s.homeChips.reload);
}

/// Shelves, artists and collections of a taste-filtered provider page. Used
/// by Home chips and by Search mood pages.
List<Widget> _chipPageWidgets(
    BuildContext context, MusicSession s, HomeChipPage page,
    {bool loading = false, String error = '', VoidCallback? onRetry}) {
  void openShelf(HomeShelf shelf) => openScreen(
      context,
      CollectionPage(
          s: s,
          title: shelf.title,
          items: shelf.tracks,
          generated: true,
          kind: 'Mix'),
      slide: false);
  return [
    if (loading)
      const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: LinearProgressIndicator(minHeight: 2)),
    if (error.isNotEmpty)
      Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Surface(
              child: Row(children: [
            const PhosphorAssetIcon(name: 'cloud-slash', size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(error)),
            if (onRetry != null)
              TextButton(onPressed: onRetry, child: const Text('Retry')),
          ]))),
    for (final shelf in page.shelves) ...[
      SectionHeading(
          title: shelf.title,
          action: 'View all',
          onAction: () => openShelf(shelf)),
      const SizedBox(height: 2),
      HomeTrackStrip(s: s, tracks: shelf.tracks.take(8).toList()),
      const SizedBox(height: 24),
    ],
    if (page.artists.isNotEmpty) ...[
      const SectionTitle('Artists'),
      const SizedBox(height: 2),
      CollectionPreviewGrid(s: s, items: page.artists, slideNavigation: false),
      const SizedBox(height: 24),
    ],
    if (page.collections.isNotEmpty) ...[
      const SectionTitle('Albums & playlists'),
      const SizedBox(height: 2),
      CollectionPreviewGrid(
          s: s, items: page.collections, slideNavigation: false),
      const SizedBox(height: 24),
    ],
    if (!loading && error.isEmpty && page.isEmpty)
      EmptyView(
          title: 'Nothing here yet',
          message: page.emptyMessage,
          illustration: const PhosphorAssetIcon(name: 'headphones', size: 36)),
  ];
}

class _CuratedPlaylistCarousel extends StatelessWidget {
  const _CuratedPlaylistCarousel({required this.s, required this.feed});
  final MusicSession s;
  final HomeFeed feed;

  @override
  Widget build(BuildContext context) {
    const personalShelfTitles = {
      'Jump back in',
      'From artists you return to',
      'Discover something new',
      'Forgotten favorites',
      'More from your library',
    };
    final shelves = feed.shelves
        .where((shelf) =>
            personalShelfTitles.contains(shelf.title) ||
            shelf.title.startsWith('More like '))
        .where((shelf) => shelf.tracks.isNotEmpty)
        .toList();
    if (shelves.isEmpty) return const SizedBox.shrink();
    if (_compact) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SectionTitle('Made for you'),
        AdaptiveShelf(
            shelfHeight: 0,
            itemCount: shelves.length,
            itemWidth: 176,
            spacing: 16,
            heightFor: (w) => w + 54,
            itemBuilder: (context, index) {
              final shelf = shelves[index];
              void open() => openScreen(
                  context,
                  CollectionPage(
                      s: s,
                      title: shelf.title,
                      items: shelf.tracks,
                      kind: 'Mix'),
                  slide: false);
              void play() =>
                  s.playFromCollection(shelf.tracks.first, shelf.tracks,
                      source: QueueSource('Home', shelf.title));
              return ArtworkCard(
                  song: shelf.tracks.first,
                  title: shelf.title,
                  subtitle: shelf.hint,
                  order: index,
                  animateEntrance: false,
                  onPlay: play,
                  onTap: open);
            }),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SectionTitle('Curated & trending'),
      const SizedBox(height: 8),
      AdaptiveShelf(
          shelfHeight: 196,
          itemCount: shelves.length,
          spacing: 12,
          itemWidth: 350,
          heightFor: (_) => 196,
          rows: 1,
          itemBuilder: (context, index) => SizedBox(
              width: 350,
              child: _CuratedPlaylistCard(s: s, shelf: shelves[index]))),
    ]);
  }
}

class _CuratedPlaylistCard extends StatelessWidget {
  const _CuratedPlaylistCard({required this.s, required this.shelf});
  final MusicSession s;
  final HomeShelf shelf;

  Future<void> _save(BuildContext context) async {
    final name = await playlistNameDialog(context, s);
    if (name == null) return;
    for (final song in shelf.tracks) {
      s.addPlaylistTrack(name, song);
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Saved to $name')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cover = shelf.tracks.first;
    return FutureBuilder<Color?>(
        future: _ArtworkColorCache.forSong(cover),
        builder: (context, snapshot) {
          final coverColor = Color.lerp(snapshot.data ?? cover.color,
                  theme.colorScheme.surfaceContainerHigh, .28) ??
              theme.colorScheme.surfaceContainerHigh;
          final foreground = ThemeData.estimateBrightnessForColor(coverColor) ==
                  Brightness.dark
              ? Colors.white
              : Colors.black;
          return Material(
              color: coverColor,
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                  onTap: () => openScreen(
                      context,
                      CollectionPage(
                          s: s,
                          title: shelf.title,
                          items: shelf.tracks,
                          kind: 'Mix'),
                      slide: false),
                  child: Row(children: [
                    SizedBox(
                        width: 210,
                        height: 196,
                        child: Stack(fit: StackFit.expand, children: [
                          ClipRect(
                              child: FittedBox(
                                  fit: BoxFit.cover,
                                  child: SizedBox.square(
                                      dimension: 210,
                                      child: Art(song: cover, size: 210)))),
                          DecoratedBox(
                              decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                      begin: Alignment.centerLeft,
                                      end: Alignment.centerRight,
                                      stops: const [
                                0,
                                .55,
                                1
                              ],
                                      colors: [
                                coverColor.withValues(alpha: 0),
                                coverColor.withValues(alpha: .72),
                                coverColor,
                              ]))),
                        ])),
                    Expanded(
                        child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 12, 8, 8),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('PERSONALIZED',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                              letterSpacing: .7,
                                              color: foreground.withValues(
                                                  alpha: .72))),
                                  const SizedBox(height: 4),
                                  Text(shelf.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                              color: foreground,
                                              fontWeight: FontWeight.w700)),
                                  Expanded(
                                      child: Align(
                                          alignment: Alignment.topLeft,
                                          child: Text(shelf.hint,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                      color:
                                                          foreground.withValues(
                                                              alpha: .78))))),
                                  Row(children: [
                                    IconButton.filledTonal(
                                        tooltip: 'Play ${shelf.title}',
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () => s.playFromCollection(
                                            shelf.tracks.first, shelf.tracks,
                                            source: QueueSource(
                                                'Home', shelf.title)),
                                        icon: const PhosphorAssetIcon(
                                            name: 'play')),
                                    IconButton(
                                        tooltip: 'Save as a playlist',
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () => _save(context),
                                        icon: const PhosphorAssetIcon(
                                            name: 'bookmark-simple')),
                                  ]),
                                ]))),
                  ])));
        });
  }
}

class _ArtworkColorCache {
  static final Map<String, Future<Color?>> _colors = {};

  static Future<Color?> forSong(Song song) {
    final key = song.artworkUrl ?? 'asset:${song.artworkId}';
    final color = _colors.putIfAbsent(key, () => _extract(song));
    while (_colors.length > 64) {
      _colors.remove(_colors.keys.first);
    }
    return color;
  }

  static Future<Color?> _extract(Song song) async {
    final url = song.artworkUrl;
    final ImageProvider<Object> source = url?.trim().isNotEmpty == true
        ? artworkImageProvider(sizedArtworkUrl(url, 96)!)
        : AssetImage('assets/artwork/${song.artworkId}.png');
    final provider = ResizeImage(source, width: 96, height: 96);
    final completer = Completer<Color?>();
    late final ImageStream stream;
    late final ImageStreamListener listener;
    listener = ImageStreamListener((info, _) {
      unawaited(() async {
        try {
          final data =
              await info.image.toByteData(format: ui.ImageByteFormat.rawRgba);
          final pixels = data?.buffer.asUint8List().toList();
          if (!completer.isCompleted && pixels != null) {
            completer
                .complete(Color(await compute(_seedFromArtworkPixels, pixels)));
          }
        } catch (_) {
          if (!completer.isCompleted) completer.complete(null);
        } finally {
          info.dispose();
          stream.removeListener(listener);
        }
      }());
    }, onError: (Object _, StackTrace? __) {
      if (!completer.isCompleted) completer.complete(null);
      stream.removeListener(listener);
    });
    stream = provider.resolve(const ImageConfiguration());
    stream.addListener(listener);
    try {
      return await completer.future.timeout(const Duration(seconds: 12));
    } catch (_) {
      return null;
    } finally {
      stream.removeListener(listener);
    }
  }
}

class QuickPickGrid extends StatelessWidget {
  const QuickPickGrid({super.key, required this.s, required this.tracks});
  final MusicSession s;
  final List<Song> tracks;

  @override
  Widget build(BuildContext context) {
    if (tracks.isEmpty) return const SizedBox.shrink();
    if (_compact) {
      return LayoutBuilder(builder: (context, box) {
        final columns = box.maxWidth >= 1000
            ? 4
            : box.maxWidth >= 640
                ? 3
                : 2;
        final shown = tracks.take(columns * 2).toList();
        return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                mainAxisExtent: 48),
            itemCount: shown.length,
            itemBuilder: (context, index) => _CompactQuickPick(
                s: s, song: shown[index], collection: tracks));
      });
    }
    final tileHeight = 64.0 +
        max(0.0, MediaQuery.textScalerOf(context).scale(14) / 14 - 1) * 40;
    const spacing = 8.0;
    if (Features.current.has(Feature.desktopLayouts)) {
      return AdaptiveShelf(
          shelfHeight: 0,
          itemCount: tracks.length,
          itemWidth: 280,
          spacing: spacing,
          rows: 3,
          heightFor: (_) => tileHeight,
          itemBuilder: (context, index) =>
              _QuickPickTile(s: s, song: tracks[index], collection: tracks));
    }
    return LayoutBuilder(builder: (context, constraints) {
      final visibleColumns = constraints.maxWidth >= 900 ? 3 : 2;
      final rowsPerColumn = min(3, (tracks.length / visibleColumns).ceil());
      final columnCount = (tracks.length / rowsPerColumn).ceil();
      final columns = min(visibleColumns, columnCount);
      final tileWidth = max(
          140.0, (constraints.maxWidth - spacing * (columns - 1)) / columns);
      return SizedBox(
          height: rowsPerColumn * tileHeight + (rowsPerColumn - 1) * spacing,
          child: ShelfScroller(
              child: ListView.separated(
                  primary: true,
                  scrollDirection: Axis.horizontal,
                  itemCount: columnCount,
                  separatorBuilder: (_, __) => const SizedBox(width: spacing),
                  itemBuilder: (context, columnIndex) => SizedBox(
                      width: tileWidth,
                      child: Column(
                          children: List.generate(rowsPerColumn, (rowIndex) {
                        final index = columnIndex * rowsPerColumn + rowIndex;
                        return Padding(
                            padding: EdgeInsets.only(
                                bottom: rowIndex == rowsPerColumn - 1
                                    ? 0
                                    : spacing),
                            child: SizedBox(
                                height: tileHeight,
                                child: index >= tracks.length
                                    ? const SizedBox.shrink()
                                    : _QuickPickTile(
                                        s: s,
                                        song: tracks[index],
                                        collection: tracks)));
                      }))))));
    });
  }
}

/// A 48 px quick pick: cover flush left, title and artist, a play button on
/// hover.
class _CompactQuickPick extends StatelessWidget {
  const _CompactQuickPick(
      {required this.s, required this.song, required this.collection});
  final MusicSession s;
  final Song song;
  final List<Song> collection;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    void play() => s.playFromCollection(song, collection,
        source: const QueueSource('Home', 'Quick picks'));
    return HoverBuilder(
        builder: (context, hovered, pointer) => Material(
            color: scheme.onSurface.withValues(alpha: hovered ? .12 : .06),
            borderRadius: BorderRadius.circular(6),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
                onTap: play,
                child: Row(children: [
                  ClipRect(child: Art(song: song, size: 48)),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                                fontSize: 13, fontWeight: FontWeight.w600)),
                        Text(song.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall),
                      ])),
                  if (hovered || !pointer)
                    Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                                color: scheme.primary, shape: BoxShape.circle),
                            child: Center(
                                child: PhosphorAssetIcon(
                                    name: 'play-fill',
                                    size: 20,
                                    color: scheme.onPrimary)))),
                ]))));
  }
}

class _QuickPickTile extends StatelessWidget {
  const _QuickPickTile(
      {required this.s, required this.song, required this.collection});
  final MusicSession s;
  final Song song;
  final List<Song> collection;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<Color?>(
        future: _ArtworkColorCache.forSong(song),
        builder: (context, snapshot) {
          final background = Color.lerp(snapshot.data ?? song.color,
              theme.colorScheme.surfaceContainerHighest, .42)!;
          final foreground = ThemeData.estimateBrightnessForColor(background) ==
                  Brightness.dark
              ? Colors.white
              : Colors.black;
          return Material(
              color: background,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                  onTap: () => s.playFromCollection(song, collection,
                      source: const QueueSource('Home', 'Quick picks')),
                  child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(children: [
                        Art(song: song, size: 44),
                        const SizedBox(width: 9),
                        Expanded(
                            child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text(song.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: foreground)),
                              Text(song.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                      color: foreground.withValues(alpha: .72)))
                            ])),
                        const SizedBox(width: 4),
                        PhosphorAssetIcon(
                            name: 'play', size: 20, color: foreground)
                      ]))));
        });
  }
}

class HomeTrackStrip extends StatelessWidget {
  const HomeTrackStrip({super.key, required this.s, required this.tracks});
  final MusicSession s;
  final List<Song> tracks;
  @override
  Widget build(BuildContext context) => AdaptiveShelf(
      shelfHeight: 174 +
          max(0, MediaQuery.textScalerOf(context).scale(14) / 14 - 1) * 64,
      itemCount: tracks.length,
      spacing: 12,
      itemWidth: 120,
      heightFor: (w) =>
          w +
          54 +
          max(0, MediaQuery.textScalerOf(context).scale(14) / 14 - 1) * 64,
      rows: 2,
      itemBuilder: (context, index) => SizedBox(
          width: 120,
          child: ArtworkCard(
              song: tracks[index],
              title: tracks[index].title,
              order: index,
              animateEntrance: false,
              actions: (menuContext) =>
                  trackActions(menuContext, s, tracks[index]),
              playlist: (s, tracks[index]),
              onPlay: () => s.playFromCollection(tracks[index], tracks,
                  source: const QueueSource('Home', '')),
              onTap: () => s.playFromCollection(tracks[index], tracks,
                  source: const QueueSource('Home', '')))));
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(
      {super.key,
      required this.title,
      required this.action,
      required this.onAction});
  final String title, action;
  final VoidCallback onAction;
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
            child: Text(title,
                style: _compact
                    ? Theme.of(context).textTheme.titleMedium
                    : Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontSize: 18))),
        TextButton(
            onPressed: onAction,
            child: Text(_compact && action == 'View all' ? 'Show all' : action,
                style: const TextStyle(fontSize: 12)))
      ]);
}
