part of '../../app/app.dart';

// Type for the panel. One scale, so the column reads as one thing: a 20 px
// bold song title, 14 px bold card titles, 15 px semibold names and 12.5 px
// medium captions. Colours come from the theme.
TextStyle panelHeadingStyle(BuildContext context) => Theme.of(context)
    .textTheme
    .bodyLarge!
    .copyWith(fontSize: 16, fontWeight: FontWeight.w700, height: 1.25);

TextStyle panelTitleStyle(BuildContext context) => Theme.of(context)
    .textTheme
    .titleLarge!
    .copyWith(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -.3);

TextStyle panelCardTitleStyle(BuildContext context) => Theme.of(context)
    .textTheme
    .bodyMedium!
    .copyWith(fontSize: 14, fontWeight: FontWeight.w700, height: 1.25);

TextStyle panelNameStyle(BuildContext context) => Theme.of(context)
    .textTheme
    .bodyMedium!
    .copyWith(fontSize: 15, fontWeight: FontWeight.w600, height: 1.3);

TextStyle panelMetaStyle(BuildContext context) =>
    Theme.of(context).textTheme.bodySmall!.copyWith(
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        height: 1.3,
        color: Theme.of(context).colorScheme.onSurfaceVariant);

/// Provider artist fields can carry the result kind and counts, like
/// "Video • Backstreet Boys • 1.8B views". This splits that into the name and
/// the extra facts; a plain name comes back unchanged.
({String name, String? detail}) panelArtistParts(String raw) {
  final parts = raw
      .split(RegExp(r'\s*[•·]\s*'))
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();
  final kind = RegExp(r'^(video|song|single|ep|album|artist|playlist)$',
      caseSensitive: false);
  final count = RegExp(r'\b(views?|plays?|subscribers?|listeners?)\b',
      caseSensitive: false);
  final names = [
    for (final part in parts)
      if (!kind.hasMatch(part) && !count.hasMatch(part)) part
  ];
  final extra = [
    for (final part in parts)
      if (count.hasMatch(part)) part
  ];
  if (names.isEmpty) return (name: raw.trim(), detail: null);
  return (
    name: names.join(' • '),
    detail: extra.isEmpty ? null : extra.join(' • ')
  );
}

/// The first of a provider's `A, B` artist list: the artist the card is
/// about. Only commas split, since `&` is also part of duo names.
String panelLeadArtist(String name) {
  final lead = name.split(',').first.trim();
  return lead.isEmpty ? name : lead;
}

/// The Now playing column of the desktop side panel: large artwork, the title
/// with a like button, lyrics, the artist, credits and the queue, in one
/// scrolling view beside the page. Browsing continues while it shows; the
/// full-screen player stays one click away on the artwork.
///
/// Everything here comes from data the session already holds. Nothing is
/// invented for tracks the provider returned little about: a card with no
/// content (no lyrics, no known artist songs) is left out.
class NowPlayingPanel extends StatefulWidget {
  const NowPlayingPanel({super.key, required this.s});
  final MusicSession s;

  @override
  State<NowPlayingPanel> createState() => _NowPlayingPanelState();
}

class _NowPlayingPanelState extends State<NowPlayingPanel> {
  final _scroll = ScrollController();
  final _lyricsKey = GlobalKey();
  final _queueKey = GlobalKey();
  final _desktop = DesktopController.instance;
  int _seen = 0;
  bool _lyricsOpen = false;
  bool _queueOpen = false;

  MusicSession get s => widget.s;

