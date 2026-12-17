part of '../../../app/app.dart';

class NowPlaying extends StatefulWidget {
  const NowPlaying({super.key, required this.s});
  final MusicSession s;
  @override
  State<NowPlaying> createState() => _NowPlayingState();
}

class _NowPlayingState extends State<NowPlaying> {
  late final LyricsRepository _lyrics = LyricsRepository();
  late Future<TrackLyrics?> _loaded;
  late String _trackId = widget.s.current.id;
  late final StreamSubscription<Song> _trackSubscription;
  bool _lyricsMode = false;
  MusicSession get s => widget.s;

  @override
  void initState() {
    super.initState();
    _loaded = _lyrics.forSong(s.current);
    _trackSubscription = s.playback.stream
        .map((state) => state.current)
        .distinct((previous, current) => previous.id == current.id)
        .listen((_) => _trackChanged());
  }

  void _trackChanged() {
    if (_trackId == s.current.id) return;
    _trackId = s.current.id;
    setState(() => _loaded = _lyrics.forSong(s.current));
  }

  @override
  void dispose() {
    _trackSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [
        SessionAspect.track,
        SessionAspect.preferences,
        SessionAspect.library
      ],
      builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        return Scaffold(
            backgroundColor: scheme.surface,
            bottomNavigationBar: _lyricsMode ? MiniPlaybackDock(s: s) : null,
            body: SafeArea(
                top: false,
                child: LayoutBuilder(builder: (context, box) {
                  final expandedHeight = _lyricsMode
                      ? min(320.0, max(220.0, box.maxHeight * .32))
                      : 152.0;
                  return CustomScrollView(
                      key: PageStorageKey(
                          _lyricsMode ? 'player-lyrics' : 'player-cover'),
                      slivers: [
                        SliverAppBar(
                            expandedHeight: expandedHeight,
                            pinned: true,
                            stretch: !_lyricsMode,
                            foregroundColor: Colors.white,
                            backgroundColor: scheme.surface,
                            surfaceTintColor: Colors.transparent,
                            systemOverlayStyle: SystemUiOverlayStyle.light,
                            flexibleSpace: FlexibleSpaceBar(
                                collapseMode: CollapseMode.parallax,
                                background: _lyricsMode
                                    ? _LyricsBackdrop(song: s.current)
                                    : _CoverBackdrop(song: s.current)),
                            actions: [
                              IconButton(
                                  tooltip: _lyricsMode
                                      ? 'Show cover'
                                      : 'Show lyrics',
                                  onPressed: () => setState(
                                      () => _lyricsMode = !_lyricsMode),
                                  icon: Icon(_lyricsMode
                                      ? Icons.album_outlined
                                      : Icons.lyrics_outlined)),
                              IconButton(
                                  tooltip: 'Open queue',
                                  onPressed: () =>
                                      openScreen(context, QueuePage(s: s)),
                                  icon: const Icon(Icons.queue_music)),
                              IconButton(
                                  tooltip: 'Track actions',
                                  onPressed: () =>
                                      showTrackActions(context, s, s.current),
                                  icon: const Icon(Icons.more_horiz)),
                            ]),
                        if (_lyricsMode) ...[
                          SliverToBoxAdapter(
                              child: Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(24, 8, 24, 2),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text('LYRICS',
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelMedium
                                                ?.copyWith(
                                                    color:
                                                        scheme.onSurfaceVariant,
                                                    letterSpacing: 1.8,
                                                    fontWeight:
                                                        FontWeight.w700)),
                                        const SizedBox(height: 8),
                                        Text(s.current.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge),
                                        Text(s.current.artist,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium
                                                ?.copyWith(
                                                    color: scheme
                                                        .onSurfaceVariant)),
                                      ]))),
                          SliverFillRemaining(
                              hasScrollBody: true,
                              child: SessionView(
                                  session: s,
                                  aspects: const [SessionAspect.progress],
                                  builder: (context) => LyricsPanel(
                                      key: ValueKey(s.current.id),
                                      lyrics: _loaded,
                                      position: s.position))),
                        ] else
                          SliverToBoxAdapter(
                              child:
                                  _CoverPlayerContent(s: s, lyrics: _loaded)),
                      ]);
                })));
      });
}

