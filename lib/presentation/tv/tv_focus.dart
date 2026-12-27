part of '../../app/app.dart';

// The remote focus system (docs/TV.md §5.3–§5.5). Everything here is used
// only under Feature.tvInput; phones, tablets and desktop never build it.

/// The TV scale (docs/TV.md §5.5). A 1080p TV reports a 960 × 540 dp
/// canvas; [TvZoom] draws the TV interface at [zoom] of that, so screens lay
/// out on a 1920 × 1080 canvas.
abstract final class TvTokens {
  /// How much smaller than the TV's own scale the interface is drawn.
  static const zoom = 0.5;

  /// Overscan-safe margins: 5 % of the zoomed 1920 × 1080 canvas.
  /// Backgrounds bleed past them.
  static const safeHorizontal = 96.0;
  static const safeVertical = 54.0;
  static const safe =
      EdgeInsets.symmetric(horizontal: safeHorizontal, vertical: safeVertical);

  static const card = 168.0;
  static const cardGap = Space.s24;
  static const row = 64.0;
  static const rowArt = 48.0;
  static const railCollapsed = 72.0;
  static const railExpanded = 240.0;

  /// The focused element grows a little and gets an outline (D5).
  static const focusScale = 1.06;
  static const cardFocusScale = 1.08;
  static const focusOutline = 2.0;
  static const focusMilliseconds = 120;

  /// Holding select this long opens the item's actions instead.
  static const longSelect = Duration(milliseconds: 500);
}

/// Draws the TV interface at [TvTokens.zoom]: the child lays out on a canvas
/// 1 / zoom times the screen and is scaled down to fit, with the media
/// query (size, insets, pixel ratio) to match, so text stays sharp and
/// images decode at the size they are shown.
class TvZoom extends StatelessWidget {
  const TvZoom({super.key, required this.child, this.zoom = TvTokens.zoom});
  final Widget child;
  final double zoom;

  @override
  Widget build(BuildContext context) {
    if (zoom == 1) return child;
    final media = MediaQuery.of(context);
    final size = media.size / zoom;
    return FittedBox(
        fit: BoxFit.fill,
        alignment: Alignment.topLeft,
        child: SizedBox.fromSize(
            size: size,
            child: MediaQuery(
                data: media.copyWith(
                    size: size,
                    devicePixelRatio: media.devicePixelRatio * zoom,
                    padding: media.padding / zoom,
                    viewPadding: media.viewPadding / zoom,
                    viewInsets: media.viewInsets / zoom,
                    systemGestureInsets: media.systemGestureInsets / zoom),
                child: child)));
  }
}

/// Opens the focused item's actions: Menu, gamepad Y, or a long select.
class TvMenuIntent extends Intent {
  const TvMenuIntent();
}

/// Back from the remote's B / Esc keys (the system Back button arrives as a
/// route pop and needs no key).
class TvBackIntent extends Intent {
  const TvBackIntent();
}

bool _isSelectKey(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.select ||
    key == LogicalKeyboardKey.enter ||
    key == LogicalKeyboardKey.numpadEnter ||
    key == LogicalKeyboardKey.gameButtonA;

/// The remote key map (docs/TV.md §5.4), installed once at the app root
/// when [Feature.tvInput] is on. The root `FocusTraversalGroup` below it uses
/// [TvTraversalPolicy].
class TvKeyMap extends StatelessWidget {
  const TvKeyMap({super.key, required this.child});
  final Widget child;

  static const shortcuts = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.arrowUp):
        DirectionalFocusIntent(TraversalDirection.up),
    SingleActivator(LogicalKeyboardKey.arrowDown):
        DirectionalFocusIntent(TraversalDirection.down),
    SingleActivator(LogicalKeyboardKey.arrowLeft):
        DirectionalFocusIntent(TraversalDirection.left),
    SingleActivator(LogicalKeyboardKey.arrowRight):
        DirectionalFocusIntent(TraversalDirection.right),
    SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.gameButtonA): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.contextMenu): TvMenuIntent(),
    SingleActivator(LogicalKeyboardKey.gameButtonY): TvMenuIntent(),
    SingleActivator(LogicalKeyboardKey.gameButtonB): TvBackIntent(),
    SingleActivator(LogicalKeyboardKey.escape): TvBackIntent(),
  };

  @override
  Widget build(BuildContext context) => Shortcuts(
      shortcuts: shortcuts,
      child: Actions(actions: {
        TvBackIntent: CallbackAction<TvBackIntent>(onInvoke: (_) {
          final focused = FocusManager.instance.primaryFocus?.context;
          final navigator = focused == null ? null : Navigator.maybeOf(focused);
          unawaited(navigator?.maybePop());
          return null;
        }),
      }, child: child));
}

