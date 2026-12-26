part of '../../app/app.dart';

/// Seconds the scrubber and the remote's rewind / fast-forward keys move.
const tvSeekStep = 10;

/// Seeks [step] seconds from the current position, inside the song.
void tvSeekBy(MusicSession s, int step) {
  if (!s.hasCurrent) return;
  s.seek((s.position + step).clamp(0, max(0, s.duration - 1)));
}

/// Now Playing on TV (docs/TV.md §5.6): artwork, title, the scrubber and
/// the transport at the left (initial focus: play), and the Lyrics, Up next
/// and Related tabs at the right. Idle for [TvAmbient.idle] while playing,
/// it dims into the ambient view. It is the same `NowPlaying` state, so the
/// lyrics load once per song.
extension _TvNowPlaying on _NowPlayingState {
  Widget tvBody(BuildContext context) => _TvPlayer(s: s, lyrics: _loaded);
}

class _TvPlayer extends StatefulWidget {
  const _TvPlayer({required this.s, required this.lyrics});
  final MusicSession s;
  final Future<TrackLyrics?> lyrics;

  @override
  State<_TvPlayer> createState() => _TvPlayerState();
}

enum _TvPlayerTab { lyrics, upNext, related }

class _TvPlayerState extends State<_TvPlayer> {
  MusicSession get s => widget.s;
  _TvPlayerTab _tab = _TvPlayerTab.lyrics;
  final _play = FocusNode(debugLabel: 'tv-play');
  Timer? _idle;
  bool _ambient = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onAnyKey);
    _restartIdle();
  }

  /// Any key wakes the player; the key that wakes it does nothing else.
  bool _onAnyKey(KeyEvent event) {
    _restartIdle();
    if (_ambient) {
      if (event is KeyUpEvent) _setAmbient(false);
      return true;
    }
    return false;
  }

  void _restartIdle() {
    _idle?.cancel();
    _idle = Timer(TvAmbient.idle, () {
      if (mounted && s.playing) _setAmbient(true);
    });
  }

  void _setAmbient(bool value) {
    if (_ambient == value || !mounted) return;
    setState(() => _ambient = value);
    unawaited(TvPlatform.keepScreenOn(value));
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onAnyKey);
    _idle?.cancel();
    if (_ambient) unawaited(TvPlatform.keepScreenOn(false));
    _play.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [
        SessionAspect.track,
        SessionAspect.library,
        SessionAspect.preferences
      ],
      builder: (context) {
        final studio = context.studio;
        final song = s.current;
        final surface = studio.canvas;
        const art = 220.0;
        final player = Stack(fit: StackFit.expand, children: [
          TrackBackdrop(song: song, surfaceColor: surface, extendCover: true),
          Padding(
              padding: TvTokens.safe,
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                    width: _TvTransport.width,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                              borderRadius:
                                  BorderRadius.circular(artworkRadius(art)),
                              child: Art(song: song, size: art)),
                          const SizedBox(height: Space.s16),
                          Text(song.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TvType.title(context)),
                          const SizedBox(height: Space.s4),
                          Text(song.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TvType.body(context)
                                  .copyWith(color: studio.foregroundSecondary)),
                          const Spacer(),
                          _TvScrubber(s: s),
                          const SizedBox(height: Space.s16),
                          _TvTransport(s: s, play: _play),
                        ])),
                const SizedBox(width: Space.s40),
                // One region for the column, so right from the transport
                // reaches the tabs even with nothing focusable beside it.
                Expanded(
                    child: TvRegion(
                        debugLabel: 'player-side',
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TvRegion(
                                  debugLabel: 'player-tabs',
                                  child: Wrap(
                                      spacing: Space.s12,
                                      runSpacing: Space.s8,
                                      children: [
                                        for (final (tab, label) in const [
                                          (_TvPlayerTab.lyrics, 'Lyrics'),
                                          (_TvPlayerTab.upNext, 'Up next'),
                                          (_TvPlayerTab.related, 'Related'),
                                        ]) ...[
                                          TvButton(
                                              key: ValueKey(
                                                  'tv-player-tab-$label'),
                                              label: label,
                                              selected: _tab == tab,
                                              // Moving onto a tab shows it, like TV
                                              // tab rows do; select does the same.
                                              onFocusChange: (focused) {
                                                if (focused && _tab != tab) {
                                                  setState(() => _tab = tab);
                                                }
                                              },
                                              onSelect: () =>
                                                  setState(() => _tab = tab)),
                                        ],
                                      ])),
                              const SizedBox(height: Space.s16),
                              Expanded(
                                  child: KeyedSubtree(
                                      key: ValueKey(_tab),
                                      child: _panel(context))),
                            ]))),
              ])),
        ]);
        return Scaffold(
            backgroundColor: surface,
            // The play button takes focus first (autofocus).
            body: FocusTraversalGroup(
                policy: TvTraversalPolicy(),
                child: AnimatedSwitcher(
                    duration: motionDuration(context, StudioMotion.player),
                    child: _ambient
                        ? TvAmbient(
                            key: const ValueKey('tv-ambient'),
                            s: s,
                            lyrics: widget.lyrics)
                        : KeyedSubtree(
                            key: const ValueKey('tv-player'), child: player))));
      });

  Widget _panel(BuildContext context) => switch (_tab) {
        _TvPlayerTab.lyrics => SessionView(
            session: s,
            aspects: const [SessionAspect.progress],
            builder: (context) => LyricsPanel(
                lyrics: widget.lyrics,
                position: s.position,
                positionMilliseconds: s.positionMilliseconds,
                s: s,
                centered: true)),
        _TvPlayerTab.upNext => SessionView(
            session: s,
            aspects: const [SessionAspect.queue],
            builder: (context) {
              final upcoming = QueueSections.of(s.playback.state).all;
              if (upcoming.isEmpty) {
                return Text(
                    s.autoplay.state.loading
                        ? 'Finding more music…'
                        : 'Nothing queued',
                    style: TvType.meta(context));
              }
              return _songs(context, upcoming, (song) => s.play(song));
            }),
        _TvPlayerTab.related => Builder(builder: (context) {
            final related = s.relatedTracksFor(s.current);
            if (related.isEmpty) {
              return Text('No related songs yet', style: TvType.meta(context));
            }
            return _songs(
                context,
                related,
                (song) => s.playFromCollection(song, related,
                    source: QueueSource('Related', s.current.title)));
          }),
      };

  Widget _songs(
          BuildContext context, List<Song> songs, void Function(Song) play) =>
      TvGrid(
          debugLabel: 'player-${_tab.name}',
          itemCount: songs.length,
          mainExtent: TvTokens.row,
          spacing: Space.s4,
          itemBuilder: (context, index, node) => TvRow(
              focusNode: node,
              song: songs[index],
              onSelect: () => play(songs[index]),
              onMenu: () => showTvTrackActions(context, s, songs[index])));
}

