part of '../../app/app.dart';

/// Tells its builder whether the pointer is over it (or focus is inside it)
/// and whether the mouse or keyboard is the way in right now. Without
/// `desktopInput`, or on touch, [hovered] is always false and [pointer] is
/// false, so one tree serves both.
class HoverBuilder extends StatefulWidget {
  const HoverBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, bool hovered, bool pointer)
      builder;

  @override
  State<HoverBuilder> createState() => _HoverBuilderState();
}

class _HoverBuilderState extends State<HoverBuilder> {
  bool _hover = false;
  bool _focus = false;

  void _setHover(bool value) {
    if (_hover != value) setState(() => _hover = value);
  }

  void _setFocus(bool value) {
    if (_focus != value) setState(() => _focus = value);
  }

  @override
  Widget build(BuildContext context) {
    if (!Features.current.has(Feature.desktopInput)) {
      return widget.builder(context, false, false);
    }
    return ListenableBuilder(
        listenable: InputModality.instance,
        builder: (context, _) {
          final pointer = InputModality.instance.hasPointer;
          if (!pointer) return widget.builder(context, false, false);
          return MouseRegion(
              onEnter: (_) => _setHover(true),
              onExit: (_) => _setHover(false),
              child: Focus(
                  canRequestFocus: false,
                  skipTraversal: true,
                  onFocusChange: _setFocus,
                  child: widget.builder(context, _hover || _focus, true)));
        });
  }
}

/// Shows [reveal] over [child] while the pointer is over it or focus is
/// inside it. On touch, or when `desktopInput` is off, only [child] shows
/// and the touch gestures stay the way in.
class HoverReveal extends StatelessWidget {
  const HoverReveal({
    super.key,
    required this.child,
    required this.reveal,
    this.alignment = Alignment.centerRight,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final Widget reveal;
  final AlignmentGeometry alignment;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => HoverBuilder(
      builder: (context, hovered, pointer) => Stack(children: [
            child,
            if (hovered)
              Positioned.fill(
                  child: Padding(
                      padding: padding,
                      child: Align(alignment: alignment, child: reveal))),
          ]));
}

/// A horizontal shelf with desktop affordances: edge arrows while the
/// pointer is over it, mouse dragging, and wheel scrolling with Shift
/// (the default). [child] is a horizontal `ListView` or
/// `SingleChildScrollView` with `primary: true`, which makes it use the
/// controller this widget provides.
class ShelfScroller extends StatefulWidget {
  const ShelfScroller({super.key, required this.child});

  final Widget child;

  @override
  State<ShelfScroller> createState() => _ShelfScrollerState();
}

class _ShelfScrollerState extends State<ShelfScroller> {
  final ScrollController _controller = ScrollController();
  bool _hover = false;
  bool _canBack = false;
  bool _canForward = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _onMetrics(Notification notification) {
    if (notification is ScrollNotification ||
        notification is ScrollMetricsNotification) {
      final metrics = notification is ScrollNotification
          ? notification.metrics
          : (notification as ScrollMetricsNotification).metrics;
      if (metrics.axis == Axis.horizontal) {
        final back = metrics.pixels > metrics.minScrollExtent + 1;
        final forward = metrics.pixels < metrics.maxScrollExtent - 1;
        if (back != _canBack || forward != _canForward) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              setState(() {
                _canBack = back;
                _canForward = forward;
              });
            }
          });
        }
      }
    }
    return false;
  }

  void _page(int direction) {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    final step = position.viewportDimension * .8;
    unawaited(_controller.animateTo(
        (position.pixels + direction * step)
            .clamp(position.minScrollExtent, position.maxScrollExtent),
        duration: motionDuration(context, StudioMotion.navigation),
        curve: StudioMotion.enter));
  }

  @override
  Widget build(BuildContext context) {
    if (!Features.current.has(Feature.desktopInput)) return widget.child;
    return ListenableBuilder(
        listenable: InputModality.instance,
        builder: (context, _) {
          final inner = ScrollConfiguration(
              behavior: const ShelfScrollBehavior(),
              child: NotificationListener<Notification>(
                  onNotification: _onMetrics,
                  child: PrimaryScrollController(
                      controller: _controller,
                      scrollDirection: Axis.horizontal,
                      child: widget.child)));
          if (!InputModality.instance.hasPointer) return inner;
          return MouseRegion(
              onEnter: (_) => setState(() => _hover = true),
              onExit: (_) => setState(() => _hover = false),
              child: Stack(children: [
                inner,
                if (_hover && _canBack)
                  _ShelfArrow(
                      alignment: Alignment.centerLeft,
                      icon: 'caret-left',
                      tooltip: 'Scroll left',
                      onPressed: () => _page(-1)),
                if (_hover && _canForward)
                  _ShelfArrow(
                      alignment: Alignment.centerRight,
                      icon: 'caret-right',
                      tooltip: 'Scroll right',
                      onPressed: () => _page(1)),
              ]));
        });
  }
}

