part of '../../app/app.dart';

// The TV building blocks (docs/TV.md §5.5–§5.6): type, cards, rows,
// buttons, grids and the side panel. Built only while the TV shell shows.

/// The TV type scale for the 960 × 540 dp canvas (docs/TV.md §5.5): display
/// 40, title 28, section 22, body 18, meta 15. Manrope headings, Inter UI,
/// from the theme.
abstract final class TvType {
  static TextStyle display(BuildContext context) =>
      _sized(Theme.of(context).textTheme.displaySmall, 40, FontWeight.w700);
  static TextStyle title(BuildContext context) =>
      _sized(Theme.of(context).textTheme.headlineMedium, 28, FontWeight.w700);
  static TextStyle section(BuildContext context) =>
      _sized(Theme.of(context).textTheme.titleLarge, 22, FontWeight.w700);
  static TextStyle body(BuildContext context) =>
      _sized(Theme.of(context).textTheme.bodyLarge, 18, FontWeight.w500);
  static TextStyle meta(BuildContext context) =>
      _sized(Theme.of(context).textTheme.bodyMedium, 15, FontWeight.w500)
          .copyWith(color: context.studio.foregroundSecondary);

  static TextStyle _sized(TextStyle? style, double size, FontWeight weight) =>
      (style ?? const TextStyle())
          .copyWith(fontSize: size, fontWeight: weight, height: 1.25);
}

/// Focuses the element nearest the top left inside [root]: a screen's
/// initial focus (docs/TV.md §5.3). Returns false when there is none yet.
bool tvFocusFirst(FocusNode root) {
  FocusNode? best;
  for (final node in root.traversalDescendants) {
    if (!node.canRequestFocus || node.context == null) continue;
    final rect = node.rect;
    if (best == null ||
        rect.top < best.rect.top - 1 ||
        (rect.top - best.rect.top).abs() <= 1 && rect.left < best.rect.left) {
      best = node;
    }
  }
  best?.requestFocus();
  return best != null;
}

/// Gives the first element inside [child] focus once it is built, unless
/// something in the same scope already has it.
class TvInitialFocus extends StatefulWidget {
  const TvInitialFocus({super.key, required this.child, this.force = false});
  final Widget child;

  /// Take focus even when the scope already has a focused element.
  final bool force;

  @override
  State<TvInitialFocus> createState() => _TvInitialFocusState();
}

class _TvInitialFocusState extends State<TvInitialFocus> {
  final _node = FocusNode(
      skipTraversal: true,
      canRequestFocus: false,
      debugLabel: 'TvInitialFocus');

  @override
  void initState() {
    super.initState();
    _schedule(widget.force, 8);
  }

  void _schedule(bool force, int attempts) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final scope = _node.nearestScope;
        final focused = scope?.focusedChild;
        if (!force && focused != null && focused.context != null) return;
        // Content can arrive a frame or two later (a feed, a page load).
        if (!tvFocusFirst(_node) && attempts > 0) {
          _schedule(force, attempts - 1);
        }
      });

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Focus(focusNode: _node, child: widget.child);
}

/// A shelf card (docs/TV.md §5.5): 168 dp artwork, title and a line under
/// it. Focus outlines the artwork and raises the title to full contrast.
class TvCard extends StatelessWidget {
  const TvCard({
    super.key,
    this.song,
    required this.title,
    this.subtitle = '',
    required this.onSelect,
    this.onMenu,
    this.focusNode,
    this.autofocus = false,
    this.circle = false,
    this.icon,
    this.artworkUrl,
  });

  /// The artwork's song; null for a card that shows [icon] or [artworkUrl].
  final Song? song;
  final String title, subtitle;
  final VoidCallback? onSelect;
  final VoidCallback? onMenu;
  final FocusNode? focusNode;
  final bool autofocus;

  /// Artists are circles.
  final bool circle;
  final String? icon;
  final String? artworkUrl;

