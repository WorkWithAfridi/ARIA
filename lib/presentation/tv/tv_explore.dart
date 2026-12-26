part of '../../app/app.dart';

/// Explore on TV (docs/TV.md §5.6): one card centred. On the card, up and
/// down change cards, left passes, right likes and select plays the full
/// song. The buttons under it do the same and lead to the rail. Preview
/// playback is the phone's (`ExploreViewModel`), active only while this tab
/// shows and nothing covers it.
class TvExplorePage extends StatefulWidget {
  const TvExplorePage({super.key, required this.s});
  final MusicSession s;

  @override
  State<TvExplorePage> createState() => _TvExplorePageState();
}

class _TvExplorePageState extends State<TvExplorePage> {
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<int>? _tabs;
  bool _visible = true, _routeCurrent = true;
  final _card = FocusNode(debugLabel: 'explore-card');

  MusicSession get s => widget.s;
  ExploreViewModel get _vm => s.explore;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onShow: () {
      _visible = true;
      _sync(autoplay: false);
    }, onHide: () {
      _visible = false;
      _sync();
    });
    _tabs = s.navigation.stream.listen((_) => _sync());
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.of(context)?.isCurrent ?? true;
    if (current != _routeCurrent) {
      _routeCurrent = current;
      _sync(autoplay: false);
    }
  }

  void _sync({bool autoplay = true}) {
    if (!mounted) return;
    final wanted =
        _visible && _routeCurrent && s.tab == NavigationViewModel.explore;
    unawaited(wanted ? _vm.activate(autoplay: autoplay) : _vm.deactivate());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_tabs?.cancel());
    unawaited(_vm.deactivate());
    _card.dispose();
    super.dispose();
  }

  void _like(ExploreCard card) {
    final liked = s.likes.contains(card.song.id);
    s.like(card.song);
    _vm.markLiked(card, !liked);
  }

  Future<void> _pass(ExploreCard card) => _vm.reject(card);

  Future<void> _playFull(ExploreCard card) async {
    await _vm.markPlayedFull(card);
    await _vm.deactivate();
    s.startRadio(card.song);
    if (mounted) await openPlayer(context, s);
  }

  KeyEventResult _onCardKey(ExploreCard card, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowUp:
        unawaited(_vm.step(-1));
      case LogicalKeyboardKey.arrowDown:
        unawaited(_vm.step(1));
      case LogicalKeyboardKey.arrowLeft:
        unawaited(_pass(card));
      case LogicalKeyboardKey.arrowRight:
        if (event is KeyDownEvent) _like(card);
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.library, SessionAspect.preferences],
      builder: (context) => BlocBuilder<ExploreViewModel, ExploreState>(
          bloc: _vm,
          builder: (context, state) {
            final card = state.current;
            if (s.offline) {
              return Center(
                  child: Text('Explore needs a connection',
                      style: TvType.section(context)));
            }
            if (card == null) {
              return Center(
                  child: state.loading || !state.exhausted
                      ? const CircularProgressIndicator()
                      : TvRegion(
                          child: TvButton(
                              label: 'Try again',
                              icon: 'arrow-clockwise',
                              autofocus: true,
                              onSelect: () => unawaited(_vm.retry()))));
            }
            final song = card.song;
            final liked = s.likes.contains(song.id);
            final studio = context.studio;
            const art = 280.0;
            return TvInitialFocus(
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(TvShell.gutter,
                        TvTokens.safeVertical, TvTokens.safeHorizontal, 0),
                    child: Column(children: [
                      Expanded(
                          child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                            TvRegion(
                                debugLabel: 'explore-card',
                                child: Focus(
                                    skipTraversal: true,
                                    canRequestFocus: false,
                                    onKeyEvent: (_, event) =>
                                        _onCardKey(card, event),
                                    child: TvFocusable(
                                        key: const ValueKey('tv-explore-card'),
                                        focusNode: _card,
                                        scale: TvTokens.focusScale,
                                        radius: artworkRadius(art),
                                        label:
                                            '${song.title}, ${song.artist}. Select plays the full song.',
                                        onSelect: () =>
                                            unawaited(_playFull(card)),
                                        onMenu: () => showTvTrackActions(
                                            context, s, song),
                                        child: ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                                artworkRadius(art)),
                                            child:
                                                Art(song: song, size: art))))),
                            const SizedBox(width: Space.s48),
                            Flexible(
                                child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 420),
                                    child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (card.reason.isNotEmpty)
                                            Text(card.reason.toUpperCase(),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TvType.meta(context)
                                                    .copyWith(
                                                        letterSpacing: 1.2)),
                                          const SizedBox(height: Space.s8),
                                          Text(song.title,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TvType.display(context)),
                                          const SizedBox(height: Space.s4),
                                          Text(song.artist,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TvType.section(context)
                                                  .copyWith(
                                                      color: studio
                                                          .foregroundSecondary)),
                                          const SizedBox(height: Space.s24),
                                          Text(
                                              '▲ ▼ next   ◀ pass   ▶ like   OK play the full song',
                                              style: TvType.meta(context)),
                                        ]))),
                          ])),
                      TvRegion(
                          debugLabel: 'explore-actions',
                          child: Padding(
                              padding: const EdgeInsets.only(
                                  bottom: TvTokens.safeVertical),
                              child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    TvButton(
                                        label: 'Pass',
                                        icon: 'x',
                                        onSelect: () => unawaited(_pass(card))),
                                    const SizedBox(width: Space.s16),
                                    TvButton(
                                        label: state.playing ? 'Pause' : 'Play',
                                        icon: state.playing
                                            ? 'pause-fill'
                                            : 'play-fill',
                                        onSelect: () =>
                                            unawaited(_vm.togglePlay())),
                                    const SizedBox(width: Space.s16),
                                    TvButton(
                                        label: 'Full song',
                                        icon: 'play-circle',
                                        onSelect: () =>
                                            unawaited(_playFull(card))),
                                    const SizedBox(width: Space.s16),
                                    TvButton(
                                        label: liked ? 'Liked' : 'Like',
                                        icon: liked ? 'heart-fill' : 'heart',
                                        selected: liked,
                                        onSelect: () => _like(card)),
                                  ]))),
                    ])));
          }));
}