  @override
  void initState() {
    super.initState();
    _seen = _desktop.reveals;
    _desktop.addListener(_onDesktop);
    // Opening the panel from the Lyrics or Queue button lands on that part.
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(animate: false));
  }

  @override
  void dispose() {
    _desktop.removeListener(_onDesktop);
    _scroll.dispose();
    super.dispose();
  }

  void _onDesktop() {
    if (_desktop.reveals == _seen) return;
    _seen = _desktop.reveals;
    _reveal();
  }

  void _reveal({bool animate = true}) {
    if (!mounted) return;
    switch (_desktop.panel) {
      case DesktopPanel.nowPlaying:
        if (_scroll.hasClients) {
          animate
              ? _scroll.animateTo(0,
                  duration: motionDuration(context, StudioMotion.navigation),
                  curve: StudioMotion.enter)
              : _scroll.jumpTo(0);
        }
        return;
      case DesktopPanel.lyrics:
        setState(() => _lyricsOpen = true);
      case DesktopPanel.queue:
        setState(() => _queueOpen = true);
    }
    final key =
        _desktop.panel == DesktopPanel.lyrics ? _lyricsKey : _queueKey;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = key.currentContext;
      if (!mounted || target == null) return;
      Scrollable.ensureVisible(target,
          duration: animate ? motionDuration(context, StudioMotion.navigation) : Duration.zero,
          curve: StudioMotion.enter);
    });
  }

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
                      style: panelMetaStyle(context))));
        }
        final song = s.current;
        final next = QueueSections.of(s.playback.state).all.take(3).toList();
        // A plain column, not a lazy list: the Lyrics and Queue buttons scroll to
        // sections far down, and those need to exist to be found.
        return SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _PanelArtwork(s: s, song: song),
              const SizedBox(height: 16),
              _PanelTitle(s: s, song: song),
              const SizedBox(height: 16),
              if (!_compact)
              _LyricsCard(
                  key: _lyricsKey,
                  s: s,
                  open: _lyricsOpen,
                  onToggle: () => setState(() => _lyricsOpen = !_lyricsOpen)),
              _ArtistCard(s: s, song: song),
              _CreditsCard(s: s, song: song),
              if (!_compact)
              _QueueCard(
                  key: _queueKey,
                  s: s,
                  next: next,
                  open: _queueOpen,
                  onToggle: () => setState(() => _queueOpen = !_queueOpen)),
            ]));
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
    final scheme = Theme.of(context).colorScheme;
    final artist = panelArtistParts(song.artist);
    return Row(children: [
      Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(song.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: panelTitleStyle(context)),
        const SizedBox(height: 4),
        InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: () => openArtist(context, s, song),
            child: Text(artist.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: panelNameStyle(context)
                    .copyWith(color: scheme.onSurfaceVariant))),
      ])),
      IconButton(
          tooltip: s.liked ? shortcutLabel('Unlike (Ctrl+L)') : shortcutLabel('Like (Ctrl+L)'),
          onPressed: () => s.like(song),
          icon: PhosphorAssetIcon.fromMaterialIcon(
              s.liked ? Icons.favorite : Icons.favorite_border,
              color: s.liked ? scheme.onSurface : null)),
    ]);
  }
}

/// A rounded block with a heading, like the cards in the panel. [flush] keeps
/// the heading padded but lets the content run to the card's edges (rows
/// bring their own padding).
class _PanelCard extends StatelessWidget {
  const _PanelCard(
      {required this.title,
      required this.child,
      this.action,
      this.color,
      this.flush = false});
  final String title;
  final Widget child;
  final Widget? action;
  final Color? color;
  final bool flush;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
          color: color ??
              (_compact
                  ? Colors.transparent
                  : Theme.of(context).colorScheme.surfaceContainerHigh),
          borderRadius: BorderRadius.circular(_compact ? 0 : 12),
          clipBehavior: Clip.antiAlias,
          child: Padding(
              padding: EdgeInsets.fromLTRB(flush ? 0 : 16, 12, flush ? 0 : 16, 12),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                        padding: EdgeInsets.symmetric(horizontal: flush ? 16 : 0),
                        child: SizedBox(
                            height: 36,
                            child: Row(children: [
                              Expanded(
                                  child: Text(title,
                                      style: panelCardTitleStyle(context))),
                              if (action != null) action!,
                            ]))),
                    const SizedBox(height: 4),
                    child,
                  ]))));
}

/// A small text button in the card header.
Widget _cardAction(BuildContext context, String label, VoidCallback onPressed) =>
    TextButton(
        style: TextButton.styleFrom(
            minimumSize: const Size(0, 32),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            textStyle: panelMetaStyle(context)
                .copyWith(fontWeight: FontWeight.w700)),
        onPressed: onPressed,
        child: Text(label));

/// Lyrics: a two-line preview tinted by the artwork, or the full synced lyrics
/// when [open]. Hidden when no lyrics are found, unless the user asked for
/// them (then the card says so).
class _LyricsCard extends StatefulWidget {
  const _LyricsCard(
      {super.key, required this.s, required this.open, required this.onToggle});
  final MusicSession s;
  final bool open;
  final VoidCallback onToggle;
  @override
  State<_LyricsCard> createState() => _LyricsCardState();
}

