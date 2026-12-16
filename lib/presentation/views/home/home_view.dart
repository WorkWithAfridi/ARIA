part of '../../../app/app.dart';

class Art extends StatelessWidget {
  const Art({super.key, required this.song, this.size = 64});
  final Song song;
  final double size;
  @override
  Widget build(BuildContext context) {
    final image = song.artworkUrl != null
        ? Image.network(song.artworkUrl!,
            width: size,
            height: size,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
            semanticLabel: '${song.album} artwork',
            errorBuilder: (_, __, ___) => SizedBox(
                width: size,
                height: size,
                child: const ColoredBox(
                    color: Color(0xFF24373B),
                    child: Icon(Icons.music_note, color: Colors.white))))
        : Image.asset('assets/artwork/${song.artworkId}.png',
            width: size,
            height: size,
            fit: BoxFit.cover,
            semanticLabel: '${song.album} artwork');
    return ClipRRect(borderRadius: BorderRadius.circular(8), child: image);
  }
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
        final recommendationIds = picks.map((song) => song.id).toSet();
        final recommendations = s.homeRecommendations
            .where((song) => !recommendationIds.contains(song.id))
            .take(6)
            .toList();
        return Page(
            title: 'Home',
            action: IconButton(
                tooltip: 'Refresh recommendations',
                onPressed: s.catalog.state.loading ? null : s.refreshHome,
                icon: const Icon(Icons.refresh)),
            child: LayoutBuilder(builder: (context, box) {
              final wide = box.maxWidth >= 900;
              final columns = box.maxWidth >= 760
                  ? min(4, max(2, (box.maxWidth / 210).floor()))
                  : 2;
              return ListView(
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
                      if (s.hasCurrent) ...[
                        const SectionTitle('Pick up where you left off'),
                        ContinueCard(s: s),
                        const SizedBox(height: 14)
                      ],
                      if (picks.isNotEmpty) ...[
                        SectionHeading(
                            title: 'Quick picks',
                            action: 'Play all',
                            onAction: () => s.playCollection(picks)),
                        QuickPickGrid(s: s, tracks: picks, columns: columns),
                        const SizedBox(height: 12)
                      ] else if (cards.isEmpty && !s.catalog.state.loading) ...[
                        EmptyView(
                            title: 'Nothing to play yet',
                            message: s.offline
                                ? 'Your offline library is empty. Go online to discover music.'
                                : 'Refresh to find something new, or search for a song.',
                            icon: s.offline ? Icons.wifi_off : Icons.music_note,
                            action: s.offline
                                ? TextButton(
                                    onPressed: () => s.setOffline(false),
                                    child: const Text('Go online'))
                                : TextButton(
                                    onPressed: s.refreshHome,
                                    child: const Text('Find music'))),
                      ],
                      for (final section in s.homeSections)
                        if (section.tracks.isNotEmpty) ...[
                          SectionHeading(
                              title: section.title,
                              action: 'Play all',
                              onAction: () => s.playCollection(section.tracks)),
                          AlbumStrip(
                              s: s, tracks: section.tracks.take(12).toList()),
                          const SizedBox(height: 10)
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
                        AlbumStrip(s: s, tracks: recent),
                        const SizedBox(height: 8)
                      ],
                      if (recommendations.isNotEmpty) ...[
                        SectionTitle(s.homeRecommendationTitle),
                        Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(s.homeRecommendationHint,
                                style: Theme.of(context).textTheme.bodySmall)),
                        if (wide)
                          Wrap(
                              spacing: 20,
                              runSpacing: 0,
                              children: recommendations
                                  .take(6)
                                  .map((song) => SizedBox(
                                      width: (box.maxWidth - 52) / 2,
                                      child: TrackRow(song: song, s: s)))
                                  .toList())
                        else
                          ...recommendations
                              .take(4)
                              .map((song) => TrackRow(song: song, s: s)),
                        const SizedBox(height: 12)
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
                          AlbumStrip(s: s, tracks: favorites.take(8).toList())
                        else
                          ...favorites
                              .take(3)
                              .map((song) => TrackRow(song: song, s: s)),
                        const SizedBox(height: 12)
                      ],
                      if (cards.isNotEmpty && s.listeningAnchor == null) ...[
                        const SectionTitle('Explore new music'),
                        AlbumStrip(s: s, tracks: cards.take(10).toList())
                      ]
                    ]
                  ]);
            }));
      });
}

class QuickPickGrid extends StatelessWidget {
  const QuickPickGrid(
      {super.key,
      required this.s,
      required this.tracks,
      required this.columns});
  final MusicSession s;
  final List<Song> tracks;
  final int columns;

  @override
  Widget build(BuildContext context) => GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: tracks.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          mainAxisExtent: 64),
      itemBuilder: (context, index) {
        final song = tracks[index];
        return Material(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
                onTap: () => s.playFromCollection(song, tracks),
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
      });
}

class ContinueCard extends StatelessWidget {
  const ContinueCard({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) {
    final available = s.availableTracks;
    final song = s.offline &&
            !s.downloaded.contains(s.current.id) &&
            available.isNotEmpty
        ? available.first
        : s.current;
    return Surface(
        child: Row(children: [
      Art(song: song, size: 76),
      const SizedBox(width: 12),
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(song.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(song.artist, style: Theme.of(context).textTheme.bodySmall)
      ])),
      const SizedBox(width: 4),
      IconButton.filled(
          tooltip: s.playing ? 'Open player' : 'Resume',
          onPressed: () {
            if (song.id != s.current.id) {
              s.play(song);
            } else if (!s.playing) {
              s.toggle();
            }
            openPlayer(context, s);
          },
          icon: Icon(s.playing ? Icons.graphic_eq : Icons.play_arrow))
    ]));
  }
}

class AlbumStrip extends StatelessWidget {
  const AlbumStrip({super.key, required this.s, required this.tracks});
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
                  order: index,
                  onTap: () => openAlbum(context, s, tracks[index])))));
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