/// The position bar. Focused, left and right seek ±10 s (docs/TV.md §5.4).
class _TvScrubber extends StatelessWidget {
  const _TvScrubber({required this.s});
  final MusicSession s;

  static String _time(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) => TvRegion(
      debugLabel: 'scrubber',
      child: Focus(
          skipTraversal: true,
          canRequestFocus: false,
          onKeyEvent: (node, event) {
            if (event is KeyUpEvent) return KeyEventResult.ignored;
            final step = switch (event.logicalKey) {
              LogicalKeyboardKey.arrowLeft => -tvSeekStep,
              LogicalKeyboardKey.arrowRight => tvSeekStep,
              _ => 0,
            };
            if (step == 0) return KeyEventResult.ignored;
            tvSeekBy(s, step);
            return KeyEventResult.handled;
          },
          child: SessionView(
              session: s,
              aspects: const [SessionAspect.progress],
              builder: (context) {
                final progress =
                    (s.position / max(1, s.duration)).clamp(0.0, 1.0);
                return TvFocusable(
                    key: const ValueKey('tv-scrubber'),
                    scale: 1,
                    radius: Radii.compact,
                    label:
                        'Position ${_time(s.position)} of ${_time(s.duration)}. Left and right seek.',
                    onSelect: s.toggle,
                    builder: (context, focused) => Padding(
                        padding: const EdgeInsets.all(Space.s8),
                        child: Column(children: [
                          ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: LinearProgressIndicator(
                                  value: progress, minHeight: focused ? 8 : 4)),
                          const SizedBox(height: Space.s8),
                          Row(children: [
                            Text(_time(s.position),
                                style: TvType.meta(context).copyWith(
                                    fontFeatures: StudioFonts.tabular)),
                            const Spacer(),
                            if (focused)
                              Text('◀ −10 s   +10 s ▶',
                                  style: TvType.meta(context)),
                            const Spacer(),
                            Text(_time(s.duration),
                                style: TvType.meta(context).copyWith(
                                    fontFeatures: StudioFonts.tabular)),
                          ]),
                        ])));
              })));
}

/// The transport as one region: previous, play/pause, next, shuffle,
/// repeat, favorite and the song's actions.
class _TvTransport extends StatelessWidget {
  const _TvTransport({required this.s, required this.play});
  final MusicSession s;
  final FocusNode play;

  static const _buttons = 7;
  static const _gap = Space.s8;

  /// Seven round buttons and their gaps: the player's left column.
  static const width =
      _buttons * TvButton.height + (_buttons - 1) * _gap + Space.s16;

