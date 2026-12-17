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
  late String _lyricsKey = LyricsRepository.metadataKey(widget.s.current);
  late final StreamSubscription<PlaybackState> _trackSubscription;
  bool _wasBusy = false;
  bool _lyricsMode = false;
  MusicSession get s => widget.s;

  @override
  void initState() {
    super.initState();
    _loaded = _lyrics.forSong(s.current);
    _wasBusy = s.busy;
    _trackSubscription = s.playback.stream.listen((state) {
      final starting = state.busy && !_wasBusy;
      _wasBusy = state.busy;
      _trackChanged(retry: starting);
    });
  }

  void _trackChanged({bool retry = false}) {
    final key = LyricsRepository.metadataKey(s.current);
    if (_lyricsKey == key && !retry) return;
    _lyricsKey = key;
    setState(() => _loaded = _lyrics.forSong(s.current));
  }

  @override
  void dispose() {
    _trackSubscription.cancel();
    super.dispose();
  }

  void _showPlayerOptions() => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
                leading: const Icon(Icons.queue_music),
                title: const Text('Queue'),
                onTap: () {
                  Navigator.pop(sheet);
                  openScreen(context, QueuePage(s: s));
                }),
            ListTile(
                leading: const Icon(Icons.lyrics_outlined),
                title: Text(_lyricsMode ? 'Show player' : 'Full-screen lyrics'),
                onTap: () {
                  Navigator.pop(sheet);
                  setState(() => _lyricsMode = !_lyricsMode);
                }),
            SessionView(
                session: s,
                aspects: const [SessionAspect.track, SessionAspect.downloads],
                builder: (context) {
                  final song = s.current;
                  final downloaded = s.downloaded.contains(song.id);
                  final progress = s.downloading[song.id];
                  return ListTile(
                      leading: Icon(downloaded
                          ? Icons.download_done
                          : Icons.download_outlined),
                      title: Text(downloaded
                          ? 'Downloaded'
                          : progress != null
                              ? '${s.downloads.state.stages[song.id] == 'converting' ? 'Converting to MP3' : 'Downloading'} · ${(progress * 100).round()}%'
                              : 'Download'),
                      subtitle: progress != null
                          ? const Text('Tap to cancel download')
                          : s.downloads.state.errors[song.id] != null
                              ? Text(s.downloads.state.errors[song.id]!)
                              : null,
                      onTap: downloaded ? null : () => s.download(song));
                }),
            ListTile(
                leading: const Icon(Icons.more_horiz),
                title: const Text('Track actions'),
                onTap: () {
                  Navigator.pop(sheet);
                  showTrackActions(context, s, s.current);
                }),
          ])));

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.track, SessionAspect.preferences, SessionAspect.library],
      builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        return Scaffold(
            backgroundColor: Colors.transparent,
            extendBody: _lyricsMode,
            bottomNavigationBar: _lyricsMode ? MiniPlaybackDock(s: s) : null,
            body: Stack(fit: StackFit.expand, children: [
              Positioned.fill(child: TrackBackdrop(song: s.current)),
              SafeArea(
                  top: false,
                  child: LayoutBuilder(builder: (context, box) {
                    final expandedHeight = kToolbarHeight;
                    return CustomScrollView(key: PageStorageKey(_lyricsMode ? 'player-lyrics' : 'player-cover'), slivers: [
                      SliverAppBar(
                          expandedHeight: expandedHeight,
                          pinned: true,
                          foregroundColor: Colors.white,
                          backgroundColor: Colors.transparent,
                          surfaceTintColor: Colors.transparent,
                          forceMaterialTransparency: true,
                          elevation: 0,
                          scrolledUnderElevation: 0,
                          systemOverlayStyle: SystemUiOverlayStyle.light,
                          actions: [
                            IconButton(tooltip: 'Equalizer', onPressed: () => openScreen(context, EqualizerPage(s: s)), icon: const Icon(Icons.tune)),
                            IconButton(tooltip: 'Player options', onPressed: _showPlayerOptions, icon: const Icon(Icons.more_horiz)),
                          ]),
                      if (_lyricsMode) ...[
                        SliverFillRemaining(
                            hasScrollBody: true,
                            child: SessionView(
                                session: s,
                                aspects: const [SessionAspect.progress],
                                builder: (context) => LyricsPanel(key: ValueKey(s.current.id), lyrics: _loaded, position: s.position))),
                      ] else
                        SliverToBoxAdapter(child: _CoverPlayerContent(s: s, lyrics: _loaded)),
                    ]);
                  }))
            ]));
      });
}

