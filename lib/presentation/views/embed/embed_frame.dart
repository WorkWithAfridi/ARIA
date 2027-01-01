part of '../../../app/app.dart';

/// Whether something covers the whole app, routes included (the embedded
/// mini player). Covered pages stop what only makes sense in view.
class AppCovered extends InheritedWidget {
  const AppCovered({super.key, required this.covered, required super.child});
  final bool covered;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppCovered>()?.covered ??
      false;

  @override
  bool updateShouldNotify(AppCovered oldWidget) => oldWidget.covered != covered;
}

/// The app inside another page's frame (docs/WEB_EMBED.md): the whole app, or
/// the mini player over it. The app keeps its last full size while the mini
/// player shows, so opening it again returns to the same page and scroll
/// position. Only the page's `mode` decides the layout, not the frame's size.
class EmbedFrame extends StatefulWidget {
  const EmbedFrame(
      {super.key,
      required this.s,
      required this.embed,
      required this.navigatorKey,
      required this.child});
  final MusicSession s;
  final EmbedViewModel embed;
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  State<EmbedFrame> createState() => _EmbedFrameState();
}

class _EmbedFrameState extends State<EmbedFrame> {
  /// Until the app has shown in full, it waits at a desktop size.
  Size _fullSize = const Size(1280, 800);

  /// A frame this low is on its way to or from the mini player; laying the
  /// app out in it would lose its place.
  static const _lowestFull = 240.0;

  FocusNode? _focused;
  late final StreamSubscription<EmbedState> _modes;
  bool _mini = false, _opening = false;

  @override
  void initState() {
    super.initState();
    _mini = widget.embed.state.mini;
    _modes = widget.embed.stream.listen(_follow);
    FocusManager.instance.addLateKeyEventHandler(_onUnhandledKey);
  }

  @override
  void dispose() {
    FocusManager.instance.removeLateKeyEventHandler(_onUnhandledKey);
    unawaited(_modes.cancel());
    super.dispose();
  }