class _CoverBackdrop extends StatelessWidget {
  const _CoverBackdrop({required this.song});
  final Song song;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
            child: Transform.scale(
                scale: 1.16, child: _PlayerCoverImage(song: song))),
        DecoratedBox(
            decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [
              0,
              .35,
              .72,
              1
            ],
                    colors: [
              Colors.black.withValues(alpha: .42),
              Theme.of(context).colorScheme.surface.withValues(alpha: .25),
              Theme.of(context).colorScheme.surface.withValues(alpha: .82),
              Theme.of(context).colorScheme.surface,
            ]))),
      ]);
}

class _LyricsBackdrop extends StatelessWidget {
  const _LyricsBackdrop({required this.song});
  final Song song;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: _PlayerCoverImage(song: song)),
        ColoredBox(
            color:
                Theme.of(context).colorScheme.surface.withValues(alpha: .56)),
      ]);
}

class _PlayerCoverImage extends StatelessWidget {
  const _PlayerCoverImage({required this.song});
  final Song song;

  @override
  Widget build(BuildContext context) {
    final side = max(MediaQuery.sizeOf(context).width,
        MediaQuery.sizeOf(context).height * .65);
    final pixels = (side * MediaQuery.devicePixelRatioOf(context))
        .round()
        .clamp(256, 1440)
        .toInt();
    final ImageProvider<Object> source = song.artworkUrl == null
        ? AssetImage('assets/artwork/${song.artworkId}.png')
        : artworkImageProvider(sizedArtworkUrl(song.artworkUrl, pixels)!);
    return AnimatedSwitcher(
        duration: motionDuration(context, 520),
        child: Image(
            key: ValueKey(song.id),
            image: ResizeImage(source, width: pixels, height: pixels),
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            errorBuilder: (_, __, ___) => ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: const Center(child: WaveMark(size: 42)))));
  }
}

class _CoverPlayerContent extends StatelessWidget {
  const _CoverPlayerContent({required this.s, required this.lyrics});
  final MusicSession s;
  final Future<TrackLyrics?> lyrics;

  @override
  Widget build(BuildContext context) => FutureBuilder<TrackLyrics?>(
      future: lyrics,
      builder: (context, snapshot) =>
          _buildContent(context, snapshot.data?.lines.isNotEmpty ?? false));