class _LyricsCardState extends State<_LyricsCard> {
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
  Widget build(BuildContext context) {
    final key = LyricsRepository.metadataKey(s.current);
    if (key != _key) {
      _key = key;
      _loaded = _lyrics.forSong(s.current);
    }
    final scheme = Theme.of(context).colorScheme;
    return FutureBuilder<TrackLyrics?>(
        future: _loaded,
        builder: (context, snapshot) {
          final data = snapshot.data;
          final empty = data == null || data.lines.isEmpty;
          if (empty && !widget.open) return const SizedBox.shrink();
          return _PanelCard(
              title: widget.open ? 'Lyrics' : 'Lyrics preview',
              color: scheme.primaryContainer,
              action: empty
                  ? _cardAction(context, 'Hide', widget.onToggle)
                  : _cardAction(context, widget.open ? 'Show less' : 'Show all',
                      widget.onToggle),
              child: widget.open
                  ? SizedBox(
                      height: 360,
                      child: DefaultTextStyle.merge(
                          style: TextStyle(color: scheme.onPrimaryContainer),
                          child: SessionView(
                              session: s,
                              aspects: const [SessionAspect.progress],
                              builder: (context) => LyricsPanel(
                                  key: ValueKey(s.current.id),
                                  lyrics: _loaded,
                                  position: s.position,
                                  positionMilliseconds:
                                      s.positionMilliseconds))))
                  : data!.synced
                      ? SessionView(
                          session: s,
                          aspects: const [SessionAspect.progress],
                          builder: (context) {
                            final at = s.positionMilliseconds;
                            final index = max(
                                0,
                                data.lines.lastIndexWhere((line) =>
                                    line.at.inMilliseconds <= at - 250));
                            return _previewLines(context, data.lines, index);
                          })
                      : _previewLines(context, data.lines, 0));
        });
  }

  Widget _previewLines(BuildContext context, List<LyricLine> lines, int index) {
    final scheme = Theme.of(context).colorScheme;
    final shown =
        lines.skip(index).where((l) => l.text.trim().isNotEmpty).take(2);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, line) in shown.indexed)
        Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(line.text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge!.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: i == 0
                        ? scheme.onPrimaryContainer
                        : scheme.onPrimaryContainer.withValues(alpha: .55)))),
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
    final artist = panelArtistParts(song.artist);
    final known = s.knownTracks
        .where((x) => x.artistId == song.artistId && x.id != song.id)
        .take(3)
        .toList();
    return _PanelCard(
        title: 'About the artist',
        flush: true,
        action: _cardAction(
            context, 'Open', () => openArtist(context, s, song)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child:
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(panelLeadArtist(artist.name),
                    style: panelNameStyle(context)),
                if (artist.detail != null)
                  Text(artist.detail!, style: panelMetaStyle(context)),
              ])),
          for (final other in known) QueueSongRow(s: s, song: other),
        ]));
  }
}

class _CreditsCard extends StatelessWidget {
  const _CreditsCard({required this.s, required this.song});
  final MusicSession s;
  final Song song;

  @override
  Widget build(BuildContext context) {
    final artist = panelArtistParts(song.artist);
    Widget row(String name, String role, VoidCallback onTap) => InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: SizedBox(
            width: double.infinity,
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: panelNameStyle(context)),
                      Text(role, style: panelMetaStyle(context)),
                    ]))));
    return _PanelCard(
        title: 'Credits',
        child: Column(children: [
          row(artist.name, artist.name.contains(',') ? 'Artists' : 'Artist',
              () => openArtist(context, s, song)),
          if (song.album.trim().isNotEmpty)
            row(song.album, 'Album', () => openAlbum(context, s, song)),
        ]));
  }
}

/// The next songs, and the whole queue when [open].
class _QueueCard extends StatelessWidget {
  const _QueueCard(
      {super.key,
      required this.s,
      required this.next,
      required this.open,
      required this.onToggle});
  final MusicSession s;
  final List<Song> next;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) => _PanelCard(
      title: open ? 'Queue' : 'Next in queue',
      flush: true,
      action: _cardAction(context, open ? 'Show less' : 'Open queue', onToggle),
      child: open
          ? _PanelQueue(s: s)
          : next.isEmpty
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Text('Nothing is queued after this song.',
                      style: panelMetaStyle(context)))
              : Column(children: [
                  for (final song in next) QueueSongRow(s: s, song: song),
                ]));
}