class _PlayerCoverImage extends StatelessWidget {
  const _PlayerCoverImage({required this.song, this.pixels});
  final Song song;
  final int? pixels;

  @override
  Widget build(BuildContext context) {
    if (song.isStream && song.artworkUrl?.trim().isNotEmpty != true) {
      return ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerHighest, child: const Center(child: WaveMark(size: 42)));
    }
    final requestedPixels = pixels ?? (max(MediaQuery.sizeOf(context).width, MediaQuery.sizeOf(context).height * .65) * MediaQuery.devicePixelRatioOf(context)).round().clamp(256, 1440).toInt();
    final ImageProvider<Object> source =
        song.artworkUrl == null ? AssetImage('assets/artwork/${song.artworkId}.png') : artworkImageProvider(sizedArtworkUrl(song.artworkUrl, requestedPixels)!);
    return AnimatedSwitcher(
        duration: motionDuration(context, 520),
        child: Image(
            key: ValueKey(song.id),
            image: ResizeImage(source, width: requestedPixels, height: requestedPixels),
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            errorBuilder: (_, __, ___) =>
                ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerHighest, child: const Center(child: WaveMark(size: 42)))));
  }
}

class _CoverPlayerContent extends StatelessWidget {
  const _CoverPlayerContent({required this.s, required this.lyrics});
  final MusicSession s;
  final Future<TrackLyrics?> lyrics;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final upcoming = s.queue.where((song) => song.id != s.current.id).toList();
    return Center(
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 44),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _CoverLyricsWindow(s: s, lyrics: lyrics, trackId: s.current.id),
                  const SizedBox(height: 32),
                  Row(children: [
                    Semantics(
                        button: true,
                        label: 'Open album ${s.current.album}',
                        child: Tooltip(
                            message: 'View album',
                            child: ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: SizedBox.square(
                                    dimension: 68,
                                    child: Stack(fit: StackFit.expand, children: [
                                      _PlayerCoverImage(song: s.current),
                                      Material(
                                          color: Colors.transparent,
                                          child: InkWell(onTap: () => openAlbum(context, s, s.current))),
                                    ]))))),
                    const SizedBox(width: 14),
                    Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.current.title,
                          maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(s.current.artist,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium?.copyWith(color: scheme.onSurfaceVariant)),
                    ])),
                    IconButton(
                      tooltip: s.liked ? 'Unlike track' : 'Like track',
                      onPressed: () => s.like(s.current),
                      icon: Icon(
                        s.liked ? Icons.favorite : Icons.favorite_border,
                      ),
                    ),
                  ]),
                  const SizedBox(height: 24),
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
                            openScreen(context, CollectionPage(s: s, title: 'Offline library', items: const [], kind: 'Offline library'));
                          } else {
                            s.play(s.current);
                          }
                        })
                  else ...[
                    PlaybackControls(s: s),
                  ],
                  if (upcoming.isNotEmpty) ...[
                    const SizedBox(height: 32),
                    const SectionTitle('Up next'),
                    const SizedBox(height: 4),
                    ...upcoming.map((song) => TrackRow(key: ValueKey(song.id), song: song, s: s)),
                  ],
                ]))));
  }
}

