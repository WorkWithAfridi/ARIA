part of '../../app/app.dart';

/// The TV shell (docs/TV.md §5.6): a collapsed rail at the left beside the
/// content, a now-playing chip at the top right, and Back walking outward
/// (D6). It reads the same `MusicSession` and navigation as the phone shell,
/// so switching shells keeps the queue, playback and the current tab.
class TvShell extends StatefulWidget {
  const TvShell({super.key, required this.s});
  final MusicSession s;

  /// Content's side margin beside the rail and before the right safe edge.
  static const gutter = Space.s32;

  /// Shelves bleed to the content edges; this keeps their first card in line
  /// with the headings and leaves focused cards room to grow.
  static const shelfPadding = EdgeInsets.fromLTRB(
      gutter, Space.s12, TvTokens.safeHorizontal, Space.s12);
  static const shelfHeight = TvTokens.card + 88;

  /// The rail's left edge: inside the overscan margin enough for its icons.
  static const railInset = Space.s24;

  /// The settings pane is a rail place of its own, not a navigation tab.
  static const settings = 4;

  /// Rail order: Search first, as Android TV apps put it (docs/TV.md §5.6).
  static const places = [
    (NavigationViewModel.search, 'Search', 'magnifying-glass'),
    (NavigationViewModel.home, 'Home', 'house'),
    (NavigationViewModel.explore, 'Explore', 'sparkle'),
    (NavigationViewModel.library, 'Library', 'music-notes'),
    (settings, 'Settings', 'gear-six'),
  ];

  @override
  State<TvShell> createState() => _TvShellState();
}

class _TvShellState extends State<TvShell> {
  MusicSession get s => widget.s;
  final _content = FocusNode(
      skipTraversal: true, canRequestFocus: false, debugLabel: 'tv-content');
  final _rail = FocusNode(
      skipTraversal: true, canRequestFocus: false, debugLabel: 'tv-rail');
  final Map<int, FocusNode> _railItems = {
    for (final place in TvShell.places)
      place.$1: FocusNode(debugLabel: 'rail-${place.$2}'),
  };
  final _nowPlaying = FocusNode(debugLabel: 'rail-Now playing');
  bool _railOpen = false;
  bool _settings = false;

  /// The tab last shown; a change from elsewhere (a widget, the Search key)
  /// moves focus into the new page too.
  int? _shownTab;

  int get _place => _settings ? TvShell.settings : s.tab;

  @override
  void initState() {
    super.initState();
    _rail.addListener(_railFocus);
    _focusContent();
  }

  void _railFocus() {
    if (_rail.hasFocus != _railOpen) setState(() => _railOpen = _rail.hasFocus);
  }

