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

  /// Full-screen lyrics opened from "Lyrics timing": the bar starts open.
  /// Read once by the panel, so the next song still starts closed.
  bool _timingOnOpen = false;
  MusicSession get s => widget.s;

  void _openLyrics({bool timing = false}) {
    setState(() {
      _lyricsMode = true;
      _timingOnOpen = timing;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _timingOnOpen = false);
  }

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
    setState(() {
      _loaded = _lyrics.forSong(s.current);
    });
  }

  @override
  void dispose() {
    _trackSubscription.cancel();
    super.dispose();
  }

  void _showPlayerOptions() => showAdaptiveSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
          child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
                leading: PhosphorAssetIcon.fromMaterialIcon(Icons.queue_music),
                title: const Text('Queue'),
                onTap: () {
                  Navigator.pop(sheet);
                  openScreen(context, QueuePage(s: s));
                }),
            SessionView(
                session: s,
                aspects: const [SessionAspect.queue],
                builder: (context) => Column(mainAxisSize: MainAxisSize.min, children: [
                      SwitchListTile(
                          secondary: PhosphorAssetIcon.fromMaterialIcon(Icons.all_inclusive),
                          title: const Text('Autoplay similar music'),
                          subtitle: Text(s.repeatMode == QueueRepeat.off
                              ? 'Keeps playing when your queue ends'
                              : 'Paused while repeat is on'),
                          value: s.playback.state.autoplay,
                          onChanged: s.setAutoplay),
                      ListTile(
                          leading: PhosphorAssetIcon.fromMaterialIcon(
                              s.repeatMode == QueueRepeat.one ? Icons.repeat_one : Icons.repeat),
                          title: const Text('Repeat'),
                          trailing: Text(switch (s.repeatMode) {
                            QueueRepeat.off => 'Off',
                            QueueRepeat.all => 'Queue',
                            QueueRepeat.one => 'Track',
                          }),
                          onTap: s.cycleRepeat),
                      ListTile(
                          leading: PhosphorAssetIcon.fromMaterialIcon(Icons.bedtime_outlined),
                          title: const Text('Sleep timer'),
                          trailing: Text(sleepTimerLabel(s.sleepTimer.state) ?? 'Off'),
                          onTap: () {
                            Navigator.pop(sheet);
                            showSleepTimerSheet(context, s);
                          }),
                    ])),
            ListTile(
                leading: const PhosphorAssetIcon(name: 'radio'),
                title: const Text('Start radio from this song'),
                onTap: () {
                  Navigator.pop(sheet);
                  s.startRadio(s.current);
                }),
            if (Features.current.showsEqualizer)
              ListTile(
                leading: PhosphorAssetIcon.fromMaterialIcon(Icons.tune),
                title: const Text('Equalizer'),
                onTap: () {
                  Navigator.pop(sheet);
                  openScreen(context, EqualizerPage(s: s));
                }),
            if (s.providerChain != null && s.current.isStream)
              ListTile(
                  leading: const PhosphorAssetIcon(name: 'arrow-clockwise'),
                  title: const Text('Try another source'),
                  subtitle: s.playback.activeSource == null
                      ? null
                      : Text(describeStream(s.playback.activeSource!)),
                  onTap: () {
                    Navigator.pop(sheet);
                    showSourcePicker(context, s, s.current);
                  }),
            ListTile(
                leading: PhosphorAssetIcon.fromMaterialIcon(Icons.lyrics_outlined),
                title: Text(_lyricsMode ? 'Show player' : 'Full-screen lyrics'),
                onTap: () {
                  Navigator.pop(sheet);
                  if (_lyricsMode) {
                    setState(() => _lyricsMode = false);
                  } else {
                    _openLyrics();
                  }
                }),
            ListTile(
                key: const ValueKey('player-option-lyrics-timing'),
                leading: const PhosphorAssetIcon(name: 'clock'),
                title: const Text('Lyrics timing'),
                subtitle: Text(s.lyricsOffset == 0
                    ? 'Lyrics early or late? Fix this song'
                    : describeLyricsOffset(s.lyricsOffset)),
                onTap: () {
                  Navigator.pop(sheet);
                  _openLyrics(timing: true);
                }),
            if (Features.current.has(Feature.downloads))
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
                                ? '${switch (s.downloads.state.stages[song.id]) { 'converting' => 'Converting to MP3', 'saving' => 'Saving', _ => 'Downloading' }} · ${(progress * 100).round()}%'
                                : 'Download'),
                        subtitle: progress != null
                            ? const Text('Tap to cancel download')
                            : s.downloads.state.errors[song.id] != null
                                ? Text(s.downloads.state.errors[song.id]!)
                                : null,
                        onTap: downloaded ? null : () => s.download(song));
                  }),
            ListTile(
                leading: PhosphorAssetIcon.fromMaterialIcon(Icons.more_horiz),
                title: const Text('Track actions'),
                onTap: () {
                  Navigator.pop(sheet);
                  showTrackActions(context, s, s.current);
                }),
          ]))));

  @override
  Widget build(BuildContext context) =>
      TvLayout.of(context) ? tvBody(context) : _phoneBody(context);

  Widget _phoneBody(BuildContext context) => SessionView(
      session: s,
      aspects: const [
        SessionAspect.track,
        SessionAspect.preferences,
        SessionAspect.library
      ],
      builder: (context) {
        return _PlayerDragDismiss(
            child: Scaffold(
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
                        // Pulling down from the top drags the player away.
                        physics: _PlayerDragDismiss.physicsOf(context),
                        slivers: [
                          SliverAppBar(
                              expandedHeight: expandedHeight,
                              pinned: true,
                              leading: IconButton(
                                  tooltip: 'Close player',
                                  onPressed: () =>
                                      Navigator.of(context).maybePop(),
                                  icon: PhosphorAssetIcon(
                                      name: 'caret-down',
                                      color: context.studio.foreground)),
                              title: Text(
                                  _compact
                                      ? 'Playing from ${s.playback.state.source?.label ?? 'your music'}'
                                      : 'Now Playing',
                                  style: _compact
                                      ? Theme.of(context).textTheme.bodySmall
                                      : null),
                              centerTitle: true,
                              backgroundColor: Colors.transparent,
                              surfaceTintColor: Colors.transparent,
                              forceMaterialTransparency: true,
                              elevation: 0,
                              scrolledUnderElevation: 0,
                              systemOverlayStyle: studioOverlayStyle(context),
                              flexibleSpace: const _PlayerDismissSwipe(
                                  child: SizedBox.expand()),
                              actions: [
                                IconButton(
                                    tooltip:
                                        s.liked ? 'Unlike track' : 'Like track',
                                    onPressed: () => s.like(s.current),
                                    isSelected: s.liked,
                                    icon: PhosphorAssetIcon(
                                        name: s.liked ? 'heart-fill' : 'heart',
                                        color: context.studio.foreground)),
                                IconButton(
                                    tooltip: 'Player options',
                                    onPressed: _showPlayerOptions,
                                    icon: PhosphorAssetIcon(
                                        name: 'dots-three',
                                        color: context.studio.foreground)),
                              ]),
                          if (_lyricsMode) ...[
                            SliverFillRemaining(
                                hasScrollBody: true,
                                child: SessionView(
                                    session: s,
                                    aspects: const [SessionAspect.progress],
                                    builder: (context) => LyricsPanel(
                    s: s,
                                        key: ValueKey(s.current.id),
                                        openTiming: _timingOnOpen,
                                        lyrics: _loaded,
                                        position: s.position,
                                        positionMilliseconds:
                                            s.positionMilliseconds))),
                          ] else if (Features.current
                                  .has(Feature.desktopPlayer) &&
                              MediaQuery.sizeOf(context).width >= 1000)
                            // A wide window centres the cover, lyrics and
                            // queue in the space under the header.
                            SliverLayoutBuilder(
                                builder: (context, constraints) =>
                                    SliverToBoxAdapter(
                                        child: ConstrainedBox(
                                            constraints: BoxConstraints(
                                                minHeight: max(
                                                    0,
                                                    constraints
                                                            .viewportMainAxisExtent -
                                                        constraints
                                                            .precedingScrollExtent)),
                                            child: Center(
                                                child: _CoverPlayerContent(
                                                    s: s,
                                                    onOpenLyrics: _openLyrics,
                                                    lyrics: _loaded,
                                                    artworkTag: widget
                                                        .artworkTag)))))
                          else
                            SliverToBoxAdapter(
                                child: _CoverPlayerContent(
                                    s: s,
                                    onOpenLyrics: _openLyrics,
                                    lyrics: _loaded,
                                    artworkTag: widget.artworkTag)),
                        ]);
                  }))
            ])));
      });
}

