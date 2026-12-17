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
              : Image.asset('assets/artwork/${song.artworkId}.png',
                  width: logicalSize,
                  height: logicalSize,
                  fit: BoxFit.cover,
                  semanticLabel: '${song.album} artwork');
          return ClipRRect(
              borderRadius: BorderRadius.circular(8), child: image);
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
        SessionAspect.track,
        SessionAspect.library,
        SessionAspect.downloads,
        SessionAspect.preferences,
        SessionAspect.search
      ],
      builder: (context) {
        final cards = s.availableTracks;
        final favorites = s.favoriteTracks;
        final recent = s.recentTracks;
        final picks = s.quickPicks;
        final quickPickSection = s.homeSections.where((section) {
          final title = section.title.toLowerCase();
          return title.contains('quick pick');
        });
        final quickPickId =
            quickPickSection.isEmpty ? null : quickPickSection.first.id;
        return Page(
            s: s,
            title: 'Home',
            child: LayoutBuilder(builder: (context, box) {
              final wide = box.maxWidth >= 900;
              return RefreshIndicator(
                  onRefresh: s.refreshHome,
                  child: ListView(
                      key: const PageStorageKey('home-scroll'),
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: pagePadding,
                      children: [
                        if (s.catalog.state.loading)
                          const Padding(
                              padding: EdgeInsets.only(bottom: 10),
                              child: LinearProgressIndicator(minHeight: 2)),
                        if (s.catalog.state.error.isNotEmpty)
                          Surface(
                              child: Row(children: [
                            const Icon(Icons.cloud_off_outlined, size: 20),
                            const SizedBox(width: 10),
                            Expanded(child: Text(s.catalog.state.error)),
                            TextButton(
                                onPressed: s.refreshHome,
                                child: const Text('Retry'))
                          ])),
                        if (s.offline) ...[
                          Surface(
                              child: Row(children: [
                            const Icon(Icons.offline_pin_outlined, size: 20),
                            const SizedBox(width: 8),
                            const Expanded(child: Text('Offline library')),
                            TextButton(
                                onPressed: () => s.setOffline(false),
                                child: const Text('Go online'))
                          ])),
                          const SizedBox(height: 12)
                        ],
                        if (s.offline && cards.isEmpty)
                          EmptyView(
                              title: 'No music saved yet',
                              message:
                                  'Turn off offline mode and download a few favorites.',
                              icon: Icons.wifi_off,
                              action: FilledButton(
                                  onPressed: () => s.setOffline(false),
                                  child: const Text('Browse music')))
                        else ...[
                          if (picks.isNotEmpty) ...[
                            SectionHeading(
                                title: s.hasListeningTaste
                                    ? 'Quick picks for you'
                                    : quickPickSection.isEmpty
                                        ? 'Quick picks'
                                        : quickPickSection.first.title,
                                action: 'Play all',
                                onAction: () => s.playCollection(picks)),
                            QuickPickGrid(s: s, tracks: picks),
                            const SizedBox(height: 12)
                          ] else if (cards.isEmpty &&
                              !s.catalog.state.loading) ...[
                            EmptyView(
                                title: 'Nothing to play yet',
                                message: s.offline
                                    ? 'Your offline library is empty. Go online to discover music.'
                                    : 'Refresh to find something new, or search for a song.',
                                illustration:
                                    s.offline ? null : const WaveMark(size: 44),
                                icon: s.offline
                                    ? Icons.wifi_off
                                    : Icons.library_music_outlined,
                                action: s.offline
                                    ? TextButton(
                                        onPressed: () => s.setOffline(false),
                                        child: const Text('Go online'))
                                    : TextButton(
                                        onPressed: s.refreshHome,
                                        child: const Text('Find music'))),
                          ],
                          SectionHeading(
                              title: 'Explore genres',
                              action: 'Browse',
                              onAction: () => s.exploreSearch('popular music')),
                          SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                  children: [
                                'Pop',
                                'Hip-Hop',
                                'R&B',
                                'Rock',
                                'K-pop',
                                'Latin',
                                'Afrobeats',
                                'Reggae',
                                'Arabic',
                                'Country',
                                'Jazz',
                                'Electronic',
                                'Classical',
                              ]
                                      .map((genre) => Padding(
                                          padding: const EdgeInsets.only(
                                              right: 8, bottom: 12),
                                          child: ActionChip(
                                              label: Text(genre),
                                              onPressed: () => s.exploreSearch(
                                                  '$genre music'))))
                                      .toList())),
                          for (final section in s.homeSections)
                            if (section.id != quickPickId &&
                                (section.tracks.isNotEmpty ||
                                    section.artists.isNotEmpty)) ...[
                              if (section.artists.isNotEmpty) ...[
                                SectionHeading(
                                    title: section.tracks.isEmpty ||
                                            section.title ==
                                                'Artists to discover'
                                        ? section.title
                                        : 'Artists from ${section.title}',
                                    action: 'Search artists',
                                    onAction: () => s.exploreSearch(
                                        'popular artists',
                                        category: 'Artists')),
                                ArtistProfileStrip(
                                    s: s,
                                    artists: section.artists.take(10).toList()),
                                const SizedBox(height: 8)
                              ],
                              if (section.tracks.isNotEmpty) ...[
                                SectionHeading(
                                    title: section.title,
                                    action: 'Play all',
                                    onAction: () =>
                                        s.playCollection(section.tracks)),
                                HomeTrackStrip(
                                    s: s,
                                    tracks: section.tracks.take(12).toList()),
                                const SizedBox(height: 10)
                              ]
                            ],
                          if (recent.isNotEmpty) ...[
                            SectionHeading(
                                title: 'Recently played',
                                action: 'See all',
                                onAction: () => openScreen(
                                    context,
                                    CollectionPage(
                                        s: s,
                                        title: 'Recently played',
                                        items: recent,
                                        kind: 'Recently played'))),
                            HomeTrackStrip(s: s, tracks: recent),
                            const SizedBox(height: 8)
                          ],
                          if (favorites.isNotEmpty) ...[
                            SectionHeading(
                                title: 'In your rotation',
                                action: 'See all',
                                onAction: () => openScreen(
                                    context,
                                    CollectionPage(
                                        s: s,
                                        title: 'Liked Songs',
                                        items: const [],
                                        kind: 'Favorites'))),
                            if (wide)
                              HomeTrackStrip(
                                  s: s, tracks: favorites.take(8).toList())
                            else
                              ...favorites
                                  .take(3)
                                  .map((song) => TrackRow(song: song, s: s)),
                            const SizedBox(height: 12)
                          ],
                          if (cards.isNotEmpty &&
                              s.listeningAnchor == null) ...[
                            const SectionTitle('Explore new music'),
                            HomeTrackStrip(
                                s: s, tracks: cards.take(10).toList())
                          ]
                        ]
                      ]));
            }));
      });
}

class QuickPickGrid extends StatelessWidget {
  const QuickPickGrid({super.key, required this.s, required this.tracks});
  final MusicSession s;
  final List<Song> tracks;

  @override
  Widget build(BuildContext context) {
    const rowsPerColumn = 3;
    const spacing = 8.0;
    return LayoutBuilder(builder: (context, constraints) {
      final tileWidth = max(160.0, (constraints.maxWidth - spacing) / 2);
      final columnCount = (tracks.length / rowsPerColumn).ceil();
      return SizedBox(
          height: rowsPerColumn * 64 + (rowsPerColumn - 1) * spacing,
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
                            height: 64,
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