  @override
  Widget build(BuildContext context) {
    final studio = context.studio;
    final radius = artworkRadius(TvTokens.card);
    final art = song != null
        ? Art(song: song!, size: TvTokens.card)
        : artworkUrl != null
            ? Art(
                song: Song('art:$artworkUrl', title, subtitle, '', 0,
                    artworkUrl: artworkUrl),
                size: TvTokens.card)
            : ColoredBox(
                color: studio.surfaceInteractive,
                child: Center(
                    child: PhosphorAssetIcon(
                        name: icon ?? 'music-notes', size: 40)));
    final duration = motionDuration(context, TvTokens.focusMilliseconds);
    return SizedBox(
        width: TvTokens.card,
        child: TvFocusable(
            focusNode: focusNode,
            autofocus: autofocus,
            onSelect: onSelect,
            onMenu: onMenu,
            outline: false,
            scale: TvTokens.cardFocusScale,
            label: subtitle.isEmpty ? title : '$title, $subtitle',
            builder: (context, focused) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedContainer(
                          duration: duration,
                          curve: StudioMotion.standard,
                          width: TvTokens.card,
                          height: TvTokens.card,
                          foregroundDecoration: BoxDecoration(
                              shape:
                                  circle ? BoxShape.circle : BoxShape.rectangle,
                              borderRadius:
                                  circle ? null : BorderRadius.circular(radius),
                              border: Border.all(
                                  width: TvTokens.focusOutline,
                                  color: focused
                                      ? studio.foreground
                                      : studio.foreground
                                          .withValues(alpha: 0))),
                          child: circle
                              ? ClipOval(child: art)
                              : ClipRRect(
                                  borderRadius: BorderRadius.circular(radius),
                                  child: art)),
                      const SizedBox(height: Space.s8),
                      Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TvType.body(context).copyWith(
                              color: focused
                                  ? studio.foreground
                                  : studio.foregroundSecondary)),
                      if (subtitle.isNotEmpty)
                        Text(subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TvType.meta(context)
                                .copyWith(color: studio.foregroundMuted)),
                    ])));
  }
}

/// A song row (docs/TV.md §5.5): 64 dp with 48 dp artwork. Rows grow less
/// than cards on focus, because they span the screen.
class TvRow extends StatelessWidget {
  const TvRow({
    super.key,
    required this.song,
    required this.onSelect,
    this.onMenu,
    this.focusNode,
    this.autofocus = false,
    this.number,
    this.playing = false,
    this.liked = false,
    this.subtitle,
  });

  final Song song;
  final VoidCallback? onSelect;
  final VoidCallback? onMenu;
  final FocusNode? focusNode;
  final bool autofocus;
  final int? number;
  final bool playing, liked;
  final String? subtitle;

  static const focusScale = 1.02;

  @override
  Widget build(BuildContext context) {
    final studio = context.studio;
    final duration = motionDuration(context, TvTokens.focusMilliseconds);
    final line = subtitle ?? song.artist;
    return TvFocusable(
        focusNode: focusNode,
        autofocus: autofocus,
        onSelect: onSelect,
        onMenu: onMenu,
        scale: focusScale,
        radius: Radii.control,
        label: '${song.title}, ${song.artist}',
        builder: (context, focused) => AnimatedContainer(
            duration: duration,
            curve: StudioMotion.standard,
            height: TvTokens.row,
            padding: const EdgeInsets.symmetric(horizontal: Space.s12),
            decoration: BoxDecoration(
                color: focused ? studio.surfaceInteractive : null,
                borderRadius: BorderRadius.circular(Radii.control)),
            child: Row(children: [
              if (number != null)
                SizedBox(
                    width: 36,
                    child: playing
                        ? const PhosphorAssetIcon(name: 'waveform', size: 20)
                        : Text('$number',
                            style: TvType.meta(context)
                                .copyWith(fontFeatures: StudioFonts.tabular))),
              ClipRRect(
                  borderRadius:
                      BorderRadius.circular(artworkRadius(TvTokens.rowArt)),
                  child: Art(song: song, size: TvTokens.rowArt)),
              const SizedBox(width: Space.s16),
              Expanded(
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(song.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TvType.body(context).copyWith(
                            color: focused || playing
                                ? studio.foreground
                                : studio.foregroundSecondary)),
                    if (line.isNotEmpty)
                      Text(line,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TvType.meta(context)),
                  ])),
              if (liked) ...[
                const PhosphorAssetIcon(name: 'heart-fill', size: 20),
                const SizedBox(width: Space.s16),
              ],
              if (song.duration > 0)
                Text(formatSongDuration(song.duration),
                    style: TvType.meta(context)
                        .copyWith(fontFeatures: StudioFonts.tabular)),
            ])));
  }
}

