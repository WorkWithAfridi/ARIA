part of '../../../app/app.dart';

class Art extends StatelessWidget {
  const Art({super.key, required this.song, this.size = 64});
  final Song song;
  final double size;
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
                  errorBuilder: (_, __, ___) => SizedBox(
                      width: logicalSize,
                      height: logicalSize,
                      child: const ColoredBox(
                          color: Color(0xFF24373B),
                          child: Center(child: WaveMark(size: 26)))))
              : song.isStream
                  ? SizedBox(
                      width: logicalSize,
                      height: logicalSize,
                      child: const ColoredBox(
                          color: Color(0xFF24373B),
                          child: Center(child: WaveMark(size: 26))))
                  : Image.asset('assets/artwork/${song.artworkId}.png',
                      width: logicalSize,
                      height: logicalSize,
                      fit: BoxFit.cover,
                      semanticLabel: '${song.album} artwork');
          return ClipRRect(
              borderRadius:
                  BorderRadius.circular(min(artworkCornerRadius, logicalSize * .2)),
              child: image);
        },
      );
}

class ArtistProfileStrip extends StatelessWidget {
  const ArtistProfileStrip({super.key, required this.s, required this.artists});
  final MusicSession s;
  final List<SearchHit> artists;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 154,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: artists.length,
          separatorBuilder: (_, __) => const SizedBox(width: 14),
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
                  ClipOval(
                    child: artist.artworkUrl == null
                        ? const SizedBox(
                            width: 88,
                            height: 88,
                            child: ColoredBox(
                                color: Color(0xFF24373B),
                                child: Icon(Icons.person,
                                    color: Colors.white, size: 38)))
                        : Image(
                            image: ResizeImage(
                                artworkImageProvider(sizedArtworkUrl(
                                    artist.artworkUrl,
                                    (88 * MediaQuery.devicePixelRatioOf(context))
                                        .round())!),
                                width: (88 * MediaQuery.devicePixelRatioOf(context))
                                    .round(),
                                height: (88 * MediaQuery.devicePixelRatioOf(context))
                                    .round()),
                            width: 88,
                            height: 88,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const SizedBox(
                                width: 88,
                                height: 88,
                                child: ColoredBox(color: Color(0xFF24373B), child: Icon(Icons.person, color: Colors.white, size: 38)))),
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
          },
        ),
      );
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
        SessionAspect.search,
      ],
      builder: (context) {
        final feed = s.homeFeed;
        return Page(
            title: 'Home',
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
                              const Icon(Icons.cloud_off_outlined, size: 20),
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
                              const Icon(Icons.offline_pin_outlined, size: 20),
                              const SizedBox(width: 8),
                              const Expanded(child: Text('Offline library')),
                              TextButton(
                                  onPressed: () => s.setOffline(false),
                                  child: const Text('Go online')),
                            ]))),
                      if (feed.mix.isNotEmpty) ...[
                        _HomeMixCard(s: s, feed: feed),
                        const SizedBox(height: 24),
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
                        for (final shelf in feed.shelves) ...[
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
                          HomeTrackStrip(
                              s: s, tracks: shelf.tracks.take(8).toList()),
                          const SizedBox(height: 24),
                        ],
                      ] else if (!s.catalog.state.loading || s.offline)
                        EmptyView(
                            title: s.offline
                                ? 'No music saved yet'
                                : 'Find your first favorite',
                            message: s.offline
                                ? 'Turn off offline mode and download a few favorites.'
                                : 'Search for a song or artist. Your home will adapt as you listen and like tracks.',
                            icon: s.offline
                                ? Icons.wifi_off
                                : Icons.headphones_outlined,
                            action: TextButton(
                                onPressed: () => s.offline
                                    ? s.setOffline(false)
                                    : s.selectTab(1),
                                child: Text(s.offline
                                    ? 'Browse music'
                                    : 'Search music'))),
                      if (feed.artists.isNotEmpty) ...[
                        const SectionTitle('Artists for you'),
                        const SizedBox(height: 2),
                        CollectionPreviewGrid(
                            s: s, items: feed.artists, slideNavigation: false),
                        const SizedBox(height: 24),
                      ],
                      if (feed.collections.isNotEmpty) ...[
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

class _HomeMixCard extends StatelessWidget {
  const _HomeMixCard({required this.s, required this.feed});
  final MusicSession s;
  final HomeFeed feed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final startingSongOnly = s.tasteSeed != null &&
        s.playCounts.isEmpty &&
        s.recentlyPlayed.isEmpty &&
        s.likes.isEmpty;
    final title = s.offline
        ? 'Your offline mix'
        : feed.personalized
            ? 'Your mix'
            : 'Find your sound';
    final description = startingSongOnly
        ? 'Your starting song, with new music to explore.'
        : feed.personalized && feed.discoveries.isNotEmpty && !s.offline
            ? 'The music you come back to, with a few new directions.'
            : feed.personalized
                ? 'A mix of music you have listened to and liked.'
                : 'Play a little. Like what moves you. We’ll take it from there.';
    void openPlaylist() => openScreen(
        context,
        CollectionPage(
            s: s, title: title, items: feed.mix, generated: true, kind: 'Mix'),
        slide: false);
    return Surface(
        child: InkWell(
            onTap: openPlaylist,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(children: [
                  Art(song: feed.mix.first, size: 56),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                        Text(
                            s.offline
                                ? 'ON YOUR DEVICE'
                                : startingSongOnly
                                    ? 'INSPIRED BY YOUR SONG'
                                    : feed.personalized
                                        ? 'MADE FROM YOUR LISTENING'
                                        : 'A PLACE TO START',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall),
                        const SizedBox(height: 2),
                        Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700)),
                        Text(description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant)),
                      ])),
                  const SizedBox(width: 4),
                  IconButton(
                      tooltip: 'View playlist',
                      onPressed: openPlaylist,
                      icon: const Icon(Icons.queue_music_outlined)),
                ]))));
  }
}