/// One actionable element on TV: focusable, activated on select release,
/// with an optional long-select or Menu action, the focus scale and outline
/// (D5), and scrolled fully into view whenever it gains focus.
class TvFocusable extends StatefulWidget {
  const TvFocusable({
    super.key,
    this.child,
    this.builder,
    required this.onSelect,
    this.onMenu,
    this.focusNode,
    this.autofocus = false,
    this.scale = TvTokens.focusScale,
    this.radius = Radii.control,
    this.label,
    this.outline = true,
    this.onFocusChange,
  }) : assert(child != null || builder != null);

  final Widget? child;

  /// Builds the content with the focus state, for elements that draw focus
  /// themselves (a card outlines only its artwork and raises its label).
  final Widget Function(BuildContext context, bool focused)? builder;
  final VoidCallback? onSelect;

  /// Draws the outline around the whole element. Off when [builder] draws
  /// its own.
  final bool outline;
  final ValueChanged<bool>? onFocusChange;

  /// Item actions: Menu, gamepad Y or a long select.
  final VoidCallback? onMenu;
  final FocusNode? focusNode;
  final bool autofocus;
  final double scale;
  final double radius;

  /// Read by screen readers when the child has no text of its own.
  final String? label;

  @override
  State<TvFocusable> createState() => _TvFocusableState();
}

class _TvFocusableState extends State<TvFocusable> {
  bool _focused = false;
  bool _pressed = false;
  bool _longFired = false;
  Timer? _longTimer;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!_isSelectKey(event.logicalKey)) return KeyEventResult.ignored;
    // Android activates on release; holding opens the actions instead.
    if (event is KeyDownEvent) {
      _pressed = true;
      _longFired = false;
      _longTimer?.cancel();
      final menu = widget.onMenu;
      if (menu != null) {
        _longTimer = Timer(TvTokens.longSelect, () {
          if (!mounted || !_pressed) return;
          _longFired = true;
          menu();
        });
      }
      return KeyEventResult.handled;
    }
    if (event is KeyRepeatEvent) return KeyEventResult.handled;
    if (event is KeyUpEvent) {
      _longTimer?.cancel();
      final activate = _pressed && !_longFired;
      _pressed = false;
      _longFired = false;
      if (activate) widget.onSelect?.call();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _longTimer?.cancel();
    super.dispose();
  }

  void _onFocusChange(bool focused) {
    setState(() => _focused = focused);
    widget.onFocusChange?.call(focused);
    if (!focused) {
      _pressed = false;
      _longTimer?.cancel();
      return;
    }
    // Never leave focus off screen (docs/TV.md §5.3).
    unawaited(Scrollable.ensureVisible(context,
        alignment: .5,
        duration: motionDuration(context, TvTokens.focusMilliseconds),
        curve: StudioMotion.standard));
  }

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    final duration = motionDuration(context, TvTokens.focusMilliseconds);
    return Semantics(
        button: true,
        focusable: true,
        focused: _focused,
        label: widget.label,
        onTap: widget.onSelect,
        child: Actions(
            actions: {
              ActivateIntent: CallbackAction<ActivateIntent>(
                  onInvoke: (_) => widget.onSelect?.call()),
              if (widget.onMenu != null)
                TvMenuIntent: CallbackAction<TvMenuIntent>(
                    onInvoke: (_) => widget.onMenu?.call()),
            },
            child: Focus(
                focusNode: widget.focusNode,
                autofocus: widget.autofocus,
                onKeyEvent: _onKey,
                onFocusChange: _onFocusChange,
                // Touch still works where the TV shell was asked for on a
                // touch screen (Interface: TV).
                child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onSelect,
                    onLongPress: widget.onMenu,
                    child: AnimatedScale(
                        scale: _focused ? widget.scale : 1,
                        duration: duration,
                        curve: StudioMotion.standard,
                        child: AnimatedContainer(
                            duration: duration,
                            curve: StudioMotion.standard,
                            foregroundDecoration: widget.outline
                                ? BoxDecoration(
                                    borderRadius:
                                        BorderRadius.circular(widget.radius),
                                    border: Border.all(
                                        width: TvTokens.focusOutline,
                                        color: _focused
                                            ? ink
                                            : ink.withValues(alpha: 0)))
                                : null,
                            child: widget.builder?.call(context, _focused) ??
                                widget.child))))));
  }
}