/// Swipe down on the player header: the player follows the finger and
/// closes past the threshold, like the rest of the screen.
class _PlayerDismissSwipe extends StatelessWidget {
  const _PlayerDismissSwipe({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dismiss = _PlayerDragDismiss.of(context);
    if (dismiss == null) return child;
    return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onVerticalDragUpdate: (details) => dismiss.drag(details.delta.dy),
        onVerticalDragEnd: (details) =>
            dismiss.release(details.primaryVelocity ?? 0),
        onVerticalDragCancel: () => dismiss.release(0),
        child: child);
  }
}

/// Drag the player down to close it, like going back. While the page is
/// scrolled to the top, a downward drag anywhere moves the whole player
/// with the finger (the screen underneath shows through); letting go past
/// [_threshold] or with a downward fling closes it, otherwise it springs
/// back. A mouse never drags the player away: it has the close button and
/// Esc.
class _PlayerDragDismiss extends StatefulWidget {
  const _PlayerDragDismiss({required this.child});
  final Widget child;

  /// Distance that closes the player when released slowly.
  static const _threshold = 120.0;

  /// Downward fling speed that closes the player from any distance.
  static const _flingVelocity = 700.0;

  static _PlayerDragDismissState? of(BuildContext context) =>
      context.findAncestorStateOfType<_PlayerDragDismissState>();

  /// Scroll physics that hand a pull past the top to the dismiss drag.
  static ScrollPhysics? physicsOf(BuildContext context) {
    final state = of(context);
    return state == null ? null : _DismissScrollPhysics(state);
  }

  @override
  State<_PlayerDragDismiss> createState() => _PlayerDragDismissState();
}

class _PlayerDragDismissState extends State<_PlayerDragDismiss>
    with SingleTickerProviderStateMixin {
  late final AnimationController _settle = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: StudioMotion.navigation));
  final ValueNotifier<double> _offset = ValueNotifier(0);
  Animation<double>? _back;
  bool _closing = false;

  bool get enabled =>
      !(Features.current.has(Feature.desktopPlayer) &&
          InputModality.pointerFirst);

  /// How far the player sits below its resting place.
  double get offset => _offset.value;

  @override
  void initState() {
    super.initState();
    _settle.addListener(() {
      final back = _back;
      if (back != null) _offset.value = back.value;
    });
  }

  @override
  void dispose() {
    _settle.dispose();
    _offset.dispose();
    super.dispose();
  }

  /// Moves the player by [dy] (positive is down); returns the part of [dy]
  /// it took.
  double drag(double dy) {
    if (!enabled || _closing) return 0;
    _settle.stop();
    _back = null;
    final next = max(0.0, _offset.value + dy);
    final used = next - _offset.value;
    _offset.value = next;
    return used;
  }

  /// The finger lifted with [velocity] (positive is down).
  void release(double velocity) {
    if (_closing || _offset.value <= 0) return;
    if (_offset.value >= _PlayerDragDismiss._threshold ||
        velocity >= _PlayerDragDismiss._flingVelocity) {
      _closing = true;
      // The route's own slide carries the player on down from here.
      Navigator.of(context).maybePop().then((popped) {
        if (!popped && mounted) {
          _closing = false;
          _springBack();
        }
      });
      return;
    }
    _springBack();
  }

  void _springBack() {
    _back = Tween<double>(begin: _offset.value, end: 0).animate(
        CurvedAnimation(parent: _settle, curve: StudioMotion.enter));
    _settle
      ..duration = motionDuration(context, StudioMotion.navigation)
      ..forward(from: 0);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
      valueListenable: _offset,
      // The route is see-through on a phone so the page underneath shows
      // during a drag; at rest the player stays fully opaque.
      child: ColoredBox(
          color: Theme.of(context).colorScheme.surface, child: widget.child),
      // One tree at rest and in a drag: swapping wrappers would rebuild
      // the player and cancel the drag.
      builder: (context, offset, child) => Transform.translate(
          offset: Offset(0, offset),
          // The lifted player reads as a sheet: its top corners round.
          child: ClipRRect(
              clipBehavior: offset > 0 ? Clip.antiAlias : Clip.none,
              borderRadius: BorderRadius.vertical(
                  top: Radius.circular(min(Radii.sheet, offset / 4))),
              child: child)));
}

/// Hands drags past the top of the player's scroll view to the dismiss
/// drag, and keeps the content still while the player is pulled down.
class _DismissScrollPhysics extends ScrollPhysics {
  const _DismissScrollPhysics(this.dismiss, {super.parent});
  final _PlayerDragDismissState dismiss;

  @override
  _DismissScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _DismissScrollPhysics(dismiss, parent: buildParent(ancestor));

  // The player always takes a drag, even when it fits without scrolling.
  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) => dismiss.enabled;

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    // offset > 0 is the finger moving down.
    final atTop = position.pixels <= position.minScrollExtent;
    if (dismiss.offset > 0 || (atTop && offset > 0)) {
      final used = dismiss.drag(offset);
      final rest = offset - used;
      // While pulled down, the content stays put.
      if (dismiss.offset > 0 || rest == 0) return 0;
      return super.applyPhysicsToUserOffset(position, rest);
    }
    return super.applyPhysicsToUserOffset(position, offset);
  }

  @override
  Simulation? createBallisticSimulation(
      ScrollMetrics position, double velocity) {
    if (dismiss.offset > 0) {
      // Scroll velocity is positive when content moves up: the finger
      // moved down when it is negative.
      dismiss.release(-velocity);
      return null;
    }
    return super.createBallisticSimulation(position, velocity);
  }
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
        : !song.hasBundledArtwork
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
      return MotionSwitcher(
          duration: StudioMotion.player, slide: widget.slide, child: child);
    }
    return AnimatedSwitcher(
        duration: motionDuration(context, StudioMotion.player),
        layoutBuilder: (current, previous) =>
            Stack(fit: StackFit.expand, children: [
              ...previous,
              if (current != null) current,
            ]),
        switchInCurve: StudioMotion.enter,
        child: child);
  }
}

class _CoverPlayerContent extends StatelessWidget {
  const _CoverPlayerContent(
      {required this.s,
      required this.lyrics,
      this.artworkTag,
      this.onOpenLyrics});
  final MusicSession s;
  final Future<TrackLyrics?> lyrics;
  final Object? artworkTag;