  Widget _buildContent(BuildContext context, bool hasLyrics) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final upcoming = s.queue.where((song) => song.id != s.current.id).toList();
    return Center(
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 2, 24, 44),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (hasLyrics) ...[
                        _CompactLyricsPreview(
                            s: s, lyrics: lyrics, trackId: s.current.id),
                        const SizedBox(height: 8),
                      ] else ...[
                        Center(child:
                            LayoutBuilder(builder: (context, constraints) {
                          final size = min(280.0, constraints.maxWidth * .76);
                          return ClipRRect(
                              borderRadius: BorderRadius.circular(24),
                              child: SizedBox.square(
                                  dimension: size,
                                  child: _PlayerCoverImage(song: s.current)));
                        })),
                        const SizedBox(height: 16),
                      ],
                      Row(children: [
                        if (hasLyrics) ...[
                          ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: SizedBox.square(
                                  dimension: 68,
                                  child: _PlayerCoverImage(song: s.current))),
                          const SizedBox(width: 14),
                        ],
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text(s.current.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w700)),
                              const SizedBox(height: 4),
                              Text(s.current.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                      color: scheme.onSurfaceVariant)),
                            ])),
                        IconButton.filledTonal(
                            tooltip: s.liked ? 'Unlike track' : 'Like track',
                            onPressed: () => s.like(s.current),
                            icon: Icon(s.liked
                                ? Icons.favorite
                                : Icons.favorite_border)),
                      ]),
                      const SizedBox(height: 12),
                      if (s.playbackError)
                        StatePanel(
                            title: 'Playback failed',
                            message: s.offline
                                ? 'This track is not downloaded. Choose a song from your offline library.'
                                : s.playbackMessage.isNotEmpty
                                    ? '${s.playbackMessage}. Try another track or retry.'
                                    : 'This track could not be loaded. Choose another track or try again.',
                            icon: Icons.error_outline,
                            button: s.offline ? 'Offline library' : 'Retry',
                            onPressed: () {
                              if (s.offline) {
                                openScreen(
                                    context,
                                    CollectionPage(
                                        s: s,
                                        title: 'Offline library',
                                        items: const [],
                                        kind: 'Offline library'));
                              } else {
                                s.play(s.current);
                              }
                            })
                      else ...[
                        PlaybackControls(s: s),
                        Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                                onPressed: () =>
                                    openScreen(context, EqualizerPage(s: s)),
                                icon: const Icon(Icons.tune, size: 18),
                                label: const Text('Equalizer'))),
                      ],
                      if (upcoming.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        SectionHeading(
                            title: 'Up next',
                            action: 'View queue',
                            onAction: () =>
                                openScreen(context, QueuePage(s: s))),
                        const SizedBox(height: 4),
                        ...upcoming.take(3).map((song) =>
                            TrackRow(key: ValueKey(song.id), song: song, s: s)),
                      ],
                    ]))));
  }
}

class _CompactLyricsPreview extends StatelessWidget {
  const _CompactLyricsPreview(
      {required this.s, required this.lyrics, required this.trackId});
  final MusicSession s;
  final Future<TrackLyrics?> lyrics;
  final String trackId;

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.progress],
      builder: (context) => FutureBuilder<TrackLyrics?>(
          key: ValueKey(trackId),
          future: lyrics,
          builder: (context, snapshot) {
            final data = snapshot.data;
            if (data == null || data.lines.isEmpty) {
              return const SizedBox.shrink();
            }
            final active = data.synced
                ? max(
                    0,
                    data.lines.lastIndexWhere(
                        (line) => line.at.inSeconds <= s.position))
                : 0;
            final next = active + 1 < data.lines.length
                ? data.lines[active + 1].text
                : null;
            final scheme = Theme.of(context).colorScheme;
            return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('LYRICS',
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  letterSpacing: 1.5,
                                  fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(data.lines[active].text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.start,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700)),
                      if (next != null)
                        Text(next,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.start,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(
                                    color: scheme.onSurfaceVariant
                                        .withValues(alpha: .7))),
                    ]));
          }));
}

class MiniPlaybackDock extends StatelessWidget {
  const MiniPlaybackDock({super.key, required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) => SafeArea(
      top: false,
      child: SessionView(
          session: s,
          aspects: const [SessionAspect.progress],
          builder: (context) {
            final scheme = Theme.of(context).colorScheme;
            return Material(
                color: scheme.surfaceContainer,
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      LinearProgressIndicator(
                          value: s.busy
                              ? null
                              : (s.position / s.duration).clamp(0, 1),
                          minHeight: 2,
                          color: scheme.primary,
                          backgroundColor: scheme.outlineVariant),
                      const SizedBox(height: 10),
                      Row(children: [
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text(s.current.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      Theme.of(context).textTheme.titleSmall),
                              Text(s.current.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall),
                            ])),
                        IconButton(
                            tooltip: 'Previous',
                            onPressed: () => s.next(-1),
                            icon: const Icon(Icons.skip_previous)),
                        IconButton.filled(
                            tooltip: s.playing ? 'Pause' : 'Play',
                            onPressed: s.busy ? null : s.toggle,
                            icon: TransportIcon(playing: s.playing)),
                        IconButton(
                            tooltip: 'Next',
                            onPressed: () => s.next(),
                            icon: const Icon(Icons.skip_next)),
                      ]),
                    ])));
          }));
}