/// A part of a TV screen that focus moves into and out of as one: the rail,
/// a shelf, the player transport, a panel. It remembers the child that was
/// focused last and gives focus back to it on the way in (docs/TV.md §5.3).
class TvRegion extends StatefulWidget {
  const TvRegion({super.key, required this.child, this.debugLabel});
  final Widget child;
  final String? debugLabel;

  @override
  State<TvRegion> createState() => _TvRegionState();
}

class _TvRegionState extends State<TvRegion> {
  late final FocusNode _node = FocusNode(
      debugLabel: widget.debugLabel ?? 'TvRegion',
      skipTraversal: true,
      canRequestFocus: false);
  FocusNode? _last;

  @override
  void initState() {
    super.initState();
    TvTraversalPolicy._regions[_node] = this;
    FocusManager.instance.addListener(_remember);
  }

  void _remember() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus != null && focus != _node && focus.ancestors.contains(_node)) {
      _last = focus;
    }
  }

  /// The child to focus on the way in, if it is still on screen.
  FocusNode? get remembered {
    final last = _last;
    if (last == null || last.context == null || !last.canRequestFocus) {
      return null;
    }
    return last.ancestors.contains(_node) ? last : null;
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_remember);
    TvTraversalPolicy._regions.remove(_node);
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Focus(focusNode: _node, child: widget.child);
}

/// Row-and-column traversal for TV (docs/TV.md §5.3). Inside a [TvRegion],
/// arrows move to the nearest element in that direction. At its edge they
/// move to the nearest region beside it and land on the element focused
/// there last, or else the one in the same column (up/down) or row
/// (left/right). Outside regions it behaves like Flutter's directional
/// policy.
class TvTraversalPolicy extends ReadingOrderTraversalPolicy {
  TvTraversalPolicy({super.requestFocusCallback});

  static final Map<FocusNode, _TvRegionState> _regions = {};

  static _TvRegionState? _regionOf(FocusNode node) {
    for (final ancestor in node.ancestors) {
      final region = _regions[ancestor];
      if (region != null) return region;
    }
    return null;
  }

  static bool _ahead(Rect from, Rect to, TraversalDirection direction) =>
      switch (direction) {
        TraversalDirection.up => to.bottom <= from.top + 1,
        TraversalDirection.down => to.top >= from.bottom - 1,
        TraversalDirection.left => to.right <= from.left + 1,
        TraversalDirection.right => to.left >= from.right - 1,
      };

  /// How far [value] lies outside [low]–[high]; zero inside.
  static double _outside(double value, double low, double high) =>
      value < low ? low - value : (value > high ? value - high : 0);

  static bool _overlapsAcross(Rect a, Rect b, TraversalDirection direction) =>
      _vertical(direction)
          ? a.left < b.right - 1 && b.left < a.right - 1
          : a.top < b.bottom - 1 && b.top < a.bottom - 1;

  static bool _vertical(TraversalDirection direction) =>
      direction == TraversalDirection.up ||
      direction == TraversalDirection.down;

  /// Distance along [direction], then off its axis: a node in the same
  /// column beats a closer one off to the side.
  static double _score(Rect from, Rect to, TraversalDirection direction) {
    final vertical = _vertical(direction);
    final along = vertical
        ? (to.center.dy - from.center.dy).abs()
        : (to.center.dx - from.center.dx).abs();
    final across = vertical
        ? (to.center.dx - from.center.dx).abs()
        : (to.center.dy - from.center.dy).abs();
    return along + across * 2;
  }