  /// Opens full-screen lyrics, where the timing control is.
  final VoidCallback? onOpenLyrics;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    // A wide window puts the cover and controls beside the lyrics and queue.
    final wide =
        Features.current.has(Feature.desktopPlayer) && screen.width >= 1000;
    final width = min(screen.width - 48, wide ? (_compact ? 1280.0 : 1100.0) : 760.0);
    // DESKTOP_COMPACT §5.7: the cover column is as wide as the cover and
    // sits in the middle of the height; the tabs fill the height beside it.
    const wideVertical = Space.s32;
    final wideBody =
        max(420.0, screen.height - kToolbarHeight - wideVertical * 2);
    final artSize = wide
        ? (_compact
            ? min(480.0, wideBody - 300).clamp(240.0, 480.0).toDouble()
            : min(width * .4, 340.0))
        // The cover leads, but leaves the title, seek and transport on the
        // first screen of a phone.
        : min(min(width * .68, screen.height * .3), 280.0)
            .clamp(160.0, 280.0)
            .toDouble();
    final theme = Theme.of(context);
    final art = Center(
        child: Semantics(
            button: true,
            label: 'Open album ${s.current.album}',
            child: Tooltip(
                message: 'View album',
                child: InkWell(
                    customBorder: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(artworkCornerRadius)),
                    onTap: () => openAlbum(context, s, s.current),
                    child: _artworkHero(
                        context,
                        artworkTag,
                        ClipRRect(
                            borderRadius:
                                BorderRadius.circular(artworkCornerRadius),
                            child: SizedBox.square(
                                dimension: artSize,
                                child: _PlayerCoverImage(
                                    song: s.current,
                                    slide: s.playback.state.trackSlide *
                                        .18))))))));
    final titles = [
      MotionSwitcher(
          duration: StudioMotion.state,
          child: Text(s.current.title,
              key: ValueKey(s.current.id),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: _compact
                  ? theme.textTheme.headlineMedium?.copyWith(fontSize: 24)
                  : theme.textTheme.displaySmall)),
      const SizedBox(height: Space.s4),
      Center(
          child: _PlayerArtistLink(
              session: s,
              song: s.current,
              style: theme.textTheme.bodyLarge,
              centered: true)),
    ];
    final lyricsPreview = SizedBox(
        height: wide ? 380 : 150,
        child:
            _PlayerLyricsPreview(
                s: s,
                lyrics: lyrics,
                trackId: s.current.id,
                onOpen: onOpenLyrics));
    final Widget controls = s.playbackError
        ? StatePanel(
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
        : Column(mainAxisSize: MainAxisSize.min, children: [
            PlaybackControls(key: ValueKey(s.current.id), s: s),
            if (s.sourceNote.isNotEmpty) ...[
              const SizedBox(height: Space.s8),
              // Read out as it changes: the song is still coming.
              Semantics(
                  liveRegion: true,
                  child: Text(s.sourceNote,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant))),
            ],
            const SizedBox(height: Space.s4),
            _PlayerSecondaryRow(s: s, onOpenLyrics: onOpenLyrics),
          ]);
    if (wide && _compact) {
      final column = max(artSize, 380.0);
      final wideControls = s.playbackError
          ? controls
          : Column(mainAxisSize: MainAxisSize.min, children: [
              PlaybackControls(key: ValueKey(s.current.id), s: s),
              if (s.sourceNote.isNotEmpty) ...[
                const SizedBox(height: Space.s8),
                Semantics(
                    liveRegion: true,
                    child: Text(s.sourceNote,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant))),
              ],
              const SizedBox(height: Space.s4),
              // Lyrics and the queue are tabs beside it.
              _PlayerSecondaryRow(s: s, panels: false),
            ]);
      return Center(
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1280),
              child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: Space.s48, vertical: wideVertical),
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                            width: column,
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  art,
                                  const SizedBox(height: Space.s24),
                                  ...titles,
                                  const SizedBox(height: Space.s16),
                                  wideControls,
                                ])),
                        const SizedBox(width: Space.s64),
                        Flexible(
                            child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 640),
                                child: SizedBox(
                                    // A tall window centres both columns
                                    // instead of pinning the tabs to the top.
                                    height: min(wideBody, 880.0),
                                    child: _PlayerTabs(
                                        s: s, lyrics: lyrics)))),
                      ]))));
    }
    return Center(
        child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: wide ? 1100 : 760),
            child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                  art,
                                  const SizedBox(height: 22),
                                  ...titles,
                                  const SizedBox(height: 24),
                                  controls,
                                ])),
                            const SizedBox(width: 40),
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                  lyricsPreview,
                                  const SizedBox(height: 24),
                                  _UpNextPreview(s: s),
                                ])),
                          ])
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                            // The cover flies in as a Hero; the rest rises
                            // in behind it as the player slides up.
                            art,
                            ...revealed([
                              const SizedBox(height: 22),
                              ...titles,
                              const SizedBox(height: 12),
                              lyricsPreview,
                              const SizedBox(height: 12),
                              controls,
                              const SizedBox(height: 24),
                              _UpNextPreview(s: s),
                            ]),
                          ]))));
  }
}

class _PlayerLyricsPreview extends StatelessWidget {
  const _PlayerLyricsPreview(
      {required this.s,
      required this.lyrics,
      required this.trackId,
      this.onOpen});
  final MusicSession s;
  final Future<TrackLyrics?> lyrics;
  final String trackId;

  /// Tapping the preview opens full-screen lyrics.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final open = onOpen;
    final preview = _preview(context);
    if (open == null) return preview;
    return Semantics(
        button: true,
        label: 'Open lyrics',
        child: Material(
            color: Colors.transparent,
            child: InkWell(
                key: const ValueKey('player-lyrics-preview'),
                borderRadius: BorderRadius.circular(Radii.card),
                onTap: open,
                child: preview)));
  }

  Widget _preview(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.progress],
      builder: (context) => FutureBuilder<TrackLyrics?>(
          key: ValueKey(trackId),
          future: lyrics,
          builder: (context, snapshot) {
            final data = snapshot.data;
            if (data == null || data.lines.isEmpty) {
              return Center(
                  child: Text(
                      snapshot.connectionState == ConnectionState.waiting
                          ? ' '
                          : 'Lyrics aren’t available',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant)));
            }
            final active = data.synced
                ? activeLyricLine(data.lines, s.positionMilliseconds,
                    offsetMs: s.lyricsOffset)
                : 0;
            final first = max(0, min(active - 1, data.lines.length - 3));
            return Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var offset = 0;
                      offset < 3 && first + offset < data.lines.length;
                      offset++)
                    SizedBox(
                        height: 50,
                        child: Center(
                            child: AnimatedSwitcher(
                                duration: motionDuration(context, StudioMotion.player),
                                switchInCurve: StudioMotion.enter,
                                switchOutCurve: StudioMotion.exit,
                                transitionBuilder: (child, animation) =>
                                    FadeTransition(
                                        opacity: animation,
                                        child: SlideTransition(
                                            position: Tween<Offset>(
                                                    begin: const Offset(0, .2),
                                                    end: Offset.zero)
                                                .animate(animation),
                                            child: child)),
                                child: Text(data.lines[first + offset].text,
                                    key: ValueKey(first + offset),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyLarge
                                        ?.copyWith(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface
                                                .withValues(
                                                    alpha: first + offset == active
                                                        ? 1
                                                        : .36),
                                            fontWeight: first + offset == active
                                                ? FontWeight.w600
                                                : FontWeight.w400))))),
                ]);
          }));
}

class _PlayerArtistLink extends StatelessWidget {
  const _PlayerArtistLink(
      {required this.session,
      required this.song,
      required this.style,
      this.centered = false});
  final MusicSession session;
  final Song song;
  final TextStyle? style;
  final bool centered;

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
                  alignment: centered
                      ? Alignment.center
                      : AlignmentDirectional.centerStart,
                  child: Text(song.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: centered ? TextAlign.center : TextAlign.start,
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
            return Material(
                color: context.studio.surfaceElevated,
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      LinearProgressIndicator(
                          value: s.busy
                              ? null
                              : (s.position / s.duration).clamp(0, 1),
                          minHeight: 2),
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
                            icon: const PhosphorAssetIcon(name: 'skip-back')),
                        IconButton.filled(
                            tooltip: s.playing ? 'Pause' : 'Play',
                            onPressed: s.busy ? null : s.toggle,
                            icon: TransportIcon(playing: s.playing)),
                        IconButton(
                            tooltip: 'Next',
                            onPressed: () => s.next(),
                            icon: const PhosphorAssetIcon(name: 'skip-forward')),
                      ]),
                    ])));
          }));
}

class LyricsPanel extends StatefulWidget {
  const LyricsPanel(
      {super.key,
      required this.lyrics,
      required this.position,
      this.positionMilliseconds,
      this.s,
      this.openTiming = false,
      this.centered = false});
  final Future<TrackLyrics?> lyrics;
  final int position;
  final int? positionMilliseconds;

  /// Unsynced lyrics centred like synced ones, with room for the column's
  /// fading edges (the wide player).
  final bool centered;

  /// Opens the timing bar as soon as synced lyrics arrive.
  final bool openTiming;

  /// With a session, synced lyrics follow its lyric offset and offer the
  /// timing bar (docs/LYRICS.md).
  final MusicSession? s;