/// A pill button. Focus inverts it (the action colour), so the focused
/// button reads from across a room; [selected] marks the current choice.
class TvButton extends StatelessWidget {
  const TvButton({
    super.key,
    required this.label,
    this.icon,
    required this.onSelect,
    this.focusNode,
    this.autofocus = false,
    this.selected = false,
    this.iconOnly = false,
    this.onFocusChange,
  });

  final String label;
  final String? icon;
  final VoidCallback? onSelect;
  final FocusNode? focusNode;
  final bool autofocus, selected;

  /// A round icon button; [label] is read by screen readers.
  final bool iconOnly;
  final ValueChanged<bool>? onFocusChange;

  static const height = 48.0;

  @override
  Widget build(BuildContext context) {
    final studio = context.studio;
    final duration = motionDuration(context, TvTokens.focusMilliseconds);
    return TvFocusable(
        focusNode: focusNode,
        autofocus: autofocus,
        onSelect: onSelect,
        onFocusChange: onFocusChange,
        outline: false,
        label: label,
        builder: (context, focused) {
          final ink = focused ? studio.onAction : studio.foreground;
          return AnimatedContainer(
              duration: duration,
              curve: StudioMotion.standard,
              height: height,
              width: iconOnly ? height : null,
              padding: iconOnly
                  ? EdgeInsets.zero
                  : const EdgeInsets.symmetric(horizontal: Space.s20),
              decoration: BoxDecoration(
                  color: focused ? studio.action : studio.surfaceInteractive,
                  borderRadius: BorderRadius.circular(height / 2),
                  border: Border.all(
                      width: TvTokens.focusOutline,
                      color: selected && !focused
                          ? studio.foreground
                          : studio.foreground.withValues(alpha: 0))),
              // A button in a bounded column truncates its label; one in a
              // row takes the label's width.
              child: LayoutBuilder(builder: (context, box) {
                final text = Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TvType.body(context).copyWith(color: ink));
                return Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (icon != null)
                        PhosphorAssetIcon(
                            name: icon!, size: 22, color: ink, fixed: true),
                      if (icon != null && !iconOnly)
                        const SizedBox(width: Space.s8),
                      if (!iconOnly)
                        box.hasBoundedWidth ? Flexible(child: text) : text,
                    ]);
              }));
        });
  }
}

/// A section heading above a shelf or list.
class TvSectionTitle extends StatelessWidget {
  const TvSectionTitle(this.text, {super.key, this.hint = ''});
  final String text, hint;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: Space.s4),
      child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(text, style: TvType.section(context)),
            if (hint.isNotEmpty) ...[
              const SizedBox(width: Space.s12),
              Flexible(
                  child: Text(hint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TvType.meta(context))),
            ],
          ]));
}

/// A titled shelf of song cards: select plays the song with the shelf as its
/// queue, Menu opens its actions, and the last card opens the whole list.
class TvSongShelf extends StatelessWidget {
  const TvSongShelf({
    super.key,
    required this.s,
    required this.title,
    required this.tracks,
    this.hint = '',
    this.onViewAll,
    this.source,
  });

  final MusicSession s;
  final String title, hint;
  final List<Song> tracks;
  final VoidCallback? onViewAll;
  final QueueSource? source;

  @override
  Widget build(BuildContext context) {
    if (tracks.isEmpty) return const SizedBox.shrink();
    final more = onViewAll != null;
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: TvShell.gutter),
              child: TvSectionTitle(title, hint: hint)),
          TvShelf(
              debugLabel: title,
              padding: TvShell.shelfPadding,
              height: TvShell.shelfHeight,
              itemCount: tracks.length + (more ? 1 : 0),
              itemBuilder: (context, index, node) {
                if (index == tracks.length) {
                  return TvCard(
                      focusNode: node,
                      title: 'View all',
                      subtitle: title,
                      icon: 'list-bullets',
                      onSelect: onViewAll);
                }
                final song = tracks[index];
                return TvCard(
                    focusNode: node,
                    song: song,
                    title: song.title,
                    subtitle: song.artist,
                    onSelect: () => s.playFromCollection(song, tracks,
                        source: source ?? QueueSource('Home', title)),
                    onMenu: () => showTvTrackActions(context, s, song));
              }),
        ]);
  }
}