  static FocusNode? _best(
      Iterable<FocusNode> nodes, Rect from, TraversalDirection direction) {
    FocusNode? best;
    var bestScore = double.infinity;
    for (final node in nodes) {
      final rect = node.rect;
      if (!_ahead(from, rect, direction)) continue;
      final score = _score(from, rect, direction);
      if (score < bestScore) {
        bestScore = score;
        best = node;
      }
    }
    return best;
  }

  @override
  bool inDirection(FocusNode currentNode, TraversalDirection direction) {
    final scope = currentNode.nearestScope;
    if (scope == null) return super.inDirection(currentNode, direction);
    final from = currentNode.rect;
    final region = _regionOf(currentNode);
    if (region == null) return super.inDirection(currentNode, direction);
    final inside =
        region._node.traversalDescendants.where((node) => node != currentNode);
    final near = _best(inside, from, direction);
    if (near != null) {
      _focus(near, direction);
      return true;
    }
    // At the region's edge: the nearest other region in this scope.
    final edge = region._node.rect;
    _TvRegionState? next;
    var nextScore = double.infinity;
    for (final entry in _regions.entries) {
      final node = entry.key;
      if (entry.value == region || node.context == null) continue;
      if (node.nearestScope != scope) continue;
      // Not a region that holds this one, like a page around a shelf.
      if (currentNode.ancestors.contains(node)) continue;
      if (node.traversalDescendants.isEmpty) continue;
      if (!_ahead(edge, node.rect, direction) &&
          !_ahead(from, node.rect, direction)) {
        continue;
      }
      // Rows stack and columns sit side by side: up and down only reach a
      // region that shares some width, left and right one that shares some
      // height. The top of the rail never jumps to a chip in the far corner.
      if (!_overlapsAcross(edge, node.rect, direction)) continue;
      final score = _score(from, node.rect, direction);
      if (score < nextScore) {
        nextScore = score;
        next = entry.value;
      }
    }
    // Nothing beside this region: focus stays (an edge of the screen).
    if (next == null) return false;
    final target = next.remembered ??
        _nearestOnAxis(next._node.traversalDescendants, from, direction,
            area: next._node.rect);
    if (target == null) return false;
    _focus(target, direction);
    return true;
  }

  /// The element of a region in the same column (up/down) or row
  /// (left/right) as [from]. An element wider (or taller) than half the
  /// region, like a search field above a shelf, enters at its start edge:
  /// the first card, not the one under its centre.
  static FocusNode? _nearestOnAxis(
      Iterable<FocusNode> nodes, Rect from, TraversalDirection direction,
      {required Rect area}) {
    FocusNode? best;
    var bestDistance = double.infinity;
    final vertical = _vertical(direction);
    final anchor = vertical
        ? (from.width > area.width / 2 ? from.left : from.center.dx)
        : (from.height > area.height / 2 ? from.top : from.center.dy);
    for (final node in nodes) {
      // Off the axis first, measured to the element's span so cards of
      // different heights count as one row; then the nearest along it (the
      // first card of a row, not one at its far end).
      final rect = node.rect;
      final distance = vertical
          ? _outside(anchor, rect.left, rect.right) +
              (rect.center.dy - from.center.dy).abs() * .01
          : _outside(anchor, rect.top, rect.bottom) +
              (rect.center.dx - from.center.dx).abs() * .01;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = node;
      }
    }
    return best;
  }

  void _focus(FocusNode node, TraversalDirection direction) {
    requestFocusCallback(node,
        alignmentPolicy: switch (direction) {
          TraversalDirection.up ||
          TraversalDirection.left =>
            ScrollPositionAlignmentPolicy.keepVisibleAtStart,
          TraversalDirection.down ||
          TraversalDirection.right =>
            ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        });
  }
}

/// A horizontal lazy row of cards that owns left and right (docs/TV.md
/// §5.3): it moves by index and scrolls to build the next card before
/// focusing it, so the last card is always reachable. Up and down leave it
/// through [TvTraversalPolicy], which keeps the column.
class TvShelf extends StatefulWidget {
  const TvShelf({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.itemExtent = TvTokens.card + TvTokens.cardGap,
    this.height = TvTokens.card + 64,
    this.padding =
        const EdgeInsets.symmetric(horizontal: TvTokens.safeHorizontal),
    this.debugLabel,
  });