class _CoverLyricsWindow extends StatelessWidget {
  const _CoverLyricsWindow({required this.s, required this.lyrics, required this.trackId});
  final MusicSession s;
  final Future<TrackLyrics?> lyrics;
  final String trackId;

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.progress],
      builder: (context) {
        final height = (MediaQuery.sizeOf(context).height * .35).clamp(190.0, 360.0).toDouble();
        return SizedBox(
            height: height,
            child: FutureBuilder<TrackLyrics?>(
                key: ValueKey(trackId),
                future: lyrics,
                builder: (context, snapshot) {
                  final data = snapshot.data;
                  if (data == null || data.lines.isEmpty) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2)));
                    }
                    return Center(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('🐱', style: TextStyle(fontSize: 36)),
                      const SizedBox(height: 8),
                      Text('No lyrics available',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                    ]));
                  }
                  return LyricsPanel(lyrics: lyrics, position: s.position);
                }));
      });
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
                          value: s.busy ? null : (s.position / s.duration).clamp(0, 1),
                          minHeight: 2,
                          color: scheme.primary,
                          backgroundColor: scheme.outlineVariant),
                      const SizedBox(height: 10),
                      Row(children: [
                        Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(s.current.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall),
                          Text(s.current.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                        ])),
                        IconButton(tooltip: 'Previous', onPressed: () => s.next(-1), icon: const Icon(Icons.skip_previous)),
                        IconButton.filled(tooltip: s.playing ? 'Pause' : 'Play', onPressed: s.busy ? null : s.toggle, icon: TransportIcon(playing: s.playing)),
                        IconButton(tooltip: 'Next', onPressed: () => s.next(), icon: const Icon(Icons.skip_next)),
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
                    Icon(Icons.lyrics_outlined, size: 34, color: Theme.of(context).colorScheme.secondary),
                    const SizedBox(height: 12),
                    Text(snapshot.hasError ? 'Lyrics could not be loaded' : 'Lyrics aren’t available for this track',
                        textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    Text('Lyrics are provided by LRCLIB when a match is available.', textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
                  ])));
        }
        if (!data.synced) {
          return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
              child: Text(data.lines.map((line) => line.text).join('\n'), style: Theme.of(context).textTheme.titleMedium?.copyWith(height: 1.9)));
        }
        final active = max(0, data.lines.lastIndexWhere((line) => line.at.inSeconds <= position));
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
  final _controller = ScrollController();
  final _activeLineKey = GlobalKey();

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
      final activeContext = _activeLineKey.currentContext;
      if (!mounted || activeContext == null) return;
      Scrollable.ensureVisible(activeContext,
          alignment: .5,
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
  Widget build(BuildContext context) => ListView(
      controller: _controller,
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
      children: [
        for (var index = 0; index < widget.lines.length; index++)
          Padding(
              key: index == widget.active ? _activeLineKey : null,
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Center(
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
                      child: Text(widget.lines[index].text))))
      ]);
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
                semanticFormatterCallback: (v) => '${fmt(v.round())} of ${fmt(s.duration)}',
                value: (_scrubPosition ?? s.position.toDouble()).clamp(0, s.duration.toDouble()),
                max: s.duration.toDouble(),
                onChanged: s.busy ? null : (v) => setState(() => _scrubPosition = v),
                onChangeStart: (v) => setState(() => _scrubPosition = v),
                onChangeEnd: (v) {
                  s.seek(v.round());
                  setState(() => _scrubPosition = null);
                }),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(fmt((_scrubPosition ?? s.position.toDouble()).round()), style: Theme.of(context).textTheme.bodySmall),
              Text(fmt(s.duration), style: Theme.of(context).textTheme.bodySmall)
            ]),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              IconButton(
                  tooltip: 'Shuffle',
                  isSelected: s.shuffle,
                  onPressed: () {
                    s.setShuffle(!s.shuffle);
                  },
                  icon: Icon(Icons.shuffle, color: s.shuffle ? Theme.of(context).colorScheme.secondary : null)),
              IconButton(tooltip: 'Previous', onPressed: () => s.next(-1), icon: const Icon(Icons.skip_previous)),
              IconButton.filled(
                  tooltip: s.busy
                      ? 'Loading'
                      : s.playing
                          ? 'Pause'
                          : 'Play',
                  onPressed: s.busy ? null : s.toggle,
                  icon: s.busy
                      ? SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Theme.of(context).colorScheme.onPrimary))
                      : TransportIcon(playing: s.playing),
                  iconSize: 36),
              IconButton(tooltip: 'Next', onPressed: () => s.next(), icon: const Icon(Icons.skip_next)),
              IconButton(
                  tooltip: 'Repeat track',
                  isSelected: s.repeat,
                  onPressed: () {
                    s.setRepeat(!s.repeat);
                  },
                  icon: Icon(Icons.repeat, color: s.repeat ? Theme.of(context).colorScheme.secondary : null))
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
                header: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
                  if (upcoming.isEmpty) const EmptyView(title: 'You are all caught up', message: 'Add songs to your queue from a track menu.')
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
                      title: Text(x.title, maxLines: 1, overflow: TextOverflow.ellipsis),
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
                                  PopupMenuItem(value: 'Move up', child: Text('Move up')),
                                  PopupMenuItem(value: 'Move down', child: Text('Move down')),
                                  PopupMenuItem(value: 'Remove', child: Text('Remove'))
                                ]),
                        ReorderableDragStartListener(index: i, child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.drag_handle)))
                      ]));
                }));
      });
}