/// A titled shelf of albums, playlists and artists.
class TvCollectionShelf extends StatelessWidget {
  const TvCollectionShelf(
      {super.key, required this.s, required this.title, required this.items});
  final MusicSession s;
  final String title;
  final List<CollectionPreview> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: TvShell.gutter),
              child: TvSectionTitle(title)),
          TvShelf(
              debugLabel: title,
              padding: TvShell.shelfPadding,
              height: TvShell.shelfHeight,
              itemCount: items.length,
              itemBuilder: (context, index, node) {
                final item = items[index];
                final cover = item.coverTrack ?? item.tracks.firstOrNull;
                return TvCard(
                    focusNode: node,
                    song: item.artworkUrl == null ? cover : null,
                    artworkUrl: item.artworkUrl,
                    title: item.title,
                    subtitle: item.hint.isEmpty ? item.kind : item.hint,
                    circle: item.kind == 'Artist',
                    icon: item.kind == 'Artist' ? 'user' : 'vinyl-record',
                    onSelect: () => openCollectionPreview(context, s, item));
              }),
        ]);
  }
}

/// How many shelf cards fit across [width] with [spacing] between them.
int tvGridColumns(double width, {double spacing = Space.s16}) =>
    max(1, ((width + spacing) / (TvTokens.card + spacing)).floor());

/// A vertical list or grid that owns the arrows inside it (docs/TV.md §5.3
/// `TvGrid`): it moves by index and scrolls to build the target first, so
/// every item is reachable. At its edges the arrows go to the region beside.
class TvGrid extends StatefulWidget {
  const TvGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    required this.mainExtent,
    this.columns = 1,
    this.spacing = Space.s8,
    this.padding = EdgeInsets.zero,
    this.onNearEnd,
    this.debugLabel,
  });

  final int itemCount, columns;
  final Widget Function(BuildContext context, int index, FocusNode focusNode)
      itemBuilder;

  /// Each item's height; rows are [mainExtent] + [spacing] apart.
  final double mainExtent;
  final double spacing;
  final EdgeInsets padding;

  /// Called when focus nears the end, to load the next page.
  final VoidCallback? onNearEnd;
  final String? debugLabel;

  @override
  State<TvGrid> createState() => _TvGridState();
}

class _TvGridState extends State<TvGrid> {
  final _controller = ScrollController();
  final Map<int, FocusNode> _nodes = {};

  FocusNode _nodeFor(int index) => _nodes.putIfAbsent(index, () {
        final node =
            FocusNode(debugLabel: '${widget.debugLabel ?? 'grid'}#$index');
        node.addListener(() {
          if (node.hasPrimaryFocus) _focused(index);
        });
        return node;
      });

  void _focused(int index) {
    if (index >= widget.itemCount - widget.columns * 3) {
      widget.onNearEnd?.call();
    }
  }

