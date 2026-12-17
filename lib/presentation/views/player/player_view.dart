part of '../../../app/app.dart';

class NowPlaying extends StatefulWidget {
  const NowPlaying({super.key, required this.s, this.artworkTag});
  final MusicSession s;
  final Object? artworkTag;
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
                      leading: _DownloadMotionIcon(
                          downloaded: downloaded, progress: progress, size: 24),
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
      aspects: const [
        SessionAspect.track,
        SessionAspect.preferences,
        SessionAspect.library
      ],
      builder: (context) {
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
                    return CustomScrollView(
                        key: PageStorageKey(
                            _lyricsMode ? 'player-lyrics' : 'player-cover'),
                        slivers: [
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
                              flexibleSpace: const _PlayerDismissSwipe(
                                  child: SizedBox.expand()),
                              actions: [
                                IconButton(
                                    tooltip: 'Equalizer',
                                    onPressed: () => openScreen(
                                        context, EqualizerPage(s: s)),
                                    icon: const Icon(Icons.tune)),
                                IconButton(
                                    tooltip: 'Player options',
                                    onPressed: _showPlayerOptions,
                                    icon: const Icon(Icons.more_horiz)),
                              ]),
                          if (_lyricsMode) ...[
                            SliverFillRemaining(
                                hasScrollBody: true,
                                child: SessionView(
                                    session: s,
                                    aspects: const [SessionAspect.progress],
                                    builder: (context) => LyricsPanel(
                                        key: ValueKey(s.current.id),
                                        lyrics: _loaded,
                                        position: s.position,
                                        positionMilliseconds:
                                            s.positionMilliseconds))),
                          ] else
                            SliverToBoxAdapter(
                                child: _CoverPlayerContent(
                                    s: s,
                                    lyrics: _loaded,
                                    artworkTag: widget.artworkTag)),
                        ]);
                  }))
            ]));
      });
}

class _PlayerDismissSwipe extends StatefulWidget {
  const _PlayerDismissSwipe({required this.child});
  final Widget child;

  @override
  State<_PlayerDismissSwipe> createState() => _PlayerDismissSwipeState();
}

class _PlayerDismissSwipeState extends State<_PlayerDismissSwipe> {
  double _distance = 0;

  @override
  Widget build(BuildContext context) => GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragStart: (_) => _distance = 0,
      onVerticalDragUpdate: (details) => _distance += details.delta.dy,
      onVerticalDragEnd: (details) {
        if (_distance >= 48 ||
            (_distance >= 16 && (details.primaryVelocity ?? 0) > 450)) {
          Navigator.of(context).maybePop();
        }
      },
      child: widget.child);
}

class _PlayerCoverImage extends StatefulWidget {
  const _PlayerCoverImage({required this.song, this.pixels, this.slide = 0});
  final Song song;
  final int? pixels;
  final double slide;

  @override
  State<_PlayerCoverImage> createState() => _PlayerCoverImageState();
}

class _PlayerCoverImageState extends State<_PlayerCoverImage> {
  ImageProvider<Object>? _requested, _visible;
  int _request = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadArtwork();
  }

  @override
  void didUpdateWidget(covariant _PlayerCoverImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.song != widget.song || oldWidget.pixels != widget.pixels)
      _loadArtwork();
  }

  void _loadArtwork() {
    final song = widget.song;
    final pixels = widget.pixels ??
        (68 * MediaQuery.devicePixelRatioOf(context)).round().clamp(68, 512);
    final artworkUrl = song.artworkUrl;
    final url = artworkUrl == null || artworkUrl.trim().isEmpty
        ? null
        : sizedArtworkUrl(artworkUrl, pixels);
    final ImageProvider<Object>? source = url != null
        ? artworkImageProvider(url)
        : song.isStream
            ? null
            : AssetImage('assets/artwork/${song.artworkId}.png');
    final candidate = source == null
        ? null
        : ResizeImage(source, width: pixels, height: pixels);
    if (candidate == _requested) return;
    _requested = candidate;
    final request = ++_request;
    if (candidate == null) {
      _visible = null;
      return;
    }
    // Keep the previous cover visible until the incoming image is decoded.
    var failed = false;
    precacheImage(candidate, context, onError: (_, __) => failed = true)
        .then((_) {
      if (!mounted || request != _request) return;
      setState(() => _visible = failed ? null : candidate);
    });
  }

  @override
  Widget build(BuildContext context) {
    final image = _visible;
    final placeholder = ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: widget.pixels == null
            ? const Center(child: WaveMark(size: 32))
            : null);
    final child = image == null
        ? placeholder
        : Image(
            key: ValueKey(image),
            image: image,
            width: double.infinity,
            height: double.infinity,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => placeholder);
    if (widget.pixels == null) {
      return MotionSwitcher(duration: 300, slide: widget.slide, child: child);
    }
    return AnimatedSwitcher(
        duration: motionDuration(context, 560),
        layoutBuilder: (current, previous) =>
            Stack(fit: StackFit.expand, children: [
              ...previous,
              if (current != null) current,
            ]),
        switchInCurve: Curves.easeOutCubic,
        child: child);
  }
}