class LyricsPanel extends StatelessWidget {
  const LyricsPanel({super.key, required this.lyrics, required this.position});
  final Future<TrackLyrics?> lyrics;
  final int position;

  @override
  Widget build(BuildContext context) => FutureBuilder<TrackLyrics?>(
      future: lyrics,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final data = snapshot.data;
        if (data == null || data.lines.isEmpty) {
          return Center(
              child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.lyrics_outlined,
                        size: 34,
                        color: Theme.of(context).colorScheme.secondary),
                    const SizedBox(height: 12),
                    Text(
                        snapshot.hasError
                            ? 'Lyrics could not be loaded'
                            : 'Lyrics aren’t available for this track',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    Text(
                        'Lyrics are provided by LRCLIB when a match is available.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall),
                  ])));
        }
        if (!data.synced) {
          return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
              child: Text(data.lines.map((line) => line.text).join('\n'),
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(height: 1.9)));
        }
        final active = max(0,
            data.lines.lastIndexWhere((line) => line.at.inSeconds <= position));
        return _SyncedLyricsList(lines: data.lines, active: active);
      });
}

class _SyncedLyricsList extends StatefulWidget {
  const _SyncedLyricsList({required this.lines, required this.active});
  final List<LyricLine> lines;
  final int active;

  @override
  State<_SyncedLyricsList> createState() => _SyncedLyricsListState();
}

class _SyncedLyricsListState extends State<_SyncedLyricsList> {
  static const _lineExtent = 76.0;
  final _controller = ScrollController();

  @override
  void initState() {
    super.initState();
    _centerActiveLine();
  }

  @override
  void didUpdateWidget(covariant _SyncedLyricsList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _centerActiveLine();
  }

  void _centerActiveLine() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients) return;
      final position = _controller.position;
      final target = (widget.active * _lineExtent -
              (position.viewportDimension - _lineExtent) / 2)
          .clamp(position.minScrollExtent, position.maxScrollExtent);
      _controller.animateTo(target,
          duration: motionDuration(context, 420),
          curve: Curves.easeInOutCubicEmphasized);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView.builder(
      controller: _controller,
      itemExtent: _lineExtent,
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
      itemCount: widget.lines.length,
      itemBuilder: (context, index) => Center(
          child: AnimatedDefaultTextStyle(
              duration: motionDuration(context, 260),
              curve: Curves.easeOutCubic,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge!.copyWith(
                  fontSize: index == widget.active ? 25 : 19,
                  fontWeight: index == widget.active
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: index == widget.active
                      ? Theme.of(context).colorScheme.onSurface
                      : Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant
                          .withValues(alpha: .52),
                  height: 1.18),
              child: Text(widget.lines[index].text,
                  maxLines: 2, overflow: TextOverflow.ellipsis))));
}

class PlaybackControls extends StatefulWidget {
  const PlaybackControls({super.key, required this.s});
  final MusicSession s;
  @override
  State<PlaybackControls> createState() => _PlaybackControlsState();
}