  @override
  State<LyricsPanel> createState() => _LyricsPanelState();
}

class _LyricsPanelState extends State<LyricsPanel> {
  /// The version the timing bar is open for. Another song closes it, and
  /// that song starts from its own offset (in sync unless it was shifted).
  String? _timingKey;
  late bool _openWhenSynced = widget.openTiming;

  @override
  Widget build(BuildContext context) => FutureBuilder<TrackLyrics?>(
      future: widget.lyrics,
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
                    PhosphorAssetIcon.fromMaterialIcon(Icons.lyrics_outlined,
                        size: 34,
                        color: context.studio.foregroundMuted),
                    const SizedBox(height: 12),
                    Text(
                        snapshot.hasError
                            ? 'Lyrics could not be loaded'
                            : 'Lyrics aren’t available for this track',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    Text(
                        'Lyrics appear here when a match is available.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall),
                  ])));
        }
        if (!data.synced) {
          final centered = widget.centered;
          final text = Text(data.lines.map((line) => line.text).join('\n'),
              textAlign: centered ? TextAlign.center : TextAlign.start,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(height: 1.9));
          return SingleChildScrollView(
              key: const PageStorageKey('plain-lyrics'),
              primary: false,
              padding: centered
                  ? const EdgeInsets.fromLTRB(
                      Space.s24, Space.s32, Space.s24, Space.s64)
                  : const EdgeInsets.fromLTRB(24, 8, 24, 40),
              child: _selectableLyrics(centered
                  ? SizedBox(width: double.infinity, child: text)
                  : text));
        }
        // Whole seconds already trail the audio, so they skip the lead.
        final positionMs = widget.positionMilliseconds ??
            widget.position * 1000 + lyricsLeadMilliseconds;
        final s = widget.s;
        if (s == null || !s.hasCurrent) {
          return _SyncedLyricsList(
              lines: data.lines,
              active: activeLyricLine(data.lines, positionMs));
        }
        return BlocBuilder<LyricsTimingViewModel, LyricsTimingState>(
            bloc: s.lyricsTiming,
            builder: (context, timing) {
              final key = s.lyricsTimingKey(s.current);
              final offset = timing.offsetFor(key);
              if (_openWhenSynced) {
                _openWhenSynced = false;
                _timingKey = key;
              }
              final open = _timingKey == key;
              return Column(children: [
                if (open)
                  LyricsTimingBar(
                      key: const ValueKey('lyrics-timing-bar'),
                      s: s,
                      timingKey: key,
                      onDone: () => setState(() => _timingKey = null))
                else
                  Padding(
                      padding: const EdgeInsets.fromLTRB(
                          Space.s16, Space.s4, Space.s16, Space.s8),
                      child: Align(
                          child: FilledButton.tonalIcon(
                              key: const ValueKey('lyrics-timing'),
                              // The label wraps in the narrow desktop panel:
                              // keep the same space above, below and beside it.
                              style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: Space.s16,
                                      vertical: Space.s8)),
                              onPressed: () =>
                                  setState(() => _timingKey = key),
                              icon: const PhosphorAssetIcon(
                                  name: 'clock', size: 18),
                              label: Text(
                                  offset == 0
                                      ? 'Lyrics early or late? Adjust timing'
                                      : describeLyricsOffset(offset),
                                  textWidthBasis:
                                      TextWidthBasis.longestLine)))),
                Expanded(
                    child: _SyncedLyricsList(
                        lines: data.lines,
                        active: activeLyricLine(data.lines, positionMs,
                            offsetMs: offset),
                        onTapLine: open
                            ? (index) => s.lyricsTiming.syncTo(key,
                                data.lines[index].at, s.positionMilliseconds)
                            : null)),
              ]);
            });
      });
}

/// Shifts the playing song's lyrics, and only that song's: nudges, reset,
/// and tap-to-sync while it is open (docs/LYRICS.md).
class LyricsTimingBar extends StatelessWidget {
  const LyricsTimingBar(
      {super.key, required this.s, required this.timingKey, this.onDone});
  final MusicSession s;
  final String timingKey;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return BlocBuilder<LyricsTimingViewModel, LyricsTimingState>(
        bloc: s.lyricsTiming,
        builder: (context, timing) {
          final own = timing.offsetFor(timingKey);
          return Padding(
              padding: const EdgeInsets.fromLTRB(
                  Space.s16, Space.s8, Space.s16, Space.s12),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  Expanded(
                      child: Semantics(
                          liveRegion: true,
                          child: Text(describeLyricsOffset(own),
                              key: const ValueKey('lyrics-timing-value'),
                              style: theme.textTheme.titleSmall))),
                  if (own != 0)
                    TextButton(
                        onPressed: () => s.lyricsTiming.reset(timingKey),
                        child: const Text('Reset')),
                  if (onDone != null)
                    TextButton(onPressed: onDone, child: const Text('Done')),
                ]),
                const SizedBox(height: Space.s8),
                LyricsNudgeRow(
                    onNudge: (step) => s.lyricsTiming.nudge(timingKey, step)),
                const SizedBox(height: Space.s8),
                Text('Tap the line you hear to sync it. Only this song '
                    'changes.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(color: muted)),
              ]));
        });
  }
}

Widget _selectableLyrics(Widget child) =>
    Features.current.has(Feature.desktopInput)
        ? SelectionArea(child: child)
        : child;

class _SyncedLyricsList extends StatefulWidget {
  const _SyncedLyricsList(
      {required this.lines, required this.active, this.onTapLine});
  final List<LyricLine> lines;
  final int active;

  /// While the timing bar is open: the listener hears this line now.
  final void Function(int index)? onTapLine;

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
          curve: StudioMotion.standard);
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
      child: _selectableLyrics(Column(children: [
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
            return _tapLine(index, Padding(
                key: _lineKeys[index],
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: AnimatedSlide(
                    offset: Offset(0, slideY),
                    duration: motionDuration(context, StudioMotion.player),
                    curve: StudioMotion.standard,
                    child: AnimatedScale(
                        scale: scale,
                        alignment: Alignment.center,
                        duration: motionDuration(context, StudioMotion.player),
                        curve: StudioMotion.standard,
                        child: AnimatedOpacity(
                            opacity: opacity,
                            duration: motionDuration(context, StudioMotion.player),
                            curve: StudioMotion.enter,
                            child: Center(
                                child: AnimatedDefaultTextStyle(
                                    duration: motionDuration(context, StudioMotion.player),
                                    curve: StudioMotion.standard,
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineMedium!
                                        .copyWith(
                                            fontSize: 24,
                                            fontWeight: focused
                                                ? FontWeight.w700
                                                : FontWeight.w600,
                                            color: color,
                                            height: 32 / 24),
                                    child: Text(widget.lines[index].text))))))));
          })
      ])));

  /// In timing mode a line is a button: "I hear this one now".
  Widget _tapLine(int index, Widget line) {
    final onTap = widget.onTapLine;
    if (onTap == null) return line;
    return Semantics(
        button: true,
        onTapHint: 'Sync the lyrics to this line',
        child: InkWell(
            key: ValueKey('lyrics-line-$index'),
            borderRadius: BorderRadius.circular(Radii.control),
            onTap: () => onTap(index),
            child: line));
  }
}

class PlaybackControls extends StatefulWidget {
  const PlaybackControls({super.key, required this.s});
  final MusicSession s;
  @override
  State<PlaybackControls> createState() => _PlaybackControlsState();
}

class _PlaybackControlsState extends State<PlaybackControls> {
  double? _scrubPosition;
  double? _hoverX;
  MusicSession get s => widget.s;
  String fmt(int v) => '${v ~/ 60}:${(v % 60).toString().padLeft(2, '0')}';

  /// A tooltip with its shortcut where the desktop player is on.
  String _hint(String text, String shortcut) =>
      Features.current.has(Feature.desktopPlayer) ? '$text (${shortcutLabel(shortcut)})'
          : text;

  Widget _scrubBar(double width, bool canScrub, Widget bar) =>
      Features.current.has(Feature.desktopPlayer)
          ? _desktopScrub(bar, width, canScrub)
          : bar;