  int? get _focusedIndex {
    for (final entry in _nodes.entries) {
      if (entry.value.hasPrimaryFocus) return entry.key;
    }
    return null;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final index = _focusedIndex;
    if (index == null) return KeyEventResult.ignored;
    final columns = widget.columns;
    final column = index % columns;
    final target = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft => column == 0 ? null : index - 1,
      LogicalKeyboardKey.arrowRight => column == columns - 1 ? null : index + 1,
      LogicalKeyboardKey.arrowUp => index - columns,
      LogicalKeyboardKey.arrowDown =>
        // The last row may be short: land on its last item.
        index ~/ columns < (widget.itemCount - 1) ~/ columns
            ? min(index + columns, widget.itemCount - 1)
            : null,
      _ => null,
    };
    if (target == null || target < 0 || target >= widget.itemCount) {
      return KeyEventResult.ignored;
    }
    _focusIndex(target);
    return KeyEventResult.handled;
  }

  void _focusIndex(int index) {
    final node = _nodes[index];
    if (node != null && node.context != null) {
      node.requestFocus();
      return;
    }
    if (_controller.hasClients) {
      final position = _controller.position;
      final extent = widget.mainExtent + widget.spacing;
      final offset = ((index ~/ widget.columns) * extent -
              (position.viewportDimension - extent) / 2)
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
  Widget build(BuildContext context) {
    Widget item(BuildContext context, int index) =>
        widget.itemBuilder(context, index, _nodeFor(index));
    return TvRegion(
        debugLabel: widget.debugLabel,
        child: Focus(
            skipTraversal: true,
            canRequestFocus: false,
            onKeyEvent: _onKey,
            child: widget.columns == 1
                ? ListView.builder(
                    controller: _controller,
                    padding: widget.padding,
                    itemExtent: widget.mainExtent + widget.spacing,
                    itemCount: widget.itemCount,
                    itemBuilder: (context, index) => Padding(
                        padding: EdgeInsets.only(bottom: widget.spacing),
                        child: item(context, index)))
                : GridView.builder(
                    controller: _controller,
                    padding: widget.padding,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: widget.columns,
                        mainAxisExtent: widget.mainExtent,
                        mainAxisSpacing: widget.spacing,
                        crossAxisSpacing: widget.spacing),
                    itemCount: widget.itemCount,
                    itemBuilder: item)));
  }
}

/// Opens [builder] in a panel at the right (docs/TV.md §5.6 `tvPanel`):
/// focus stays inside, Back closes it, and focus goes back to the element
/// that opened it.
Future<T?> showTvPanel<T>(BuildContext context,
    {String? title, required WidgetBuilder builder, double width = 420}) {
  final studio = context.studio;
  return Navigator.of(context).push(PageRouteBuilder<T>(
      opaque: false,
      barrierDismissible: true,
      barrierColor: studio.scrim,
      barrierLabel: 'Close',
      transitionDuration: motionDuration(context, StudioMotion.state),
      reverseTransitionDuration: motionDuration(context, StudioMotion.state),
      transitionsBuilder: (context, animation, _, child) => SlideTransition(
          position: Tween(begin: const Offset(.08, 0), end: Offset.zero)
              .animate(CurvedAnimation(
                  parent: animation, curve: StudioMotion.enter)),
          child: FadeTransition(opacity: animation, child: child)),
      pageBuilder: (context, _, __) => Align(
          alignment: Alignment.centerRight,
          child: Material(
              color: context.studio.surfaceElevated,
              child: SizedBox(
                  width: width,
                  height: double.infinity,
                  child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                          Space.s32,
                          TvTokens.safeVertical,
                          TvTokens.safeHorizontal,
                          TvTokens.safeVertical),
                      child: TvInitialFocus(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                            if (title != null) ...[
                              Text(title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TvType.section(context)),
                              const SizedBox(height: Space.s16),
                            ],
                            Expanded(child: Builder(builder: builder)),
                          ]))))))));
}

/// A list of actions in a [showTvPanel]: select closes the panel and runs
/// the action.
class TvActionList extends StatelessWidget {
  const TvActionList({super.key, required this.actions});
  final List<TrackAction> actions;

  @override
  Widget build(BuildContext context) => TvGrid(
      debugLabel: 'actions',
      itemCount: actions.length,
      mainExtent: 52,
      spacing: Space.s4,
      itemBuilder: (context, index, node) {
        final action = actions[index];
        return TvFocusable(
            focusNode: node,
            autofocus: index == 0,
            scale: TvRow.focusScale,
            radius: Radii.control,
            onSelect: () {
              Navigator.of(context).pop();
              action.run();
            },
            builder: (context, focused) => Container(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: Space.s16),
                decoration: BoxDecoration(
                    color: focused ? context.studio.surfaceInteractive : null,
                    borderRadius: BorderRadius.circular(Radii.control)),
                child: Text(action.label,
                    style: TvType.body(context).copyWith(
                        color: focused
                            ? context.studio.foreground
                            : context.studio.foregroundSecondary))));
      });
}

/// A song's actions on TV: the same list as the phone sheet and the desktop
/// menu, in a side panel.
Future<void> showTvTrackActions(
        BuildContext context, MusicSession s, Song song) =>
    showTvPanel<void>(context,
        title: song.title,
        builder: (_) => TvActionList(actions: trackActions(context, s, song)));