class _PlaybackControlsState extends State<PlaybackControls> {
  double? _scrubPosition;
  MusicSession get s => widget.s;
  String fmt(int v) => '${v ~/ 60}:${(v % 60).toString().padLeft(2, '0')}';
  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.progress],
      builder: (context) => Column(mainAxisSize: MainAxisSize.min, children: [
            Slider(
                semanticFormatterCallback: (v) =>
                    '${fmt(v.round())} of ${fmt(s.duration)}',
                value: (_scrubPosition ?? s.position.toDouble())
                    .clamp(0, s.duration.toDouble()),
                max: s.duration.toDouble(),
                onChanged:
                    s.busy ? null : (v) => setState(() => _scrubPosition = v),
                onChangeStart: (v) => setState(() => _scrubPosition = v),
                onChangeEnd: (v) {
                  s.seek(v.round());
                  setState(() => _scrubPosition = null);
                }),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(fmt((_scrubPosition ?? s.position.toDouble()).round()),
                  style: Theme.of(context).textTheme.bodySmall),
              Text(fmt(s.duration),
                  style: Theme.of(context).textTheme.bodySmall)
            ]),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              IconButton(
                  tooltip: 'Shuffle',
                  isSelected: s.shuffle,
                  onPressed: () {
                    s.setShuffle(!s.shuffle);
                  },
                  icon: Icon(Icons.shuffle,
                      color: s.shuffle
                          ? Theme.of(context).colorScheme.secondary
                          : null)),
              IconButton(
                  tooltip: 'Previous',
                  onPressed: () => s.next(-1),
                  icon: const Icon(Icons.skip_previous)),
              IconButton.filled(
                  tooltip: s.busy
                      ? 'Loading'
                      : s.playing
                          ? 'Pause'
                          : 'Play',
                  onPressed: s.busy ? null : s.toggle,
                  icon: s.busy
                      ? SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Theme.of(context).colorScheme.onPrimary))
                      : TransportIcon(playing: s.playing),
                  iconSize: 36),
              IconButton(
                  tooltip: 'Next',
                  onPressed: () => s.next(),
                  icon: const Icon(Icons.skip_next)),
              IconButton(
                  tooltip: 'Repeat track',
                  isSelected: s.repeat,
                  onPressed: () {
                    s.setRepeat(!s.repeat);
                  },
                  icon: Icon(Icons.repeat,
                      color: s.repeat
                          ? Theme.of(context).colorScheme.secondary
                          : null))
            ])
          ]));
}

class QueuePage extends StatelessWidget {
  const QueuePage({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      builder: (context) {
        final upcoming = s.queue.where((x) => x.id != s.current.id).toList();
        return DetailFrame(
            s: s,
            title: 'Queue',
            transport: false,
            child: ReorderableListView.builder(
                padding: pagePadding,
                header: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionTitle('Now playing'),
                      TrackRow(song: s.current, s: s),
                      const SizedBox(height: 20),
                      Row(children: [
                        const Expanded(child: SectionTitle('Up next')),
                        TextButton(
                            onPressed: upcoming.isEmpty
                                ? null
                                : () {
                                    s.clearUpcoming();
                                  },
                            child: const Text('Clear'))
                      ]),
                      if (upcoming.isEmpty)
                        const EmptyView(
                            title: 'You are all caught up',
                            message:
                                'Add songs to your queue from a track menu.')
                    ]),
                itemCount: upcoming.length,
                buildDefaultDragHandles: false,
                onReorder: (a, b) {
                  s.reorderUpcoming(a, b);
                },
                itemBuilder: (context, i) {
                  final x = upcoming[i];
                  return ListTile(
                      key: ValueKey(x.id),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      leading: Art(song: x, size: 44),
                      title: Text(x.title,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(x.artist),
                      onTap: () => s.play(x),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        PopupMenuButton<String>(
                            tooltip: 'Queue actions for ${x.title}',
                            onSelected: (v) {
                              final at = s.queue.indexOf(x);
                              if (v == 'Remove') {
                                s.removeFromQueue(at);
                              } else {
                                final move = v == 'Move up' ? -1 : 1;
                                s.moveInQueue(x, move);
                              }
                            },
                            itemBuilder: (_) => const [
                                  PopupMenuItem(
                                      value: 'Move up', child: Text('Move up')),
                                  PopupMenuItem(
                                      value: 'Move down',
                                      child: Text('Move down')),
                                  PopupMenuItem(
                                      value: 'Remove', child: Text('Remove'))
                                ]),
                        ReorderableDragStartListener(
                            index: i,
                            child: const Padding(
                                padding: EdgeInsets.all(8),
                                child: Icon(Icons.drag_handle)))
                      ]));
                }));
      });
}