  void _seekBySeconds(int seconds) =>
      s.seek((s.position + seconds).clamp(0, s.duration));

  /// The scrub bar for a mouse and keyboard: a time under the pointer, the
  /// wheel and the arrow keys.
  Widget _desktopScrub(Widget bar, double width, bool canScrub) {
    final duration = s.duration;
    return Focus(
        onKeyEvent: (node, event) {
          if (!canScrub || event is KeyUpEvent) return KeyEventResult.ignored;
          final key = event.logicalKey;
          if (key == LogicalKeyboardKey.arrowRight) {
            _seekBySeconds(5);
          } else if (key == LogicalKeyboardKey.arrowLeft) {
            _seekBySeconds(-5);
          } else if (key == LogicalKeyboardKey.home) {
            s.seek(0);
          } else if (key == LogicalKeyboardKey.end) {
            s.seek(max(0, duration - 1));
          } else {
            return KeyEventResult.ignored;
          }
          return KeyEventResult.handled;
        },
        child: Builder(builder: (context) {
          final ring = Focus.of(context).hasFocus &&
              InputModality.instance.keyboard;
          return MouseRegion(
              cursor:
                  canScrub ? SystemMouseCursors.click : MouseCursor.defer,
              onHover: (event) => setState(() => _hoverX = event.localPosition.dx),
              onExit: (_) => setState(() => _hoverX = null),
              child: Listener(
                  onPointerSignal: (event) {
                    if (!canScrub ||
                        event is! PointerScrollEvent ||
                        event.scrollDelta.dy == 0) {
                      return;
                    }
                    GestureBinding.instance.pointerSignalResolver.register(
                        event,
                        (e) => _seekBySeconds(
                            (e as PointerScrollEvent).scrollDelta.dy < 0
                                ? 5
                                : -5));
                  },
                  child: Stack(clipBehavior: Clip.none, children: [
                    DecoratedBox(
                        decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                width: 2,
                                color: ring
                                    ? context.studio.foreground
                                    : Colors.transparent)),
                        child: bar),
                    if (_hoverX != null && canScrub && width > 0)
                      Positioned(
                          left: (_hoverX! - 22).clamp(0.0, max(0.0, width - 44)),
                          top: -26,
                          child: IgnorePointer(
                              child: DecoratedBox(
                                  decoration: BoxDecoration(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(6)),
                                  child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 2),
                                      child: Text(
                                          fmt(((_hoverX! / width)
                                                      .clamp(0.0, 1.0) *
                                                  duration)
                                              .round()),
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall))))),
                  ])));
        }));
  }

  void _updateScrubPosition(double x, double width) {
    if (width <= 0) return;
    setState(() =>
        _scrubPosition = (x / width).clamp(0.0, 1.0) * s.duration.toDouble());
  }

  void _finishScrub() {
    final position = _scrubPosition;
    if (position == null) return;
    s.seek(position.round());
    setState(() => _scrubPosition = null);
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.progress],
      builder: (context) => Column(mainAxisSize: MainAxisSize.min, children: [
            Builder(builder: (context) {
              final theme = Theme.of(context);
              final duration = s.duration.toDouble();
              final position =
                  (_scrubPosition ?? s.position.toDouble()).clamp(0, duration);
              final progress = duration <= 0 ? 0.0 : position / duration;
              final canScrub = !s.busy && duration > 0;
              return LayoutBuilder(builder: (context, constraints) {
                void update(Offset offset) =>
                    _updateScrubPosition(offset.dx, constraints.maxWidth);
                return Semantics(
                    label: 'Track progress',
                    value: '${fmt(position.round())} of ${fmt(s.duration)}',
                    increasedValue:
                        '${fmt((position + 5).clamp(0, duration).round())} of ${fmt(s.duration)}',
                    decreasedValue:
                        '${fmt((position - 5).clamp(0, duration).round())} of ${fmt(s.duration)}',
                    slider: true,
                    onIncrease: canScrub
                        ? () => s.seek((s.position + 5).clamp(0, s.duration))
                        : null,
                    onDecrease: canScrub
                        ? () => s.seek((s.position - 5).clamp(0, s.duration))
                        : null,
                    child: _scrubBar(constraints.maxWidth, canScrub, GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: canScrub
                            ? (details) => update(details.localPosition)
                            : null,
                        onTapUp: canScrub ? (_) => _finishScrub() : null,
                        onTapCancel: () =>
                            setState(() => _scrubPosition = null),
                        onHorizontalDragStart: canScrub
                            ? (details) => update(details.localPosition)
                            : null,
                        onHorizontalDragUpdate: canScrub
                            ? (details) => update(details.localPosition)
                            : null,
                        onHorizontalDragEnd:
                            canScrub ? (_) => _finishScrub() : null,
                        onHorizontalDragCancel: () =>
                            setState(() => _scrubPosition = null),
                        child: SizedBox(
                            height: _compact ? 32 : 44,
                            width: double.infinity,
                            child: CustomPaint(
                                painter: _TrackWaveformPainter(
                                    trackId: s.current.id,
                                    progress: progress,
                                    playedColor: theme.colorScheme.primary,
                                    unplayedColor: theme.colorScheme.onSurface
                                        .withValues(alpha: .24)))))));
              });
            }),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(fmt((_scrubPosition ?? s.position.toDouble()).round()),
                  style: Theme.of(context).textTheme.labelSmall),
              Text(fmt(s.duration),
                  style: Theme.of(context).textTheme.labelSmall)
            ]),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              IconButton(
                  tooltip: _hint('Shuffle', 'Ctrl+S'),
                  isSelected: s.shuffle,
                  onPressed: () {
                    s.setShuffle(!s.shuffle);
                  },
                  icon: ToggleGlyph(name: 'shuffle', selected: s.shuffle)),
              IconButton(
                  tooltip: _hint('Previous', 'Ctrl+←'),
                  onPressed: () => s.next(-1),
                  icon: PhosphorAssetIcon(
                      name: 'skip-back', size: 28, color: context.studio.foreground)),
              IconButton.filled(
                  tooltip: s.busy
                      ? 'Loading'
                      : s.playing
                          ? _hint('Pause', 'Space')
                          : _hint('Play', 'Space'),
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
                  style: IconButton.styleFrom(
                      minimumSize: Size.square(_compact ? 48 : 72),
                      maximumSize: Size.square(_compact ? 48 : 72),
                      shape: const CircleBorder()),
                  iconSize: _compact ? 24 : 32),
              IconButton(
                  tooltip: _hint('Next', 'Ctrl+→'),
                  onPressed: () => s.next(),
                  icon: PhosphorAssetIcon(
                      name: 'skip-forward',
                      size: 28,
                      color: context.studio.foreground)),
              IconButton(
                  tooltip: _hint(switch (s.repeatMode) {
                    QueueRepeat.off => 'Repeat queue',
                    QueueRepeat.all => 'Repeat track',
                    QueueRepeat.one => 'Turn repeat off',
                  }, 'Ctrl+R'),
                  isSelected: s.repeatMode != QueueRepeat.off,
                  onPressed: s.cycleRepeat,
                  icon: ToggleGlyph(
                      name: s.repeatMode == QueueRepeat.one
                          ? 'repeat-once'
                          : 'repeat',
                      selected: s.repeatMode != QueueRepeat.off))
            ])
          ]));
}

class _TrackWaveformPainter extends CustomPainter {
  _TrackWaveformPainter(
      {required this.trackId,
      required this.progress,
      required this.playedColor,
      required this.unplayedColor})
      : amplitudes = _amplitudesFor(trackId);

  final String trackId;
  final double progress;
  final Color playedColor;
  final Color unplayedColor;
  final List<double> amplitudes;

  static final Map<String, List<double>> _waveformCache = {};