  void _follow(EmbedState state) {
    if (state.mini == _mini) return;
    setState(() => _mini = state.mini);
    if (_mini) {
      _focused = FocusManager.instance.primaryFocus;
      return;
    }
    // The keyboard returns with the listener's own click, never by taking
    // the focus from the page.
    final focused = _focused;
    if (_opening && focused != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && focused.context != null) focused.requestFocus();
      });
    }
    _opening = false;
  }

  void _open() {
    _opening = true;
    widget.embed.open();
  }

  /// Keys nothing in the app wanted. The page owns search (Ctrl/⌘+K), and
  /// Escape once there is nothing left to close here.
  KeyEventResult _onUnhandledKey(KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    if (event.logicalKey == LogicalKeyboardKey.keyK &&
        (keyboard.isControlPressed || keyboard.isMetaPressed) &&
        !keyboard.isAltPressed &&
        !keyboard.isShiftPressed) {
      widget.embed.shortcut('search');
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      final navigator = widget.navigatorKey.currentState;
      if (!_mini && navigator != null && navigator.canPop()) {
        unawaited(navigator.maybePop());
      } else {
        widget.embed.shortcut('escape');
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) =>
      BlocSelector<EmbedViewModel, EmbedState, bool>(
          bloc: widget.embed,
          selector: (state) => state.reducedMotion,
          builder: (context, reducedMotion) {
            final media = MediaQuery.of(context);
            if (!_mini && media.size.height >= _lowestFull) {
              _fullSize = media.size;
            }
            final still = media.disableAnimations || reducedMotion;
            return MediaQuery(
                data: media.copyWith(disableAnimations: still),
                child: Stack(fit: StackFit.expand, children: [
                  Offstage(
                      offstage: _mini,
                      child: TickerMode(
                          enabled: !_mini,
                          child: ExcludeFocus(
                              excluding: _mini,
                              child: AppCovered(
                                  covered: _mini,
                                  child: OverflowBox(
                                      alignment: Alignment.topLeft,
                                      minWidth: _fullSize.width,
                                      maxWidth: _fullSize.width,
                                      minHeight: _fullSize.height,
                                      maxHeight: _fullSize.height,
                                      child: MediaQuery(
                                          data: media.copyWith(
                                              size: _fullSize,
                                              disableAnimations: still),
                                          child: widget.child)))))),
                  if (_mini)
                    EmbedMiniPlayer(
                        s: widget.s,
                        onOpen: _open,
                        onClose: widget.embed.dismiss),
                ]));
          });
}

/// The player as a strip that fills the page's frame edge to edge: cover,
/// song, transport, open and close. The page adds corners and shadow.
class EmbedMiniPlayer extends StatefulWidget {
  const EmbedMiniPlayer(
      {super.key,
      required this.s,
      required this.onOpen,
      required this.onClose});
  final MusicSession s;
  final VoidCallback onOpen, onClose;

  static const height = 72.0;

  @override
  State<EmbedMiniPlayer> createState() => _EmbedMiniPlayerState();
}

class _EmbedMiniPlayerState extends State<EmbedMiniPlayer> {
  // Tab must reach the page again after the last button.
  final _scope = FocusScopeNode(
      debugLabel: 'embed mini player',
      traversalEdgeBehavior: TraversalEdgeBehavior.leaveFlutterView);

  /// Screen readers get real buttons at once. Flutter's web pages otherwise
  /// wait behind an "Enable accessibility" button; the strip is small enough
  /// to always describe.
  late final SemanticsHandle _semantics;

  @override
  void initState() {
    super.initState();
    _semantics = SemanticsBinding.instance.ensureSemantics();
  }

  @override
  void dispose() {
    _semantics.dispose();
    _scope.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FocusScope(
      node: _scope,
      child: FocusTraversalGroup(
          policy: WidgetOrderTraversalPolicy(),
          child: SessionView(
              session: widget.s,
              aspects: const [SessionAspect.track],
              builder: (context) => Material(
                  color: context.studio.surface,
                  // Chrome keeps one height, as in [MiniPlayer].
                  child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.3,
                      child: LayoutBuilder(
                          builder: (context, box) => Align(
                              alignment: Alignment.bottomCenter,
                              child: SizedBox(
                                  height:
                                      min(EmbedMiniPlayer.height, box.maxHeight),
                                  child: _strip(context,
                                      roomy: box.maxWidth >= 480)))))))));

  Widget _strip(BuildContext context, {required bool roomy}) {
    final s = widget.s;
    final has = s.hasCurrent;
    final target = roomy ? 44.0 : 36.0;
    return Stack(fit: StackFit.expand, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: _song(context)),
        const SizedBox(width: Space.s8),
        if (has) ...[
          _MiniAction(
              label: 'Previous song',
              icon: 'skip-back',
              size: target,
              onPressed: () => s.next(-1)),
          Center(
              child: _labelled(
                  s.busy
                      ? 'Loading'
                      : s.playing
                          ? 'Pause'
                          : 'Play',
                  s.busy ? null : s.toggle,
                  IconButton.filled(
                      onPressed: s.busy ? null : s.toggle,
                      style: IconButton.styleFrom(
                          shape: const CircleBorder(),
                          foregroundColor: context.studio.onAction,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: EdgeInsets.zero,
                          minimumSize: const Size.square(40),
                          maximumSize: const Size.square(40)),
                      icon: TransportIcon(playing: s.playing, size: 18)))),
          _MiniAction(
              label: 'Next song',
              icon: 'skip-forward',
              size: target,
              onPressed: () => s.next()),
        ],
        const SizedBox(width: Space.s4),
        DecoratedBox(
            decoration: BoxDecoration(
                border:
                    Border(left: BorderSide(color: context.studio.border))),
            child: roomy
                ? Row(mainAxisSize: MainAxisSize.min, children: [
                    _openButton(target),
                    _closeButton(target),
                  ])
                : Column(children: [
                    Expanded(child: _closeButton(target)),
                    Expanded(child: _openButton(target)),
                  ])),
      ]),
      if (has)
        Align(
            alignment: Alignment.bottomCenter,
            child: ExcludeSemantics(
                child: BlocSelector<PlaybackViewModel, PlaybackState, double?>(
                    bloc: s.playback,
                    selector: (state) => state.busy
                        ? null
                        : state.duration <= 0
                            ? 0.0
                            : (state.position / state.duration).clamp(0.0, 1.0),
                    builder: (context, progress) => LinearProgressIndicator(
                        // Nothing runs on its own under reduced motion.
                        value: progress ??
                            (MediaQuery.disableAnimationsOf(context) ? 0 : null),
                        minHeight: 2,
                        color: StudioPalette.embedProgress,
                        backgroundColor: context.studio.border)))),
    ]);
  }

  Widget _openButton(double size) => _MiniAction(
      label: 'Open ARIA',
      icon: 'corners-out',
      size: size,
      glyph: 18,
      onPressed: widget.onOpen);

  Widget _closeButton(double size) => _MiniAction(
      label: 'Close player',
      icon: 'x',
      size: size,
      glyph: 18,
      onPressed: widget.onClose);

  /// The cover and the text open the app too. They are not a second Tab stop
  /// or screen reader button, because "Open ARIA" is one.
  Widget _song(BuildContext context) {
    final s = widget.s;
    final text = Theme.of(context).textTheme;
    final has = s.hasCurrent;
    final failed = has && s.playbackError;
    return InkWell(
        canRequestFocus: false,
        excludeFromSemantics: true,
        onTap: widget.onOpen,
        child: Row(children: [
          AspectRatio(
              aspectRatio: 1,
              child: ExcludeSemantics(
                  child: has
                      ? _PlayerCoverImage(song: s.current, pixels: 144)
                      : const ArtworkPlaceholder())),
          const SizedBox(width: Space.s12),
          Expanded(
              child: MergeSemantics(
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                Text(has ? s.current.title : 'Nothing playing',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall),
                Text(
                    failed
                        ? 'Playback failed'
                        : has
                            ? s.current.artist
                            : 'Open ARIA to pick a song',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall),
              ]))),
        ]));
  }
}

/// The label for screen readers. A tooltip would not fit the frame.
Widget _labelled(String label, VoidCallback? onTap, Widget button) => Semantics(
    container: true,
    button: true,
    enabled: onTap != null,
    label: label,
    onTap: onTap,
    excludeSemantics: true,
    child: button);

class _MiniAction extends StatelessWidget {
  const _MiniAction(
      {required this.label,
      required this.icon,
      required this.size,
      required this.onPressed,
      this.glyph = 20});
  final String label, icon;
  final double size, glyph;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Center(
      widthFactor: 1,
      child: _labelled(
          label,
          onPressed,
          IconButton(
              onPressed: onPressed,
              style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: EdgeInsets.zero,
                  minimumSize: Size.square(size),
                  maximumSize: Size.square(size)),
              icon: PhosphorAssetIcon(name: icon, size: glyph))));
}