  /// Focuses the content's first element once it is built (initial focus,
  /// docs/TV.md §5.3). Retries a few frames while a feed arrives.
  void _focusContent({int attempts = 10}) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (tvFocusFirst(_content)) return;
        if (attempts > 0) {
          _focusContent(attempts: attempts - 1);
        } else if (FocusManager.instance.primaryFocus?.context == null ||
            !_rail.hasFocus) {
          // Nothing to focus in the content: the rail, so focus is never
          // nowhere.
          _railItems[_place]?.requestFocus();
        }
      });

  void _select(int place) {
    setState(() => _settings = place == TvShell.settings);
    if (place != TvShell.settings) s.selectTab(place);
    _focusContent();
  }

  /// Back (docs/TV.md D6): a scrolled shelf or list goes back to its start,
  /// then content goes to the rail, the rail goes Home, and Home exits.
  void _back() {
    final focused = FocusManager.instance.primaryFocus;
    final inRail = _rail.hasFocus;
    if (!inRail && focused?.context != null) {
      final context = focused!.context!;
      final shelf = context.findAncestorStateOfType<_TvShelfState>();
      if (shelf != null && (shelf._focusedIndex ?? 0) > 0) {
        shelf._focusIndex(0);
        return;
      }
      final grid = context.findAncestorStateOfType<_TvGridState>();
      if (grid != null && (grid._focusedIndex ?? 0) >= grid.widget.columns) {
        grid._focusIndex(0);
        return;
      }
    }
    if (!inRail) {
      _railItems[_place]?.requestFocus();
      return;
    }
    if (_place != NavigationViewModel.home) {
      _select(NavigationViewModel.home);
      // Stay on the rail, now on Home.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _railItems[NavigationViewModel.home]?.requestFocus();
      });
      return;
    }
    unawaited(SystemNavigator.pop());
  }

  @override
  void dispose() {
    _rail
      ..removeListener(_railFocus)
      ..dispose();
    _content.dispose();
    _nowPlaying.dispose();
    for (final node in _railItems.values) {
      node.dispose();
    }
    super.dispose();
  }

  Widget _page() => switch (_place) {
        TvShell.settings => TvSettingsPane(s: s),
        NavigationViewModel.search => TvSearchPage(s: s),
        NavigationViewModel.library => TvLibraryPage(s: s),
        NavigationViewModel.explore => TvExplorePage(s: s),
        _ => TvHomePage(s: s),
      };

  @override
  Widget build(BuildContext context) => PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: SessionView(
          session: s,
          aspects: const [SessionAspect.navigation, SessionAspect.track],
          builder: (context) {
            if (_shownTab != null && _shownTab != s.tab && !_rail.hasFocus) {
              _focusContent();
            }
            _shownTab = s.tab;
            final studio = context.studio;
            const collapsed = TvShell.railInset + TvTokens.railCollapsed;
            return AnnotatedRegion<SystemUiOverlayStyle>(
                value: studioOverlayStyle(context),
                child: Scaffold(
                    backgroundColor: studio.canvas,
                    body: Stack(fit: StackFit.expand, children: [
                      if (_place == NavigationViewModel.explore)
                        ExploreBackdrop(s: s),
                      Padding(
                          padding: const EdgeInsets.only(left: collapsed),
                          child: Focus(
                              focusNode: _content,
                              child: KeyedSubtree(
                                  key: ValueKey('tv-page-$_place'),
                                  child: _page()))),
                      if (s.hasCurrent && _place != NavigationViewModel.explore)
                        Positioned(
                            top: TvTokens.safeVertical,
                            right: TvTokens.safeHorizontal,
                            child: TvNowPlayingChip(s: s)),
                      Positioned(
                          left: 0,
                          top: 0,
                          bottom: 0,
                          child: _TvRail(
                              s: s,
                              node: _rail,
                              items: _railItems,
                              nowPlaying: _nowPlaying,
                              open: _railOpen,
                              place: _place,
                              onSelect: _select)),
                    ])));
          }));
}

class _TvRail extends StatelessWidget {
  const _TvRail({
    required this.s,
    required this.node,
    required this.items,
    required this.nowPlaying,
    required this.open,
    required this.place,
    required this.onSelect,
  });