  static List<double> _amplitudesFor(String trackId) {
    final cached = _waveformCache.remove(trackId);
    if (cached != null) {
      _waveformCache[trackId] = cached;
      return cached;
    }

    var seed = 0x811c9dc5;
    for (final unit in trackId.codeUnits) {
      seed = ((seed ^ unit) * 0x01000193) & 0x7fffffff;
    }
    final phase = (seed % 628) / 100;
    final amplitudes = List<double>.generate(68, (index) {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      final noise = (seed & 0x7fffff) / 0x7fffff;
      final envelope =
          .22 + .78 * (.5 + .5 * sin(index / 67 * pi * 2.8 + phase));
      return (.12 + noise * .88) * envelope;
    }, growable: false);
    _waveformCache[trackId] = amplitudes;
    if (_waveformCache.length > 32) {
      _waveformCache.remove(_waveformCache.keys.first);
    }
    return amplitudes;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.height / 2;
    final horizontalInset = 4.0;
    final availableWidth = max(0.0, size.width - horizontalInset * 2);
    final spacing =
        amplitudes.length < 2 ? 0.0 : availableWidth / (amplitudes.length - 1);
    final playedUntil = progress.clamp(0.0, 1.0) * size.width;
    final maxHeight = size.height * .88;

    for (var index = 0; index < amplitudes.length; index++) {
      final x = horizontalInset + spacing * index;
      final barHeight = 3 + amplitudes[index] * (maxHeight - 3);
      final paint = Paint()
        ..color = x <= playedUntil ? playedColor : unplayedColor
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(x, center - barHeight / 2),
          Offset(x, center + barHeight / 2), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _TrackWaveformPainter oldDelegate) =>
      oldDelegate.trackId != trackId ||
      oldDelegate.progress != progress ||
      oldDelegate.playedColor != playedColor ||
      oldDelegate.unplayedColor != unplayedColor;
}

/// The next few songs under the player controls, with a link to the queue.
class _UpNextPreview extends StatelessWidget {
  const _UpNextPreview({required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.queue],
      builder: (context) {
        final sections = QueueSections.of(s.playback.state);
        final upcoming = sections.all;
        final loading = s.autoplay.state.loading;
        if (upcoming.isEmpty && !loading) return const SizedBox.shrink();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Expanded(child: SectionTitle('Up next')),
            TextButton(
                onPressed: () => openScreen(context, QueuePage(s: s)),
                child: Text(upcoming.length > 3
                    ? 'View queue (${upcoming.length})'
                    : 'View queue')),
          ]),
          for (final song in upcoming.take(3))
            QueueSongRow(
                key: ValueKey('next-${song.id}'),
                s: s,
                song: song,
                autoplay: s.playback.state.autoplayIds.contains(song.id)),
          if (upcoming.isEmpty && loading) const _QueueStatusRow.loading(),
        ]);
      });
}

/// The upcoming queue split the way it plays: songs the listener queued,
/// the rest of the list they played from, then autoplay.
class QueueSections {
  QueueSections._(this.queued, this.context, this.autoplay);
  factory QueueSections.of(PlaybackState state) {
    final index = state.queue.indexWhere((x) => x.id == state.current.id);
    final upcoming = index < 0 ? state.queue : state.queue.sublist(index + 1);
    return QueueSections._(
        [for (final song in upcoming) if (state.userQueued.contains(song.id)) song],
        [
          for (final song in upcoming)
            if (!state.userQueued.contains(song.id) &&
                !state.autoplayIds.contains(song.id))
              song
        ],
        [
          for (final song in upcoming)
            if (!state.userQueued.contains(song.id) &&
                state.autoplayIds.contains(song.id))
              song
        ]);
  }
  final List<Song> queued, context, autoplay;
  List<Song> get all => [...queued, ...context, ...autoplay];
}

/// A compact queue row: 48 artwork, title and artist; tap plays it.
class QueueSongRow extends StatelessWidget {
  const QueueSongRow(
      {super.key,
      required this.s,
      required this.song,
      this.autoplay = false,
      this.trailing,
      this.hoverTrailing,
      this.onSelect,
      this.selected = false});
  final MusicSession s;
  final Song song;
  final bool autoplay;
  final Widget? trailing;

  /// Extra controls that appear in front of [trailing] while the mouse is
  /// over the row.
  final Widget? hoverTrailing;
  final void Function(bool range)? onSelect;
  final bool selected;

  /// Autoplay songs from a liked seed say why they are here.
  String get _subtitle {
    final seed = autoplay ? s.autoplay.seedFor(song.id) : null;
    return seed != null && s.likes.contains(seed.id)
        ? '${song.artist} · Because you liked ${seed.title}'
        : song.artist;
  }

  @override
  Widget build(BuildContext context) => HoverBuilder(
      builder: (context, hovered, pointer) => ActionMenuArea(
          actions: (menuContext) => trackActions(menuContext, s, song),
          playlist: (s, song),
          child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              minTileHeight: _compact ? 52 : null,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(_compact ? 6 : 16)),
              leading: ClipRRect(
                  borderRadius: BorderRadius.circular(_compact ? 4 : 10),
                  child: Art(song: song, size: _compact ? 40 : 48)),
              title:
                  Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle:
                  Text(_subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
              selected: selected,
              onTap: () {
                final keys = HardwareKeyboard.instance;
                if (onSelect != null &&
                    (primaryModifierPressed || keys.isShiftPressed)) {
                  onSelect!(keys.isShiftPressed);
                } else {
                  s.play(song);
                }
              },
              onLongPress:
                  pointer ? null : () => showTrackActions(context, s, song),
              trailing: hoverTrailing != null && hovered
                  ? Row(mainAxisSize: MainAxisSize.min, children: [
                      hoverTrailing!,
                      if (trailing != null) trailing!,
                    ])
                  : trailing)));
}

class _QueueStatusRow extends StatelessWidget {
  const _QueueStatusRow.loading() : onRetry = null;
  const _QueueStatusRow.failed(this.onRetry);
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      child: Row(children: [
        if (onRetry == null) ...[
          const SizedBox.square(
              dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 12),
          const Expanded(child: Text('Finding similar music…')),
        ] else ...[
          const Expanded(child: Text('Couldn’t load more music.')),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ]
      ]));
}

/// Human label for an active sleep timer, or null when off.
String? sleepTimerLabel(SleepTimerState state) {
  if (state.endOfTrack) return 'End of track';
  final endsAt = state.endsAt;
  if (endsAt == null) return null;
  final minutes = max(1, (endsAt.difference(DateTime.now()).inSeconds / 60).ceil());
  return '$minutes min left';
}

void showSleepTimerSheet(BuildContext context, MusicSession s) =>
    showAdaptiveSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (sheet) => SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Padding(
                  padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Align(
                      alignment: Alignment.centerLeft,
                      child: SectionTitle('Sleep timer'))),
              for (final duration in SleepTimerViewModel.choices)
                ListTile(
                    leading: PhosphorAssetIcon.fromMaterialIcon(Icons.timer_outlined),
                    title: Text(duration.inMinutes >= 60
                        ? '1 hour'
                        : '${duration.inMinutes} minutes'),
                    onTap: () {
                      Navigator.pop(sheet);
                      s.sleepTimer.start(duration);
                    }),
              ListTile(
                  leading: PhosphorAssetIcon.fromMaterialIcon(Icons.bedtime_outlined),
                  title: const Text('End of track'),
                  onTap: () {
                    Navigator.pop(sheet);
                    s.sleepTimer.endOfTrack();
                  }),
              if (s.sleepTimer.state.active)
                ListTile(
                    leading: PhosphorAssetIcon.fromMaterialIcon(Icons.close),
                    title: const Text('Turn off timer'),
                    onTap: () {
                      Navigator.pop(sheet);
                      s.sleepTimer.cancel();
                    }),
            ])));

/// The full queue: Now playing, Next in queue, Next from the source, and
/// Autoplay, which keeps loading similar music as you scroll.
class QueuePage extends StatefulWidget {
  const QueuePage({super.key, required this.s});
  final MusicSession s;
  @override
  State<QueuePage> createState() => _QueuePageState();
}