class _CoverPlayerContent extends StatelessWidget {
  const _CoverPlayerContent(
      {required this.s, required this.lyrics, this.artworkTag});
  final MusicSession s;
  final Future<TrackLyrics?> lyrics;
  final Object? artworkTag;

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
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Entrance(
                          child: _CoverLyricsWindow(
                              s: s, lyrics: lyrics, trackId: s.current.id)),
                      const SizedBox(height: 32),
                      Row(children: [
                        Semantics(
                            button: true,
                            label: 'Open album ${s.current.album}',
                            child: Tooltip(
                                message: 'View album',
                                child: _PlayerDismissSwipe(
                                    child: _artworkHero(
                                        context,
                                        artworkTag,
                                        ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(16),
                                            child: SizedBox.square(
                                                dimension: 68,
                                                child: Stack(
                                                    fit: StackFit.expand,
                                                    children: [
                                                      _PlayerCoverImage(
                                                          song: s.current,
                                                          slide: s
                                                                  .playback
                                                                  .state
                                                                  .trackSlide *
                                                              .18),
                                                      Material(
                                                          color: Colors
                                                              .transparent,
                                                          child: InkWell(
                                                              onTap: () =>
                                                                  openAlbum(
                                                                      context,
                                                                      s,
                                                                      s.current))),
                                                    ]))))))),
                        const SizedBox(width: 10),
                        Expanded(
                            child: ClipRect(
                                child: MotionSwitcher(
                                    duration: 300,
                                    slide: s.playback.state.trackSlide * .08,
                                    child: SizedBox(
                                        key: ValueKey(s.current.id),
                                        width: double.infinity,
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(s.current.title,
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme.headlineSmall
                                                      ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.w700)),
                                              _PlayerArtistLink(
                                                  session: s,
                                                  song: s.current,
                                                  style: theme
                                                      .textTheme.titleMedium),
                                            ]))))),
                        IconButton(
                          tooltip: s.liked ? 'Unlike track' : 'Like track',
                          onPressed: () => s.like(s.current),
                          icon: TweenAnimationBuilder<double>(
                              tween: Tween(end: s.liked ? 1.0 : 0.0),
                              duration: motionDuration(context, 330),
                              curve: Curves.easeOutCubic,
                              builder: (context, value, _) => Transform.scale(
                                  scale: 1 + sin(value * pi) * .19,
                                  child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        Icon(Icons.favorite_border,
                                            color: scheme.onSurfaceVariant),
                                        Icon(Icons.favorite,
                                            color: scheme.primary
                                                .withValues(alpha: value)),
                                      ]))),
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
                        Entrance(
                            order: 2,
                            child: PlaybackControls(
                                key: ValueKey(s.current.id), s: s)),
                      ],
                      if (upcoming.isNotEmpty) ...[
                        const SizedBox(height: 32),
                        const SectionTitle('Up next'),
                        const SizedBox(height: 4),
                        ...upcoming.map((song) =>
                            TrackRow(key: ValueKey(song.id), song: song, s: s)),
                      ],
                    ]))));
  }
}

class _CoverLyricsWindow extends StatelessWidget {
  const _CoverLyricsWindow(
      {required this.s, required this.lyrics, required this.trackId});
  final MusicSession s;
  final Future<TrackLyrics?> lyrics;
  final String trackId;

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.progress],
      builder: (context) {
        final height = (MediaQuery.sizeOf(context).height * .35)
            .clamp(190.0, 360.0)
            .toDouble();
        return SizedBox(
            height: height,
            child: FutureBuilder<TrackLyrics?>(
                key: ValueKey(trackId),
                future: lyrics,
                builder: (context, snapshot) {
                  final data = snapshot.data;
                  if (data == null || data.lines.isEmpty) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(
                          child: SizedBox.square(
                              dimension: 24,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2)));
                    }
                    return Center(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('🐱', style: TextStyle(fontSize: 36)),
                      const SizedBox(height: 8),
                      Text('No lyrics available',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant)),
                    ]));
                  }
                  return LyricsPanel(
                      lyrics: lyrics,
                      position: s.position,
                      positionMilliseconds: s.positionMilliseconds);
                }));
      });
}