  final MusicSession s;
  final FocusNode node;
  final Map<int, FocusNode> items;
  final FocusNode nowPlaying;
  final bool open;
  final int place;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final studio = context.studio;
    final duration = motionDuration(context, StudioMotion.state);
    Widget item(FocusNode focus, String label, String icon, bool selected,
            VoidCallback onSelect) =>
        Padding(
            padding: const EdgeInsets.only(bottom: Space.s8),
            child: TvFocusable(
                key: ValueKey('tv-rail-$label'),
                focusNode: focus,
                onSelect: onSelect,
                outline: false,
                scale: 1,
                label: label,
                builder: (context, focused) {
                  final ink = focused ? studio.onAction : studio.foreground;
                  return AnimatedContainer(
                      duration: duration,
                      curve: StudioMotion.standard,
                      height: 48,
                      // Collapsed, the pill is a circle with the icon in its
                      // centre; open, the icon leads a label.
                      padding: EdgeInsets.symmetric(
                          horizontal: open ? Space.s12 : 0),
                      decoration: BoxDecoration(
                          color: focused
                              ? studio.action
                              : selected
                                  ? studio.surfaceInteractive
                                  : null,
                          borderRadius: BorderRadius.circular(24)),
                      // The label shows once the growing rail has room.
                      child: LayoutBuilder(
                          builder: (context, box) => Row(
                                  mainAxisAlignment: open
                                      ? MainAxisAlignment.start
                                      : MainAxisAlignment.center,
                                  children: [
                                    PhosphorAssetIcon(
                                        name: selected && !focused
                                            ? _filled(icon)
                                            : icon,
                                        size: 24,
                                        fixed: true,
                                        color: focused || selected
                                            ? ink
                                            : studio.foregroundSecondary),
                                    if (open && box.maxWidth > 96) ...[
                                      const SizedBox(width: Space.s16),
                                      Expanded(
                                          child: Text(label,
                                              maxLines: 1,
                                              overflow: TextOverflow.clip,
                                              style: TvType.body(context)
                                                  .copyWith(color: ink))),
                                    ],
                                  ])));
                }));
    return TvRegion(
        debugLabel: 'rail',
        child: Focus(
            focusNode: node,
            child: AnimatedContainer(
                duration: duration,
                curve: StudioMotion.standard,
                width: TvShell.railInset +
                    (open ? TvTokens.railExpanded : TvTokens.railCollapsed),
                // Equal insets: the collapsed pill is a 48 circle with the
                // icon in its centre, on the rail's centre line.
                padding: const EdgeInsets.fromLTRB(
                    TvShell.railInset,
                    TvTokens.safeVertical,
                    TvShell.railInset,
                    TvTokens.safeVertical),
                decoration: BoxDecoration(
                    color: open ? studio.surfaceElevated : studio.canvas,
                    border: Border(right: BorderSide(color: studio.border))),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // The monogram; the open rail adds the wordmark once
                      // it has room, like the item labels.
                      SizedBox(
                          height: 48,
                          child: Padding(
                              padding: const EdgeInsets.only(left: Space.s8),
                              child: LayoutBuilder(
                                  builder: (context, box) => Row(children: [
                                        const BrandIcon(size: 32),
                                        if (open && box.maxWidth > 96) ...[
                                          const SizedBox(width: Space.s12),
                                          const Flexible(
                                              child: Brand(
                                                  showMark: false,
                                                  fontSize: 22)),
                                        ],
                                      ])))),
                      const SizedBox(height: Space.s24),
                      for (final (id, label, icon) in TvShell.places)
                        item(items[id]!, label, icon, place == id,
                            () => onSelect(id)),
                      const Spacer(),
                      if (s.hasCurrent)
                        item(nowPlaying, 'Now playing', 'waveform', false,
                            () => unawaited(openPlayer(context, s))),
                    ]))));
  }

  static String _filled(String icon) => switch (icon) {
        'house' => 'house-fill',
        'magnifying-glass' => 'magnifying-glass-bold',
        'music-notes' => 'music-notes-fill',
        'sparkle' => 'sparkle-fill',
        _ => icon,
      };
}

/// The small now-playing chip at the top right of TV content; select opens
/// the player.
class TvNowPlayingChip extends StatelessWidget {
  const TvNowPlayingChip({super.key, required this.s});
  final MusicSession s;

  static const height = 56.0;

  @override
  Widget build(BuildContext context) {
    final studio = context.studio;
    final song = s.current;
    return TvRegion(
        debugLabel: 'now-playing',
        child: TvFocusable(
            key: const ValueKey('tv-now-playing'),
            onSelect: () => unawaited(openPlayer(context, s)),
            radius: 28,
            label: 'Now playing: ${song.title}, ${song.artist}',
            outline: false,
            builder: (context, focused) => AnimatedContainer(
                duration: motionDuration(context, TvTokens.focusMilliseconds),
                height: TvNowPlayingChip.height,
                constraints: const BoxConstraints(maxWidth: 300),
                padding: const EdgeInsets.fromLTRB(
                    Space.s4, Space.s4, Space.s16, Space.s4),
                decoration: BoxDecoration(
                    color: focused ? studio.action : studio.surfaceElevated,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: studio.border)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  ClipOval(child: Art(song: song, size: 48)),
                  const SizedBox(width: Space.s12),
                  Flexible(
                      child: Text(song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TvType.meta(context).copyWith(
                              color: focused
                                  ? studio.onAction
                                  : studio.foreground))),
                  const SizedBox(width: Space.s8),
                  PhosphorAssetIcon(
                      name: s.playing ? 'pause-fill' : 'play-fill',
                      size: 20,
                      fixed: true,
                      color: focused ? studio.onAction : studio.foreground),
                ]))));
  }
}

/// A TV page: the title at the top left inside the safe area, and the
/// page's own content under it.
class TvPage extends StatelessWidget {
  const TvPage(
      {super.key, required this.title, required this.child, this.trailing});
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: TvTokens.safeVertical),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // As tall as the now-playing chip and level with it, so content
        // starts below the chip instead of running into it.
        Padding(
            padding: const EdgeInsets.fromLTRB(
                TvShell.gutter, 0, TvTokens.safeHorizontal + 320, Space.s24),
            child: SizedBox(
                height: TvNowPlayingChip.height,
                child: Row(children: [
                  Expanded(
                      child: Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TvType.title(context))),
                  if (trailing != null) trailing!,
                ]))),
        Expanded(child: child),
      ]));
}