mixin _QueueSelection<T extends StatefulWidget> on State<T> {
  MusicSession get s;
  final _pickedQueueIds = <String>{};
  String? _queueAnchor;

  List<Song> get _upcoming => QueueSections.of(s.playback.state).all;

  void _pickQueueSong(Song song, bool range) {
    final songs = _upcoming;
    final from =
        range ? songs.indexWhere((item) => item.id == _queueAnchor) : -1;
    final to = songs.indexWhere((item) => item.id == song.id);
    if (to < 0) return;
    setState(() {
      if (from >= 0) {
        _pickedQueueIds.addAll(songs
            .getRange(min(from, to), max(from, to) + 1)
            .map((item) => item.id));
      } else {
        if (!_pickedQueueIds.remove(song.id)) _pickedQueueIds.add(song.id);
        _queueAnchor = song.id;
      }
    });
  }

  void _clearQueueSelection() => setState(() {
        _pickedQueueIds.clear();
        _queueAnchor = null;
      });

  Widget _queueSelectionBar(List<Song> upcoming) {
    final picked =
        upcoming.where((song) => _pickedQueueIds.contains(song.id)).toList();
    if (picked.isEmpty) return const SizedBox.shrink();
    return Wrap(
        spacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('${picked.length} selected'),
          TextButton(
              onPressed: () => _showPlaylistPicker(context, s, picked),
              child: const Text('Add to playlist')),
          if (Features.current.has(Feature.downloads))
            TextButton(
                onPressed: () {
                  for (final song in picked) {
                    if (!s.downloaded.contains(song.id) &&
                        !s.downloading.containsKey(song.id)) {
                      s.download(song);
                    }
                  }
                },
                child: const Text('Download')),
          TextButton(
              onPressed: () {
                final before = s.playback.state;
                s.playback.removeUpcomingWhere(
                    (song) => _pickedQueueIds.contains(song.id));
                _clearQueueSelection();
                ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
                    content: Text('Removed ${picked.length} songs'),
                    action: SnackBarAction(
                        label: 'Undo',
                        onPressed: () => s.playback.restoreQueue(before))));
              },
              child: const Text('Remove')),
          IconButton(
              tooltip: 'Clear selection',
              onPressed: _clearQueueSelection,
              icon: const PhosphorAssetIcon(name: 'x', size: 20)),
        ]);
  }
}

class _QueuePageState extends State<QueuePage> with _QueueSelection<QueuePage> {
  final _scroll = ScrollController();
  MusicSession get s => widget.s;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_loadNearEnd);
  }

  void _loadNearEnd() {
    if (!_scroll.hasClients || _scroll.position.extentAfter > 600) return;
    final autoplay = s.autoplay.state;
    if (s.playback.state.autoplay && !autoplay.loading && !autoplay.failed) {
      unawaited(s.autoplay.loadMore());
    }
  }

  @override
  void dispose() {
    _scroll
      ..removeListener(_loadNearEnd)
      ..dispose();
    super.dispose();
  }

  void _remove(Song song) {
    final before = s.playback.state;
    final index = before.queue.indexWhere((x) => x.id == song.id);
    if (index < 0) return;
    s.removeFromQueue(index);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text('Removed ${song.title}'),
          action: SnackBarAction(
              label: 'Undo',
              onPressed: () => s.playback.restoreQueue(before))));
  }

  Widget _entry(Song song, int index,
      {required bool reorderable,
      required bool autoplay,
      void Function(int delta)? move}) {
    final row = QueueSongRow(
        s: s,
        song: song,
        autoplay: autoplay,
        selected: _pickedQueueIds.contains(song.id),
        onSelect: Features.current.has(Feature.desktopInput)
            ? (range) => _pickQueueSong(song, range)
            : null,
        hoverTrailing: IconButton(
            tooltip: 'Remove from queue',
            onPressed: () => _remove(song),
            icon: const PhosphorAssetIcon(name: 'x', size: 20)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          PopupMenuButton<String>(
              tooltip: 'Queue actions for ${song.title}',
              icon: PhosphorAssetIcon.fromMaterialIcon(Icons.more_horiz),
              onSelected: (value) {
                switch (value) {
                  case 'next':
                    s.addToQueue(song, next: true);
                  case 'remove':
                    _remove(song);
                  case 'not-now':
                    s.notNow(song);
                  case 'artist':
                    final key = homeArtistKey(song);
                    s.hideArtist(song);
                    s.playback.removeUpcomingWhere((x) => homeArtistKey(x) == key);
                }
              },
              itemBuilder: (_) => [
                    const PopupMenuItem(value: 'next', child: Text('Play next')),
                    const PopupMenuItem(value: 'remove', child: Text('Remove from queue')),
                    if (autoplay)
                      const PopupMenuItem(value: 'not-now', child: Text('Not now')),
                    if (autoplay && homeArtistKey(song).isNotEmpty)
                      const PopupMenuItem(value: 'artist', child: Text('Don’t play this artist')),
                  ]),
          if (reorderable)
            ReorderableDragStartListener(
                index: index,
                child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Semantics(
                        label: 'Reorder ${song.title}',
                        child: PhosphorAssetIcon.fromMaterialIcon(Icons.drag_handle)))),
        ]));
    return InputModalityBuilder(builder: (context, pointer) {
      Widget entry = Dismissible(
        key: ValueKey('queue-${song.id}'),
        // A mouse drag is never a swipe; it has the buttons and keys.
        direction:
            pointer ? DismissDirection.none : DismissDirection.horizontal,
        background: _swipeBackground(context, Icons.queue_play_next, 'Play next', Alignment.centerLeft),
        secondaryBackground: _swipeBackground(context, Icons.delete_outline, 'Remove', Alignment.centerRight),
        confirmDismiss: (direction) async {
          if (direction == DismissDirection.startToEnd) {
            s.addToQueue(song, next: true);
          } else {
            _remove(song);
          }
          return false;
        },
        child: row);
      if (pointer) {
        entry = CallbackShortcuts(bindings: {
          const SingleActivator(LogicalKeyboardKey.delete): () => _remove(song),
          const SingleActivator(LogicalKeyboardKey.backspace): () =>
              _remove(song),
          if (move != null) ...{
            const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): () =>
                move(-1),
            const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () =>
                move(1),
          },
        }, child: entry);
      }
      return entry;
    });
  }

  Widget _swipeBackground(BuildContext context, IconData icon, String label, Alignment alignment) =>
      Container(
          alignment: alignment,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            PhosphorAssetIcon.fromMaterialIcon(icon, size: 20),
            const SizedBox(width: 8),
            Text(label),
          ]));

  List<Widget> _section(String title, List<Song> songs,
      {required bool autoplay, Widget? action, Widget? below}) {
    if (songs.isEmpty) return const [];
    return [
      SliverToBoxAdapter(
          child: Padding(
              padding: const EdgeInsets.only(top: 20),
              child: Row(children: [
                Expanded(child: SectionTitle(title)),
                if (action != null) action,
              ]))),
      if (below != null)
        SliverToBoxAdapter(
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.s8),
                child: below)),
      SliverReorderableList(
          itemCount: songs.length,
          onReorder: (from, to) {
            final ids = [for (final song in songs) song.id];
            if (to > from) to--;
            ids.insert(to, ids.removeAt(from));
            s.playback.reorderSection(ids);
          },
          itemBuilder: (context, i) => Material(
              key: ValueKey('section-${songs[i].id}'),
              color: Colors.transparent,
              child: _entry(songs[i], i,
                  reorderable: true,
                  autoplay: autoplay,
                  move: (delta) {
                    final to = i + delta;
                    if (to < 0 || to >= songs.length) return;
                    final ids = [for (final song in songs) song.id];
                    ids.insert(to, ids.removeAt(i));
                    s.playback.reorderSection(ids);
                  }))),
    ];
  }

  Future<void> _saveAsPlaylist(BuildContext context) async {
    final songs = [s.current, ...QueueSections.of(s.playback.state).all];
    final name = s.copyToPlaylist('Queue', songs);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved ${songs.length} songs as "$name"')));
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.queue],
      builder: (context) {
        final state = s.playback.state;
        final sections = QueueSections.of(state);
        final autoplay = s.autoplay.state;
        final seed = autoplay.seed;
        final contextTitle = state.source == null
            ? 'Next up'
            : 'Next from ${state.source!.label}';
        return DetailFrame(
            s: s,
            title: 'Queue',
            transport: false,
            child: CustomScrollView(controller: _scroll, slivers: [
              SliverPadding(
                  padding: pagePadding,
                  sliver: SliverMainAxisGroup(slivers: [
                    SliverToBoxAdapter(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          const SectionTitle('Now playing'),
                          TrackRow(song: s.current, s: s),
                          const SizedBox(height: 12),
                          _queueSelectionBar(sections.all),
                          Wrap(spacing: 8, runSpacing: 8, children: [
                            FilledButton.tonalIcon(
                                onPressed: sections.all.isEmpty
                                    ? null
                                    : () => _saveAsPlaylist(context),
                                icon: PhosphorAssetIcon.fromMaterialIcon(Icons.playlist_add, size: 20),
                                label: const Text('Save as playlist')),
                            FilledButton.tonalIcon(
                                onPressed: () => s.setShuffle(!state.shuffle),
                                icon: PhosphorAssetIcon.fromMaterialIcon(Icons.shuffle, size: 20),
                                label: Text(state.shuffle ? 'Shuffle on' : 'Shuffle')),
                            TextButton(
                                onPressed: sections.all.isEmpty ? null : s.clearUpcoming,
                                child: const Text('Clear')),
                          ]),
                        ])),
                    ..._section('Next in queue', sections.queued, autoplay: false),
                    ..._section(contextTitle, sections.context, autoplay: false),
                    if (state.autoplay)
                      ..._section(
                          seed == null ? 'Autoplay' : 'Autoplay · similar to ${seed.title}',
                          sections.autoplay,
                          autoplay: true,
                          below: QueueMixPicker(s: s)),
                    SliverToBoxAdapter(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (state.autoplay && autoplay.loading)
                        const _QueueStatusRow.loading()
                      else if (state.autoplay && autoplay.failed)
                        _QueueStatusRow.failed(s.autoplay.retry),
                      if (sections.all.isEmpty && !autoplay.loading)
                        EmptyView(
                            title: 'You’re all caught up',
                            message: state.autoplay
                                ? 'Similar music will play when this song ends.'
                                : 'Turn on Autoplay to keep music going, or add songs from a track menu.',
                            action: state.autoplay
                                ? null
                                : TextButton(
                                    onPressed: () => s.setAutoplay(true),
                                    child: const Text('Turn on Autoplay'))),
                      const SizedBox(height: 24),
                    ])),
                  ])),
            ]));
      });
}