class _PlayerArtistLink extends StatelessWidget {
  const _PlayerArtistLink(
      {required this.session, required this.song, required this.style});
  final MusicSession session;
  final Song song;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Semantics(
      link: true,
      child: Material(
          color: Colors.transparent,
          child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => openArtist(context, session, song),
              child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(song.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurfaceVariant))))));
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
                              _PlayerArtistLink(
                                  session: s,
                                  song: s.current,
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
  const LyricsPanel(
      {super.key,
      required this.lyrics,
      required this.position,
      this.positionMilliseconds});
  final Future<TrackLyrics?> lyrics;
  final int position;
  final int? positionMilliseconds;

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
              key: const PageStorageKey('plain-lyrics'),
              primary: false,
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
              child: Text(data.lines.map((line) => line.text).join('\n'),
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(height: 1.9)));
        }
        // Keep the current lyric briefly past its source timestamp. LRCLIB
        // timestamps can lead the vocal slightly, so this calibration avoids
        // advancing the highlight before the line lands.
        final lyricPosition = (positionMilliseconds ?? position * 1000) -
            (positionMilliseconds == null ? 0 : 250);
        final active = max(
            0,
            data.lines.lastIndexWhere(
                (line) => line.at.inMilliseconds <= lyricPosition));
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
  // Playback determines this offset. Saving it would overwrite the enclosing
  // player's position because both scrollables inherit its PageStorageKey.
  final _controller = ScrollController(keepScrollOffset: false);
  late List<GlobalKey> _lineKeys;

  @override
  void initState() {
    super.initState();
    _lineKeys = List.generate(widget.lines.length, (_) => GlobalKey());
    _centerActiveLine(0);
  }

  @override
  void didUpdateWidget(covariant _SyncedLyricsList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lines != widget.lines) {
      _lineKeys = List.generate(widget.lines.length, (_) => GlobalKey());
      _centerActiveLine(0);
    } else if (oldWidget.active != widget.active) {
      final skipped = (oldWidget.active - widget.active).abs() > 2;
      _centerActiveLine(skipped ? 140 : 420);
    }
  }

  void _centerActiveLine(int milliseconds) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients) return;
      final line = _lineKeys[widget.active].currentContext?.findRenderObject();
      if (line == null || !line.attached) return;
      // Center within lyrics only. Scrollable.ensureVisible walks ancestor views.
      _controller.position.ensureVisible(line,
          alignment: .5,
          duration: motionDuration(context, milliseconds),
          curve: Curves.easeInOutCubicEmphasized);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
      controller: _controller,
      primary: false,
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
      child: Column(children: [
        for (var index = 0; index < widget.lines.length; index++)
          Builder(builder: (context) {
            final distance = (index - widget.active).abs();
            final focused = distance == 0;
            final opacity = focused ? 1.0 : (distance == 1 ? .62 : .34);
            final scale = focused ? 1.0 : (distance == 1 ? .84 : .78);
            final slideY =
                focused ? 0.0 : (index < widget.active ? -.045 : .045);
            final color = focused
                ? Theme.of(context).colorScheme.onSurface
                : Theme.of(context).colorScheme.onSurfaceVariant;
            return Padding(
                key: _lineKeys[index],
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: AnimatedSlide(
                    offset: Offset(0, slideY),
                    duration: motionDuration(context, 440),
                    curve: Curves.easeInOutCubicEmphasized,
                    child: AnimatedScale(
                        scale: scale,
                        alignment: Alignment.center,
                        duration: motionDuration(context, 440),
                        curve: Curves.easeInOutCubicEmphasized,
                        child: AnimatedOpacity(
                            opacity: opacity,
                            duration: motionDuration(context, 360),
                            curve: Curves.easeOutCubic,
                            child: Center(
                                child: AnimatedDefaultTextStyle(
                                    duration: motionDuration(context, 440),
                                    curve: Curves.easeInOutCubicEmphasized,
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge!
                                        .copyWith(
                                            fontSize: 25,
                                            fontWeight: focused
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: color,
                                            height: 1.18),
                                    child: Text(widget.lines[index].text)))))));
          })
      ]));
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
            SliderTheme(
                data: SliderTheme.of(context).copyWith(
                    showValueIndicator: motionDuration(context) == Duration.zero
                        ? ShowValueIndicator.never
                        : ShowValueIndicator.always),
                child: Slider(
                    label:
                        fmt((_scrubPosition ?? s.position.toDouble()).round()),
                    semanticFormatterCallback: (v) =>
                        '${fmt(v.round())} of ${fmt(s.duration)}',
                    value: (_scrubPosition ?? s.position.toDouble())
                        .clamp(0, s.duration.toDouble()),
                    max: s.duration.toDouble(),
                    onChanged: s.busy
                        ? null
                        : (v) => setState(() => _scrubPosition = v),
                    onChangeStart: (v) => setState(() => _scrubPosition = v),
                    onChangeEnd: (v) {
                      s.seek(v.round());
                      setState(() => _scrubPosition = null);
                    })),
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
                          dimension: 36,
                          child: Center(
                              child: SizedBox.square(
                                  dimension: 22,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onPrimary))))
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