  final int itemCount;

  /// Builds card [index]; put [focusNode] on its [TvFocusable].
  final Widget Function(BuildContext context, int index, FocusNode focusNode)
      itemBuilder;

  /// Card width plus the gap: every card is this wide.
  final double itemExtent;
  final double height;

  /// Room at the ends; cards scale on focus and need it.
  final EdgeInsets padding;
  final String? debugLabel;

  @override
  State<TvShelf> createState() => _TvShelfState();
}

class _TvShelfState extends State<TvShelf> {
  final _controller = ScrollController();
  final Map<int, FocusNode> _nodes = {};

  FocusNode _nodeFor(int index) => _nodes.putIfAbsent(index,
      () => FocusNode(debugLabel: '${widget.debugLabel ?? 'shelf'}#$index'));

  int? get _focusedIndex {
    for (final entry in _nodes.entries) {
      if (entry.value.hasPrimaryFocus) return entry.key;
    }
    return null;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final step = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowRight => 1,
      LogicalKeyboardKey.arrowLeft => -1,
      _ => 0,
    };
    final index = _focusedIndex;
    if (step == 0 || index == null) return KeyEventResult.ignored;
    final target = index + step;
    // Past either end: let the policy move to the region beside (the rail).
    if (target < 0 || target >= widget.itemCount) return KeyEventResult.ignored;
    _focusIndex(target);
    return KeyEventResult.handled;
  }

  void _focusIndex(int index) {
    final node = _nodes[index];
    if (node != null && node.context != null) {
      node.requestFocus();
      return;
    }
    // Not built yet: scroll it into the viewport, then focus it.
    if (_controller.hasClients) {
      final position = _controller.position;
      final offset = (index * widget.itemExtent -
              (position.viewportDimension - widget.itemExtent) / 2)
          .clamp(position.minScrollExtent, position.maxScrollExtent);
      _controller.jumpTo(offset);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _nodes[index]?.requestFocus();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TvRegion(
      debugLabel: widget.debugLabel,
      child: Focus(
          skipTraversal: true,
          canRequestFocus: false,
          onKeyEvent: _onKey,
          child: SizedBox(
              height: widget.height,
              child: ListView.builder(
                  controller: _controller,
                  scrollDirection: Axis.horizontal,
                  padding: widget.padding,
                  itemExtent: widget.itemExtent,
                  itemCount: widget.itemCount,
                  itemBuilder: (context, index) => Padding(
                      padding: const EdgeInsets.only(right: TvTokens.cardGap),
                      child: widget.itemBuilder(
                          context, index, _nodeFor(index)))))));
}

/// Outlines the focused node with its debug label (debug builds, run with
/// `--dart-define=ARIA_TV_FOCUS_DEBUG=true`). Essential on a real TV.
class TvFocusDebug extends StatelessWidget {
  const TvFocusDebug({super.key, required this.child});
  final Widget child;

  static const enabled =
      kDebugMode && bool.fromEnvironment('ARIA_TV_FOCUS_DEBUG');

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return Stack(children: [
      child,
      IgnorePointer(
          child: ListenableBuilder(
              listenable: FocusManager.instance,
              builder: (context, _) {
                final focus = FocusManager.instance.primaryFocus;
                if (focus == null || focus.context == null) {
                  return const SizedBox.shrink();
                }
                final rect = focus.rect;
                final region = TvTraversalPolicy._regionOf(focus);
                return Stack(children: [
                  Positioned.fromRect(
                      rect: rect,
                      child: DecoratedBox(
                          decoration: BoxDecoration(
                              border: Border.all(
                                  color: Theme.of(context).colorScheme.error,
                                  width: 2)))),
                  Positioned(
                      left: rect.left,
                      top: max(0, rect.top - 18),
                      child: ColoredBox(
                          color: Theme.of(context).colorScheme.error,
                          child: Text(
                              '${focus.debugLabel ?? '?'}'
                              '${region == null ? '' : ' · ${region._node.debugLabel}'}',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onError)))),
                ]);
              })),
    ]);
  }
}