  @override
  Widget build(BuildContext context) {
    final song = s.current;
    final liked = s.likes.contains(song.id);
    const gap = SizedBox(width: _gap);
    return TvRegion(
        debugLabel: 'transport',
        child: Row(children: [
          TvButton(
              label: 'Previous',
              icon: 'skip-back',
              iconOnly: true,
              onSelect: () => s.next(-1)),
          gap,
          TvButton(
              key: const ValueKey('tv-play'),
              focusNode: play,
              autofocus: true,
              label: s.playing ? 'Pause' : 'Play',
              icon: s.playing ? 'pause-fill' : 'play-fill',
              iconOnly: true,
              onSelect: s.toggle),
          gap,
          TvButton(
              label: 'Next',
              icon: 'skip-forward',
              iconOnly: true,
              onSelect: () => s.next()),
          gap,
          TvButton(
              label: s.shuffle ? 'Shuffle on' : 'Shuffle off',
              icon: 'shuffle',
              iconOnly: true,
              selected: s.shuffle,
              onSelect: () => s.setShuffle(!s.shuffle)),
          gap,
          TvButton(
              label: switch (s.repeatMode) {
                QueueRepeat.off => 'Repeat off',
                QueueRepeat.one => 'Repeat one',
                _ => 'Repeat all',
              },
              icon: s.repeatMode == QueueRepeat.one ? 'repeat-once' : 'repeat',
              iconOnly: true,
              selected: s.repeatMode != QueueRepeat.off,
              onSelect: s.cycleRepeat),
          gap,
          TvButton(
              label: liked ? 'Unfavorite' : 'Favorite',
              icon: liked ? 'heart-fill' : 'heart',
              iconOnly: true,
              selected: liked,
              onSelect: () => s.like(song)),
          gap,
          TvButton(
              label: 'More',
              icon: 'dots-three',
              iconOnly: true,
              onSelect: () => showTvTrackActions(context, s, song)),
        ]));
  }
}

/// The ambient view (docs/TV.md §5.6 Idle): large artwork and the current
/// lyric line over a dimmed backdrop. Any key returns to the player.
class TvAmbient extends StatelessWidget {
  const TvAmbient({super.key, required this.s, required this.lyrics});
  final MusicSession s;
  final Future<TrackLyrics?> lyrics;

  /// No input this long while playing dims the player.
  static const idle = Duration(minutes: 5);

  @override
  Widget build(BuildContext context) {
    final studio = context.studio;
    final song = s.current;
    const art = 320.0;
    return Stack(fit: StackFit.expand, children: [
      TrackBackdrop(song: song, surfaceColor: studio.canvas, extendCover: true),
      ColoredBox(color: studio.canvas.withValues(alpha: .45)),
      Padding(
          padding: TvTokens.safe,
          child: Row(children: [
            ClipRRect(
                borderRadius: BorderRadius.circular(artworkRadius(art)),
                child: Art(song: song, size: art)),
            const SizedBox(width: Space.s48),
            Expanded(
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(song.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TvType.display(context)),
                  const SizedBox(height: Space.s8),
                  Text(song.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TvType.section(context)
                          .copyWith(color: studio.foregroundSecondary)),
                  const SizedBox(height: Space.s32),
                  SizedBox(
                      height: 200,
                      child: SessionView(
                          session: s,
                          aspects: const [SessionAspect.progress],
                          builder: (context) => ExcludeFocus(
                              child: LyricsPanel(
                                  lyrics: lyrics,
                                  position: s.position,
                                  positionMilliseconds:
                                      s.positionMilliseconds)))),
                ])),
          ])),
    ]);
  }
}

/// The remote's app keys while ARIA is in front (docs/TV.md §5.4, D7). The
/// media session gets them natively when ARIA is in the background.
Map<ShortcutActivator, VoidCallback> tvAppKeys(
    MusicSession s, GlobalKey<NavigatorState> navigator) {
  void openNowPlaying() {
    final context = navigator.currentState?.overlay?.context;
    if (context == null || !s.hasCurrent) return;
    unawaited(openPlayer(context, s));
  }

  void search() {
    navigator.currentState?.popUntil((route) => route.isFirst);
    s.selectTab(NavigationViewModel.search);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => TvSearchPage.focusRequests.value++);
  }

  return {
    const SingleActivator(LogicalKeyboardKey.mediaPlayPause): s.toggle,
    const SingleActivator(LogicalKeyboardKey.mediaPlay): () {
      if (!s.playing) s.toggle();
    },
    const SingleActivator(LogicalKeyboardKey.mediaPause): () {
      if (s.playing) s.toggle();
    },
    const SingleActivator(LogicalKeyboardKey.mediaStop): () {
      if (s.playing) s.toggle();
    },
    const SingleActivator(LogicalKeyboardKey.mediaTrackNext): () => s.next(),
    const SingleActivator(LogicalKeyboardKey.mediaTrackPrevious): () =>
        s.next(-1),
    const SingleActivator(LogicalKeyboardKey.channelUp): () => s.next(),
    const SingleActivator(LogicalKeyboardKey.channelDown): () => s.next(-1),
    const SingleActivator(LogicalKeyboardKey.mediaRewind): () =>
        tvSeekBy(s, -tvSeekStep),
    const SingleActivator(LogicalKeyboardKey.mediaFastForward): () =>
        tvSeekBy(s, tvSeekStep),
    const SingleActivator(LogicalKeyboardKey.info): openNowPlaying,
    const SingleActivator(LogicalKeyboardKey.guide): openNowPlaying,
    const SingleActivator(LogicalKeyboardKey.browserSearch): search,
  };
}
