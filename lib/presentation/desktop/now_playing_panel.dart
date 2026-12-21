part of '../../app/app.dart';

/// The "Now playing" view of the desktop side panel: large artwork, the
/// title with a like button, a lyrics preview, the artist and album, and the
/// next songs. It sits beside the page, so browsing continues while it shows;
/// the full-screen player stays one click away on the artwork.
///
/// Everything here comes from data the session already holds. Nothing is
/// invented for tracks the provider returned little about: a card with no
/// content (no lyrics, no known artist songs) is left out.
class NowPlayingPanel extends StatelessWidget {
  const NowPlayingPanel({super.key, required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [
        SessionAspect.track,
        SessionAspect.library,
        SessionAspect.queue
      ],
      builder: (context) {
        if (!s.hasCurrent) {
          return Center(
              child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Nothing is playing yet.',
                      style: Theme.of(context).textTheme.bodyMedium)));
        }
        final song = s.current;
        final sections = QueueSections.of(s.playback.state);
        final next = sections.all.take(3).toList();
        return ListView(
            key: PageStorageKey('now-playing-panel-${song.id}'),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              _PanelArtwork(s: s, song: song),
              const SizedBox(height: 16),
              _PanelTitle(s: s, song: song),
              const SizedBox(height: 16),
              _LyricsPreview(s: s),
              _ArtistCard(s: s, song: song),
              _CreditsCard(s: s, song: song),
              if (next.isNotEmpty) _NextCard(s: s, songs: next),
            ]);
      });
}

class _PanelArtwork extends StatelessWidget {
  const _PanelArtwork({required this.s, required this.song});
  final MusicSession s;
  final Song song;

  @override
  Widget build(BuildContext context) => Semantics(
      button: true,
      label: 'Open full screen player',
      child: Tooltip(
          message: 'Full screen',
          child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => openPlayer(context, s),
              child: AspectRatio(
                  aspectRatio: 1,
                  child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Art(song: song, size: double.infinity))))));
}

class _PanelTitle extends StatelessWidget {
  const _PanelTitle({required this.s, required this.song});
  final MusicSession s;
  final Song song;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(children: [
      Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(song.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleLarge),
        const SizedBox(height: 2),
        InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: () => openArtist(context, s, song),
            child: Text(song.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: scheme.onSurfaceVariant))),
      ])),
      IconButton(
          tooltip: s.liked ? 'Unlike (Ctrl+L)' : 'Like (Ctrl+L)',
          onPressed: () => s.like(song),
          icon: PhosphorAssetIcon.fromMaterialIcon(
              s.liked ? Icons.favorite : Icons.favorite_border,
              color: s.liked ? scheme.secondary : null)),
    ]);
  }
}

/// A rounded block with a heading, like the cards in the panel.
class _PanelCard extends StatelessWidget {
  const _PanelCard(
      {required this.title, required this.child, this.action, this.color});
  final String title;
  final Widget child;
  final Widget? action;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Material(
            color: color ?? theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                            child: Text(title, style: theme.textTheme.titleSmall)),
                        if (action != null) action!,
                      ]),
                      const SizedBox(height: 12),
                      child,
                    ]))));
  }
}

/// The current lyric line and the one after it, tinted by the artwork. Opens
/// the Lyrics tab. Plain (unsynced) lyrics show their first two lines.
class _LyricsPreview extends StatefulWidget {
  const _LyricsPreview({required this.s});
  final MusicSession s;
  @override
  State<_LyricsPreview> createState() => _LyricsPreviewState();
}

class _LyricsPreviewState extends State<_LyricsPreview> {
  final _lyrics = LyricsRepository();
  late Future<TrackLyrics?> _loaded;
  late String _key;
  MusicSession get s => widget.s;

  @override
  void initState() {
    super.initState();
    _key = LyricsRepository.metadataKey(s.current);
    _loaded = _lyrics.forSong(s.current);
  }

  @override
  void didUpdateWidget(_LyricsPreview old) {
    super.didUpdateWidget(old);
    _reloadIfChanged();
  }

  void _reloadIfChanged() {
    final key = LyricsRepository.metadataKey(s.current);
    if (key == _key) return;
    _key = key;
    _loaded = _lyrics.forSong(s.current);
  }

  @override
  Widget build(BuildContext context) {
    _reloadIfChanged();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return FutureBuilder<TrackLyrics?>(
        future: _loaded,
        builder: (context, snapshot) {
          final data = snapshot.data;
          if (data == null || data.lines.isEmpty) return const SizedBox.shrink();
          return _PanelCard(
              title: 'Lyrics preview',
              color: scheme.primaryContainer,
              action: TextButton(
                  onPressed: () =>
                      DesktopController.instance.togglePanel(DesktopPanel.lyrics),
                  child: const Text('Show all')),
              child: data.synced
                  ? SessionView(
                      session: s,
                      aspects: const [SessionAspect.progress],
                      builder: (context) {
                        final at = s.positionMilliseconds;
                        final index = max(
                            0,
                            data.lines.lastIndexWhere(
                                (line) => line.at.inMilliseconds <= at - 250));
                        return _previewLines(context, data.lines, index);
                      })
                  : _previewLines(context, data.lines, 0));
        });
  }

  Widget _previewLines(BuildContext context, List<LyricLine> lines, int index) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shown = lines.skip(index).where((l) => l.text.trim().isNotEmpty).take(2);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, line) in shown.indexed)
        Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(line.text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                    color: i == 0
                        ? scheme.onPrimaryContainer
                        : scheme.onPrimaryContainer.withValues(alpha: .6)))),
    ]);
  }
}

/// The artist, from the songs of theirs the session knows. No biography or
/// listener counts: the providers behind the catalog do not return them
/// reliably.
class _ArtistCard extends StatelessWidget {
  const _ArtistCard({required this.s, required this.song});
  final MusicSession s;
  final Song song;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final known = s.knownTracks
        .where((x) => x.artistId == song.artistId && x.id != song.id)
        .take(3)
        .toList();
    return _PanelCard(
        title: 'About the artist',
        action: TextButton(
            onPressed: () => openArtist(context, s, song),
            child: const Text('Open')),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(song.artist, style: theme.textTheme.titleMedium),
          if (known.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('More from ${song.artist}',
                style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 8),
            for (final other in known) QueueSongRow(s: s, song: other),
          ],
        ]));
  }
}

class _CreditsCard extends StatelessWidget {
  const _CreditsCard({required this.s, required this.song});
  final MusicSession s;
  final Song song;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget row(String name, String role, VoidCallback onTap) => InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge),
                  Text(role,
                      style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant)),
                ])));
    return _PanelCard(
        title: 'Credits',
        child: Column(children: [
          Align(
              alignment: Alignment.centerLeft,
              child: row(song.artist, 'Artist',
                  () => openArtist(context, s, song))),
          if (song.album.trim().isNotEmpty)
            Align(
                alignment: Alignment.centerLeft,
                child:
                    row(song.album, 'Album', () => openAlbum(context, s, song))),
        ]));
  }
}

class _NextCard extends StatelessWidget {
  const _NextCard({required this.s, required this.songs});
  final MusicSession s;
  final List<Song> songs;

  @override
  Widget build(BuildContext context) => _PanelCard(
      title: 'Next in queue',
      action: TextButton(
          onPressed: () =>
              DesktopController.instance.togglePanel(DesktopPanel.queue),
          child: const Text('Open queue')),
      child: Column(children: [
        for (final song in songs) QueueSongRow(s: s, song: song),
      ]));
}