/// The wide compact player's right column: lyrics or the queue.
class _PlayerTabs extends StatefulWidget {
  const _PlayerTabs({required this.s, required this.lyrics});
  final MusicSession s;
  final Future<TrackLyrics?> lyrics;
  @override
  State<_PlayerTabs> createState() => _PlayerTabsState();
}

class _PlayerTabsState extends State<_PlayerTabs> {
  String _tab = 'lyrics';

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Center(
          child: SegmentedTabs<String>(
              options: const [
                ('lyrics', 'Lyrics'),
                ('queue', 'Up next'),
                ('related', 'Related'),
              ],
              selected: _tab,
              onChanged: (v) => setState(() => _tab = v))),
      const SizedBox(height: Space.s16),
      Expanded(
          // Lines fade out under the tabs and at the bottom instead of
          // stopping at a hard edge.
          child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black,
                        Colors.black,
                        Colors.transparent
                      ],
                      stops: [0, .06, .88, 1])
                  .createShader(bounds),
              child: _tab == 'lyrics'
              ? SessionView(
                  session: s,
                  aspects: const [SessionAspect.progress],
                  builder: (context) => LyricsPanel(
                    s: s,
                      key: ValueKey(s.current.id),
                      centered: true,
                      lyrics: widget.lyrics,
                      position: s.position,
                      positionMilliseconds: s.positionMilliseconds))
              : _tab == 'queue'
                  ? SingleChildScrollView(child: _PanelQueue(s: s))
                  : SessionView(
                      session: s,
                      aspects: const [
                        SessionAspect.track,
                        SessionAspect.catalog
                      ],
                      builder: (context) {
                        final related = s.relatedTracksFor(s.current);
                        if (related.isEmpty) {
                          return Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text(
                                  'Related songs appear while this one plays.',
                                  style:
                                      Theme.of(context).textTheme.bodySmall));
                        }
                        return ListView(children: [
                          for (final song in related.take(30))
                            TrackRow(
                                song: song,
                                s: s,
                                onPlay: () => s.playFromCollection(
                                    song, related,
                                    source: QueueSource(
                                        'Related', s.current.title)))
                        ]);
                      }))),
    ]);
  }
}

/// −0.5, −0.1, +0.1 and +0.5 s: the buttons that shift lyrics.
class LyricsNudgeRow extends StatelessWidget {
  const LyricsNudgeRow({super.key, required this.onNudge, this.keyPrefix = ''});
  final void Function(int milliseconds) onNudge;
  final String keyPrefix;

  static const steps = [-500, -100, 100, 500];

  @override
  Widget build(BuildContext context) => Row(children: [
        for (final (i, step) in steps.indexed) ...[
          if (i > 0) const SizedBox(width: Space.s8),
          Expanded(
              child: Semantics(
                  button: true,
                  label: describeLyricsOffset(step)
                      .replaceFirst(' s ', ' seconds '),
                  excludeSemantics: true,
                  child: FilledButton.tonal(
                      key: ValueKey('${keyPrefix}lyrics-nudge-$step'),
                      style: FilledButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 40)),
                      onPressed: () => onNudge(step),
                      child: Text(
                          '${step > 0 ? '+' : '−'}${(step.abs() / 1000).toStringAsFixed(1)} s',
                          maxLines: 1)))),
        ],
      ]);
}

/// The quiet row under the transport (SCREEN_SPECIFICATIONS: secondary
/// row): radio, lyrics, sleep timer and queue, one tap each instead of a
/// trip through Player options.
class _PlayerSecondaryRow extends StatelessWidget {
  const _PlayerSecondaryRow(
      {required this.s, this.onOpenLyrics, this.panels = true});
  final MusicSession s;
  final VoidCallback? onOpenLyrics;

  /// False when lyrics and the queue are already tabs beside the player.
  final bool panels;

  @override
  Widget build(BuildContext context) {
    // The same tone as unselected shuffle and repeat.
    final muted = context.studio.foregroundSecondary;
    final lyrics = panels ? onOpenLyrics : null;
    return Row(
        mainAxisAlignment:
            panels ? MainAxisAlignment.spaceEvenly : MainAxisAlignment.center,
        spacing: panels ? 0 : Space.s32,
        children: [
      IconButton(
          key: const ValueKey('player-start-radio'),
          tooltip: 'Start radio',
          onPressed: () {
            final song = s.current;
            s.startRadio(song);
            ScaffoldMessenger.maybeOf(context)
              ?..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(
                  content: Text('Radio from ${song.title}'),
                  duration: const Duration(seconds: 2)));
          },
          icon: PhosphorAssetIcon(name: 'radio', size: 22, color: muted)),
      if (lyrics != null)
        IconButton(
            key: const ValueKey('player-open-lyrics'),
            tooltip: 'Lyrics',
            onPressed: lyrics,
            icon: PhosphorAssetIcon.fromMaterialIcon(Icons.lyrics_outlined,
                size: 22, color: muted)),
      BlocBuilder<SleepTimerViewModel, SleepTimerState>(
          bloc: s.sleepTimer,
          builder: (context, timer) => IconButton(
              key: const ValueKey('player-sleep-timer'),
              tooltip: switch (sleepTimerLabel(timer)) {
                null => 'Sleep timer',
                final label => 'Sleep timer: $label',
              },
              isSelected: timer.active,
              onPressed: () => showSleepTimerSheet(context, s),
              icon: ToggleGlyph(
                  name: 'moon', size: 22, selected: timer.active))),
      if (panels)
        IconButton(
            key: const ValueKey('player-open-queue'),
            tooltip: 'Queue',
            onPressed: () => openScreen(context, QueuePage(s: s)),
            icon: PhosphorAssetIcon(name: 'queue', size: 22, color: muted)),
    ]);
  }
}