class _ShelfArrow extends StatelessWidget {
  const _ShelfArrow(
      {required this.alignment,
      required this.icon,
      required this.tooltip,
      required this.onPressed});
  final Alignment alignment;
  final String icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Positioned.fill(
      child: Align(
          alignment: alignment,
          child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: IconButton.filledTonal(
                  tooltip: tooltip,
                  visualDensity: VisualDensity.compact,
                  onPressed: onPressed,
                  icon: PhosphorAssetIcon(name: icon, size: 20)))));
}

/// Lets a mouse drag a song out of a row to a [SongDropTarget]. On touch,
/// or without `desktopInput`, it is just [child], so scrolling and long
/// presses keep their gestures.
class DraggableSong extends StatelessWidget {
  const DraggableSong({super.key, required this.song, required this.child});
  final Song song;
  final Widget child;

  @override
  Widget build(BuildContext context) => !Features.current
          .has(Feature.desktopInput)
      ? child
      : _MouseSongDrag(
          data: song,
          maxSimultaneousDrags: 1,
          dragAnchorStrategy: pointerDragAnchorStrategy,
          feedback: Material(
              color: Colors.transparent,
              child: DecoratedBox(
                  decoration: BoxDecoration(
                      color:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12)),
                  child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: Art(song: song, size: 32)),
                        const SizedBox(width: 8),
                        ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 220),
                            child: Text(song.title,
                                maxLines: 1, overflow: TextOverflow.ellipsis)),
                      ])))),
          childWhenDragging: Opacity(opacity: .5, child: child),
          child: child);
}

class _MouseSongDrag extends Draggable<Song> {
  const _MouseSongDrag({
    required super.data,
    required super.dragAnchorStrategy,
    required super.maxSimultaneousDrags,
    required super.feedback,
    required super.childWhenDragging,
    required super.child,
  });

  @override
  MultiDragGestureRecognizer createRecognizer(
          GestureMultiDragStartCallback onStart) =>
      ImmediateMultiDragGestureRecognizer(
          supportedDevices: {PointerDeviceKind.mouse},
          allowedButtonsFilter: (buttons) => buttons == kPrimaryMouseButton)
        ..onStart = onStart;
}

/// Takes songs dropped from a [DraggableSong]; outlines itself while one is
/// over it.
class SongDropTarget extends StatelessWidget {
  const SongDropTarget(
      {super.key, required this.onDrop, required this.child, this.radius = 16});
  final void Function(Song song) onDrop;
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) => DragTarget<Song>(
      onAcceptWithDetails: (details) => onDrop(details.data),
      builder: (context, candidates, rejected) => DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(
                  width: 2,
                  color: candidates.isEmpty
                      ? Colors.transparent
                      : Theme.of(context).colorScheme.primary)),
          child: child));
}

/// A horizontal shelf on touch and a wrapping grid in a desktop window.
///
/// A mouse wheel cannot move a sideways list, so on desktop the same items
/// lay out in rows that fill the width. Only [rows] rows show at first, with
/// a button for the rest. [itemBuilder] gets tight constraints in the grid.
///
/// In a guttered page the sideways shelf runs edge to edge with the gutter
/// inside it; the grid takes the gutter as padding ([EdgeToEdge]).
class AdaptiveShelf extends StatefulWidget implements EdgeToEdge {
  const AdaptiveShelf({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    required this.itemWidth,
    required this.heightFor,
    required this.shelfHeight,
    this.spacing = 12,
    this.rows = 2,
  });

  final int itemCount;
  final Widget Function(BuildContext context, int index) itemBuilder;

  /// The width an item has on the shelf; the grid uses it as the minimum.
  final double itemWidth;

  /// The height of an item given its width in the grid.
  final double Function(double width) heightFor;

  /// The height of the sideways shelf on touch.
  final double shelfHeight;
  final double spacing;