class QuickPickGrid extends StatelessWidget {
  const QuickPickGrid({super.key, required this.s, required this.tracks});
  final MusicSession s;
  final List<Song> tracks;

  @override
  Widget build(BuildContext context) {
    if (tracks.isEmpty) return const SizedBox.shrink();
    final tileHeight = 64.0 +
        max(0.0, MediaQuery.textScalerOf(context).scale(14) / 14 - 1) * 40;
    const spacing = 8.0;
    return LayoutBuilder(builder: (context, constraints) {
      final visibleColumns = constraints.maxWidth >= 900 ? 3 : 2;
      final rowsPerColumn = min(3, (tracks.length / visibleColumns).ceil());
      final columnCount = (tracks.length / rowsPerColumn).ceil();
      final columns = min(visibleColumns, columnCount);
      final tileWidth = max(
          140.0, (constraints.maxWidth - spacing * (columns - 1)) / columns);
      return SizedBox(
          height: rowsPerColumn * tileHeight + (rowsPerColumn - 1) * spacing,
          child: ListView.separated(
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
                            bottom:
                                rowIndex == rowsPerColumn - 1 ? 0 : spacing),
                        child: SizedBox(
                            height: tileHeight,
                            child: index >= tracks.length
                                ? const SizedBox.shrink()
                                : _QuickPickTile(
                                    s: s,
                                    song: tracks[index],
                                    collection: tracks)));
                  })))));
    });
  }
}

class _QuickPickTile extends StatelessWidget {
  const _QuickPickTile(
      {required this.s, required this.song, required this.collection});
  final MusicSession s;
  final Song song;
  final List<Song> collection;

  @override
  Widget build(BuildContext context) => Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
          onTap: () => s.playFromCollection(song, collection),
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
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w600)),
                      Text(song.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall)
                    ])),
                const SizedBox(width: 4),
                Icon(Icons.play_arrow_rounded,
                    size: 20,
                    color: Theme.of(context).colorScheme.onSurfaceVariant)
              ]))));
}

class HomeTrackStrip extends StatelessWidget {
  const HomeTrackStrip({super.key, required this.s, required this.tracks});
  final MusicSession s;
  final List<Song> tracks;
  @override
  Widget build(BuildContext context) => SizedBox(
      height: 174 +
          max(0, MediaQuery.textScalerOf(context).scale(14) / 14 - 1) * 64,
      child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: tracks.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (context, index) => SizedBox(
              width: 120,
              child: ArtworkCard(
                  song: tracks[index],
                  title: tracks[index].title,
                  order: index,
                  animateEntrance: false,
                  onTap: () => s.playFromCollection(tracks[index], tracks)))));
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
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontSize: 18))),
        TextButton(
            onPressed: onAction,
            child: Text(action, style: const TextStyle(fontSize: 12)))
      ]);
}