  /// Rows shown before "Show more".
  final int rows;

  @override
  State<AdaptiveShelf> createState() => _AdaptiveShelfState();
}

class _AdaptiveShelfState extends State<AdaptiveShelf> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    if (!Features.current.has(Feature.desktopLayouts)) return _shelf();
    if (_compact) return _compactShelf(context);
    return Gutter(child: _grid());
  }

  Widget _grid() {
    return LayoutBuilder(builder: (context, constraints) {
      final available = constraints.maxWidth;
      if (!available.isFinite) return _shelf();
      final spacing = widget.spacing;
      final columns =
          max(1, ((available + spacing) / (widget.itemWidth + spacing)).floor());
      final width = min(widget.itemWidth * 1.5,
          (available - spacing * (columns - 1)) / columns);
      final height = widget.heightFor(width);
      // Collapsed, show whole rows only: a lone item on the last row looks
      // broken. A short tail is dropped; a longer one sits behind the button.
      var collapsed = min(widget.itemCount, columns * widget.rows);
      if (collapsed > columns) collapsed = collapsed ~/ columns * columns;
      final hidden = widget.itemCount - collapsed;
      final overflow = hidden >= (columns + 1) ~/ 2;
      final shown = _expanded ? widget.itemCount : collapsed;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: spacing, runSpacing: spacing, children: [
          for (var i = 0; i < shown; i++)
            SizedBox(
                width: width,
                height: height,
                child: widget.itemBuilder(context, i)),
        ]),
        if (overflow)
          TextButton(
              key: const ValueKey('shelf-more'),
              onPressed: () => setState(() => _expanded = !_expanded),
              child: Text(_expanded
                  ? 'Show less'
                  : 'Show $hidden more')),
      ]);
    });
  }

  /// One sideways row of cards that fill the width, `gridColumns` of them
  /// at a time (docs/DESKTOP_COMPACT.md §3.2). Arrows and the wheel move it;
  /// the section's "Show all" opens the full list.
  Widget _compactShelf(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final tokens = DesktopTokens.of(context);
        final gutter = PageGutter.of(context);
        if (!constraints.maxWidth.isFinite) return _shelf();
        // The cards fill the width between the gutters at rest.
        final available = constraints.maxWidth - gutter * 2;
        final gap = tokens.gridGap - 8;
        final columns = tokens.gridColumns(available + 16);
        final width = (available - gap * (columns - 1)) / columns;
        return SizedBox(
            height: widget.heightFor(width),
            child: ShelfScroller(
                child: ListView.separated(
                    primary: true,
                    scrollDirection: Axis.horizontal,
                    padding: PageGutter.scrollPadding(context),
                    itemCount: widget.itemCount,
                    separatorBuilder: (_, __) => SizedBox(width: gap),
                    itemBuilder: (context, index) => SizedBox(
                        width: width,
                        child: widget.itemBuilder(context, index)))));
      });

  Widget _shelf() => SizedBox(
      height: widget.shelfHeight,
      child: ShelfScroller(
          child: ListView.separated(
              primary: true,
              scrollDirection: Axis.horizontal,
              padding: PageGutter.scrollPadding(context),
              itemCount: widget.itemCount,
              separatorBuilder: (_, __) => SizedBox(width: widget.spacing),
              itemBuilder: (context, index) => SizedBox(
                  width: widget.itemWidth,
                  child: widget.itemBuilder(context, index)))));
}

/// Chips and other small controls: one sideways row on touch, edge to edge
/// in a guttered page, and wrapped rows in a desktop window.
class ChipWrap extends StatelessWidget implements EdgeToEdge {
  const ChipWrap(
      {super.key, required this.children, this.spacing = 8, this.shelfKey});
  final List<Widget> children;
  final double spacing;
  final PageStorageKey<String>? shelfKey;

  @override
  Widget build(BuildContext context) {
    if (Features.current.has(Feature.desktopLayouts)) {
      return Gutter(
          child: Wrap(spacing: spacing, runSpacing: 8, children: children));
    }
    return ShelfScroller(
        child: SingleChildScrollView(
            key: shelfKey,
            primary: true,
            scrollDirection: Axis.horizontal,
            padding: PageGutter.scrollPadding(context),
            child: Row(children: [
              for (final (i, child) in children.indexed)
                Padding(
                    padding: EdgeInsets.only(
                        right: i == children.length - 1 ? 0 : spacing),
                    child: child),
            ])));
  }
}
