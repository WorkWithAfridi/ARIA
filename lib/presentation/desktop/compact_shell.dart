part of '../../app/app.dart';

/// Chrome and controls of the compact desktop scale
/// (docs/DESKTOP_COMPACT.md §4): the icon-only rail, the top bar with the
/// global search field, and the segmented and select controls.

bool get _compact => DesktopTokens.enabled && _desktopShell;

/// The global search field's focus and keyboard state, shared with the Search
/// page so Ctrl+F, the arrow keys over suggestions and Esc behave the same
/// wherever the field sits.
class DesktopSearch {
  DesktopSearch._();
  static final DesktopSearch instance = DesktopSearch._();

  /// The focus nodes of the search fields on screen, the newest last. Each
  /// page frame draws its own field, so they cannot share one node.
  final List<FocusNode> _fields = [];

  void attach(FocusNode node) => _fields.add(node);
  void detach(FocusNode node) => _fields.remove(node);

  /// The suggestion the arrow keys are on, or null.
  final ValueNotifier<String?> picked = ValueNotifier(null);

  /// Moves focus to the newest field once the page that shows it has built.
  void requestFocus() => _tryFocus(0);

  void _tryFocus(int attempt) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final node in _fields.reversed) {
        final context = node.context;
        if (context != null &&
            context.mounted &&
            (ModalRoute.of(context)?.isCurrent ?? true)) {
          node.requestFocus();
          return;
        }
      }
      // The page being left is still animating out; try again next frame.
      if (attempt < 60) {
        _tryFocus(attempt + 1);
        WidgetsBinding.instance.scheduleFrame();
      }
    });
  }

  KeyEventResult onKey(MusicSession s, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isShiftPressed ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final state = s.search.state;
    final suggestions = state.suggestions;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (picked.value != null) {
        picked.value = null;
        return KeyEventResult.handled;
      }
      if (state.query.isNotEmpty) {
        s.search.query('');
        return KeyEventResult.handled;
      }
      FocusManager.instance.primaryFocus?.unfocus();
      return KeyEventResult.handled;
    }
    if (state.submitted || suggestions.isEmpty) return KeyEventResult.ignored;
    final index = suggestions.indexOf(picked.value ?? '');
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      final next = key == LogicalKeyboardKey.arrowDown
          ? min(index + 1, suggestions.length - 1)
          : index - 1;
      picked.value = next < 0 ? null : suggestions[next];
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }
}

/// Opens the Search tab over whatever page is showing.
void _showSearchTab(BuildContext context, MusicSession s) {
  final onPage = ModalRoute.of(context)?.isFirst == false;
  if (s.tab != NavigationViewModel.search || onPage) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    s.selectTab(NavigationViewModel.search);
    // The field being typed in goes with the page; the one on the tab takes
    // over, with the text already in it.
    DesktopSearch.instance.requestFocus();
  }
}

/// A 32 px circular button on the top bar (back, forward).
class _TopBarCircle extends StatelessWidget {
  const _TopBarCircle(
      {required this.icon, required this.tooltip, required this.onPressed});
  final String icon, tooltip;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
          shape: const CircleBorder(),
          backgroundColor: context.studio.surfaceInteractive,
          disabledBackgroundColor:
              context.studio.surfaceInteractive.withValues(alpha: .5),
          minimumSize: const Size.square(32),
          maximumSize: const Size.square(32),
          padding: EdgeInsets.zero),
      icon: PhosphorAssetIcon(name: icon, size: 20));
}

/// The 48 px bar above every desktop page: back and forward, the global
/// search field and the page's own actions.
class DesktopTopBar extends StatelessWidget {
  const DesktopTopBar(
      {super.key,
      required this.s,
      this.actions = const [],
      this.search = true});
  final MusicSession s;
  final List<Widget> actions;
  final bool search;

  @override
  Widget build(BuildContext context) {
    final tokens = DesktopTokens.of(context);
    final history = _DesktopHistory.current;
    return SizedBox(
        height: tokens.topBarHeight,
        child: Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.gutter - 8),
            child: Row(children: [
              const SizedBox(width: 8),
              Builder(
                  builder: (context) => _TopBarCircle(
                      icon: 'caret-left',
                      tooltip: shortcutLabel('Back (Alt+←)'),
                      onPressed: Navigator.of(context).canPop()
                          ? () => unawaited(Navigator.of(context).maybePop())
                          : null)),
              const SizedBox(width: 8),
              ListenableBuilder(
                  listenable: history ?? _DesktopHistory.none,
                  builder: (context, _) => _TopBarCircle(
                      icon: 'caret-right',
                      tooltip: 'Forward',
                      onPressed: history?.canGoForward == true
                          ? history!.forward
                          : null)),
              if (search) ...[
                const SizedBox(width: 16),
                Flexible(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 400),
                        child: GlobalSearchField(s: s))),
              ],
              const Spacer(),
              ...actions,
            ])));
  }
}

/// The search box in the top bar. It drives the same [SearchViewModel] as
/// the Search page, which shows the results.
class GlobalSearchField extends StatefulWidget {
  const GlobalSearchField({super.key, required this.s});
  final MusicSession s;
  @override
  State<GlobalSearchField> createState() => _GlobalSearchFieldState();
}

class _GlobalSearchFieldState extends State<GlobalSearchField> {
  late final _controller =
      TextEditingController(text: widget.s.search.state.query);
  StreamSubscription<SearchState>? _subscription;
  final _focus = FocusNode(debugLabel: 'global search');

  @override
  void initState() {
    super.initState();
    DesktopSearch.instance.attach(_focus);
    _controller.selection =
        TextSelection.collapsed(offset: _controller.text.length);
    // The text follows the view model when something else changes the query
    // (a recent search, a suggestion, Esc).
    _subscription = widget.s.search.stream.listen((state) {
      if (_controller.text != state.query) {
        _controller.value = TextEditingValue(
            text: state.query,
            selection: TextSelection.collapsed(offset: state.query.length));
      }
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    DesktopSearch.instance.detach(_focus);
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _submit(String text) {
    final s = widget.s;
    final selected = DesktopSearch.instance.picked.value;
    DesktopSearch.instance.picked.value = null;
    _showSearchTab(context, s);
    if (!s.search.state.submitted &&
        selected != null &&
        s.search.state.suggestions.contains(selected)) {
      s.search.submit(selected);
    } else {
      s.search.submit(text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesktopTokens.of(context);
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return SizedBox(
        height: tokens.inputHeight,
        child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: (_, event) =>
                DesktopSearch.instance.onKey(widget.s, event),
            child: TextField(
                controller: _controller,
                focusNode: _focus,
                onTap: () => _showSearchTab(context, widget.s),
                onChanged: (text) {
                  DesktopSearch.instance.picked.value = null;
                  _showSearchTab(context, widget.s);
                  widget.s.search.query(text);
                },
                onSubmitted: _submit,
                textInputAction: TextInputAction.search,
                style: theme.textTheme.bodyMedium,
                decoration: InputDecoration(
                    hintText: 'Search songs, albums, artists',
                    hintStyle:
                        theme.textTheme.bodyMedium?.copyWith(color: muted),
                    prefixIcon: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: PhosphorAssetIcon(
                            name: 'magnifying-glass', size: 20, color: muted)),
                    prefixIconConstraints:
                        const BoxConstraints(minWidth: 36, minHeight: 32),
                    suffixIcon: _controller.text.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: Center(
                                widthFactor: 1,
                                child: Text(shortcutLabel('Ctrl F'),
                                    style: theme.textTheme.labelSmall)))
                        : IconButton(
                            tooltip: 'Clear search',
                            onPressed: () => widget.s.search.query(''),
                            style: IconButton.styleFrom(
                                minimumSize: const Size.square(28)),
                            icon: const PhosphorAssetIcon(name: 'x', size: 20)),
                    suffixIconConstraints:
                        const BoxConstraints(minWidth: 36, minHeight: 28)))));
  }
}

/// One 40 px button on the rail.
class _NavRailButton extends StatelessWidget {
  const _NavRailButton(
      {super.key,
      required this.icon,
      required this.tooltip,
      required this.onTap,
      this.selected = false});
  final String icon, tooltip;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
        button: true,
        selected: selected,
        label: tooltip.split('  ').first,
        child: Tooltip(
            message: tooltip,
            excludeFromSemantics: true,
            child: SizedBox(
                width: 64,
                height: 44,
                child: Stack(alignment: Alignment.center, children: [
                  if (selected)
                    Positioned(
                        left: 0,
                        child: Container(
                            width: 3,
                            height: 16,
                            decoration: BoxDecoration(
                                color: scheme.primary,
                                borderRadius: const BorderRadius.horizontal(
                                    right: Radius.circular(2))))),
                  Material(
                      color: selected
                          ? scheme.surfaceContainerHigh
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: onTap,
                          child: SizedBox.square(
                              dimension: 40,
                              child: Center(
                                  child: PhosphorAssetIcon(
                                      name: icon,
                                      size: 20,
                                      fixed: true,
                                      color: selected
                                          ? scheme.primary
                                          : onTap == null
                                              ? scheme.onSurfaceVariant
                                                  .withValues(alpha: .4)
                                              : scheme.onSurfaceVariant))))),
                ]))));
  }
}

/// The 64 px icon-only rail: player, the four tabs, pinned collections, and
/// the equalizer and settings at the bottom.
class CompactRail extends StatelessWidget {
  const CompactRail(
      {super.key, required this.s, this.nested = false, this.mark});
  final MusicSession s;
  final bool nested;

  /// "equalizer" or "settings" while that tool page is showing.
  final String? mark;

  static List<String> get _tooltips => [
    shortcutLabel('Home  Ctrl+1'),
    shortcutLabel('Search  Ctrl+2'),
    shortcutLabel('Library  Ctrl+3'),
    shortcutLabel('Explore  Ctrl+4')
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = DesktopTokens.of(context);
    return Material(
        color: scheme.surfaceContainerLowest,
        child: SizedBox(
            width: tokens.railWidth,
            child: LayoutBuilder(builder: (context, box) {
              final showPins = box.maxHeight >= 640;
              return Column(children: [
                const SizedBox(height: 10),
                Tooltip(
                    message: shortcutLabel('Player  Ctrl+P'),
                    child: InkResponse(
                        key: const ValueKey('rail-player'),
                        onTap:
                            s.hasCurrent ? () => openPlayer(context, s) : null,
                        child: Opacity(
                            opacity: s.hasCurrent ? 1 : .38,
                            child: SpinningRecordIcon(
                                song: s.current,
                                playing: s.playing,
                                size: 32)))),
                const SizedBox(height: 10),
                for (var i = 0; i < AppNavigation.labels.length; i++)
                  _NavRailButton(
                      key: ValueKey('rail-tab-$i'),
                      icon: i == NavigationViewModel.explore && s.tab == i
                          ? 'sparkle-fill'
                          : AppNavigation.icons[i],
                      tooltip: _tooltips[i],
                      selected: mark == null && s.tab == i,
                      onTap: () {
                        s.selectTab(i);
                        if (nested) {
                          Navigator.of(context)
                              .popUntil((route) => route.isFirst);
                        }
                      }),
                if (showPins) _PinnedRail(s: s),
                const Spacer(),
                _NavRailButton(
                    key: const ValueKey('rail-equalizer'),
                    icon: 'equalizer',
                    tooltip: 'Equalizer',
                    selected: mark == 'equalizer',
                    onTap: () => openScreen(context, EqualizerPage(s: s))),
                _NavRailButton(
                    key: const ValueKey('rail-settings'),
                    icon: 'gear-six',
                    tooltip: 'Settings',
                    selected: mark == 'settings',
                    onTap: () => openSettings(context, s)),
                const SizedBox(height: 8),
              ]);
            })));
  }
}

/// Pinned collections under the tabs: 40 px cover art, one click to open.
class _PinnedRail extends StatelessWidget {
  const _PinnedRail({required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<LibraryBrowseViewModel, LibraryBrowseState>(
          bloc: s.libraryBrowse,
          buildWhen: (a, b) => a.pinned != b.pinned,
          builder: (context, browse) {
            if (browse.pinned.isEmpty) return const SizedBox.shrink();
            final feed = s.libraryFeed;
            final all = <String, CollectionPreview>{
              for (final item in [
                ...feed.shortcuts,
                ...feed.collections,
                ...feed.saved,
                ...feed.smart,
              ])
                item.id: item
            };
            final pins = [
              for (final id in browse.pinned)
                if (all[id] != null) all[id]!
            ];
            if (pins.isEmpty) return const SizedBox.shrink();
            final scheme = Theme.of(context).colorScheme;
            return Column(children: [
              Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: 6, horizontal: 20),
                  child: Divider(height: 1, color: scheme.outlineVariant)),
              for (final item in pins)
                Tooltip(
                    message: item.title,
                    child: Semantics(
                        button: true,
                        label: 'Open ${item.title}',
                        child: SizedBox(
                            width: 64,
                            height: 48,
                            child: Center(
                                child: InkWell(
                                    key: ValueKey('rail-pin-${item.id}'),
                                    borderRadius: BorderRadius.circular(6),
                                    onTap: () =>
                                        openCollectionPreview(context, s, item),
                                    child: ClipRRect(
                                        borderRadius: BorderRadius.circular(
                                            item.kind == 'Artist' ? 20 : 6),
                                        child: SizedBox.square(
                                            dimension: 40,
                                            child: _collectionCoverFor(
                                                context, item, 40)))))))),
            ]);
          });
}

/// Cover art for a [CollectionPreview] at [size] (no silhouette): its image
/// URL, its first track, or an icon.
Widget _collectionCoverFor(
    BuildContext context, CollectionPreview item, double size) {
  final scheme = Theme.of(context).colorScheme;
  final placeholder = ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Center(
          child: PhosphorAssetIcon(
              name: switch (item.kind) {
                'Artist' => 'user',
                'Album' => 'vinyl-record',
                'Favorites' => 'heart',
                'Recently played' => 'clock-counter-clockwise',
                'Downloads' => 'folder-simple',
                _ => 'queue',
              },
              size: size * .5,
              color: scheme.onSurfaceVariant)));
  final url = item.artworkUrl?.trim();
  if (url != null && url.isNotEmpty) {
    final pixels = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return Image(
        image: ResizeImage(artworkImageProvider(sizedArtworkUrl(url, pixels)!),
            width: pixels, height: pixels),
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => placeholder);
  }
  final track = item.coverTrack ??
      (item.kind != 'Artist' && item.tracks.isNotEmpty
          ? item.tracks.first
          : null);
  return track == null ? placeholder : Art(song: track, size: size);
}

/// A segmented control: a few exclusive options in one 32 px track.
class SegmentedTabs<T> extends StatelessWidget {
  const SegmentedTabs(
      {super.key,
      required this.options,
      required this.selected,
      required this.onChanged,
      this.expand = false});
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;

  /// Share the width equally (a side panel), instead of sizing to the labels.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.labelLarge;
    Widget option((T, String) item) {
      final on = item.$1 == selected;
      final button = Semantics(
          button: true,
          selected: on,
          label: item.$2,
          child: Material(
              color: on ? scheme.onSurface : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
              child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => onChanged(item.$1),
                  child: SizedBox(
                      height: 28,
                      child: Center(
                          widthFactor: expand ? null : 1,
                          child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              child: ExcludeSemantics(
                                  child: Text(item.$2,
                                      maxLines: 1,
                                      style: style?.copyWith(
                                          fontWeight: on
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                          color: on
                                              ? scheme.surface
                                              : scheme
                                                  .onSurfaceVariant)))))))));
      return expand ? Expanded(child: button) : button;
    }

    return DecoratedBox(
        decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(8)),
        child: Padding(
            padding: const EdgeInsets.all(2),
            child: Row(
                mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                children: [for (final item in options) option(item)])));
  }
}

/// A 32 px button that shows the current choice and opens a menu: presets,
/// sort order, output. [items] builds the menu rows; call the `close`
/// callback after acting if the menu should not close itself.
class SelectButton extends StatelessWidget {
  const SelectButton(
      {super.key,
      required this.label,
      required this.items,
      this.tooltip,
      this.icon});
  final String label;
  final String? tooltip, icon;
  final List<Widget> Function(BuildContext context) items;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return MenuAnchor(
        menuChildren: items(context),
        builder: (context, controller, _) => Tooltip(
            message: tooltip ?? '',
            child: Material(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => controller.isOpen
                        ? controller.close()
                        : controller.open(),
                    child: SizedBox(
                        height: 32,
                        child: Padding(
                            padding: const EdgeInsets.only(left: 12, right: 8),
                            child:
                                Row(mainAxisSize: MainAxisSize.min, children: [
                              if (icon != null) ...[
                                PhosphorAssetIcon(name: icon!, size: 20),
                                const SizedBox(width: 6),
                              ],
                              Text(label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      Theme.of(context).textTheme.labelLarge),
                              const SizedBox(width: 4),
                              const PhosphorAssetIcon(
                                  name: 'caret-down', size: 20),
                            ])))))));
  }
}

/// A row in a [SelectButton] menu: a check on the chosen one.
Widget selectItem(String label,
        {required bool selected,
        required VoidCallback onTap,
        String? shortcut}) =>
    MenuItemButton(
        onPressed: onTap,
        leadingIcon: SizedBox.square(
            dimension: 16,
            child: selected
                ? const PhosphorAssetIcon(name: 'check', size: 20)
                : null),
        trailingIcon: shortcut == null ? null : Text(shortcut),
        child: Text(label));

/// A switch drawn at four fifths of the Material size (42 × 26), for dense
/// desktop rows. Behaves like [Switch].
class CompactSwitch extends StatelessWidget {
  const CompactSwitch(
      {super.key, required this.value, required this.onChanged, this.label});
  final bool value;
  final ValueChanged<bool>? onChanged;

  /// Read by screen readers.
  final String? label;

  @override
  Widget build(BuildContext context) => Semantics(
      label: label,
      container: true,
      child: SizedBox(
          width: 42,
          height: 26,
          child: FittedBox(child: Switch(value: value, onChanged: onChanged))));
}

/// A settings line: label and description on the left, the control on the
/// right, at least 48 px high. With [onTap] and no control it shows a caret.
class SettingsRow extends StatelessWidget {
  const SettingsRow(
      {super.key,
      required this.title,
      this.subtitle,
      this.control,
      this.icon,
      this.onTap});
  final String title;
  final String? subtitle, icon;
  final Widget? control;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(children: [
                  if (icon != null) ...[
                    PhosphorAssetIcon(name: icon!, size: 20, color: muted),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(title,
                            style: theme.textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w500)),
                        if (subtitle != null)
                          Text(subtitle!,
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(color: muted)),
                      ])),
                  if (control != null) ...[
                    const SizedBox(width: 16),
                    control!,
                  ] else if (onTap != null)
                    PhosphorAssetIcon(
                        name: 'caret-right', size: 20, color: muted),
                ]))));
  }
}

/// Marks the right pane of the compact Settings, so a page built there draws
/// only its content under a breadcrumb.
class SettingsPaneScope extends InheritedWidget {
  const SettingsPaneScope(
      {super.key, required this.close, required super.child});
  final VoidCallback close;

  static SettingsPaneScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsPaneScope>();

  @override
  bool updateShouldNotify(SettingsPaneScope old) => false;
}

/// How [openSetting] reaches the split Settings page that is showing.
class SettingsPaneController {
  static void Function(Widget page, String title)? open;
}

/// Opens a Settings sub-page in the right pane when there is one, and as a
/// full page otherwise.
void openSetting(BuildContext context, Widget page, String title) {
  final open = _compact ? SettingsPaneController.open : null;
  if (open != null) {
    open(page, title);
  } else {
    openScreen(context, page);
  }
}

/// The compact desktop dialog: 400 or 560 px wide, an 18/700 title, 24 px
/// padding and right-aligned actions.
class DesktopDialog extends StatelessWidget {
  const DesktopDialog(
      {super.key,
      required this.title,
      required this.child,
      this.actions = const [],
      this.width = 400});
  final String title;
  final Widget child;
  final List<Widget> actions;
  final double width;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
        backgroundColor: theme.colorScheme.surfaceContainerHigh,
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width, maxHeight: 640),
            child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: theme.textTheme.titleLarge
                              ?.copyWith(fontSize: 18)),
                      const SizedBox(height: 16),
                      Flexible(child: child),
                      if (actions.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              for (final (i, a) in actions.indexed) ...[
                                if (i > 0) const SizedBox(width: 8),
                                a,
                              ]
                            ]),
                      ],
                    ]))));
  }
}

/// Add [tracks] to a playlist: a search field and one 40 px row per playlist.
Future<void> showCompactPlaylistPicker(
    BuildContext context, MusicSession s, List<Song> tracks) {
  return showDialog<void>(
      context: context,
      builder: (c) {
        var query = '';
        return StatefulBuilder(builder: (c, setState) {
          final theme = Theme.of(c);
          final matches = [
            for (final p in s.playlists)
              if (p.toLowerCase().contains(query.toLowerCase())) p
          ];
          void add(String name) {
            Navigator.pop(c);
            _addTracksToPlaylist(context, s, name, tracks);
          }

          return DesktopDialog(
              title: 'Add to playlist',
              width: 400,
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('Cancel')),
                FilledButton.icon(
                    icon: const PhosphorAssetIcon(name: 'plus', size: 20),
                    onPressed: () async {
                      Navigator.pop(c);
                      final name = await playlistNameDialog(context, s);
                      if (name != null) s.addPlaylistTracks(name, tracks);
                    },
                    label: const Text('New playlist')),
              ],
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                    autofocus: true,
                    decoration: const InputDecoration(
                        hintText: 'Find a playlist',
                        prefixIcon: Center(
                            widthFactor: 1,
                            child: PhosphorAssetIcon(
                                name: 'magnifying-glass', size: 20)),
                        prefixIconConstraints:
                            BoxConstraints(minWidth: 36, minHeight: 32)),
                    onChanged: (v) => setState(() => query = v),
                    onSubmitted: (_) {
                      if (matches.isNotEmpty) add(matches.first);
                    }),
                const SizedBox(height: 8),
                Flexible(
                    child: matches.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text('No playlists match.',
                                style: theme.textTheme.bodySmall))
                        : ListView(shrinkWrap: true, children: [
                            for (final p in matches)
                              InkWell(
                                  borderRadius: BorderRadius.circular(6),
                                  onTap: () => add(p),
                                  child: SizedBox(
                                      height: 48,
                                      child: Row(children: [
                                        const SizedBox(width: 4),
                                        ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(4),
                                            child: SizedBox.square(
                                                dimension: 36,
                                                child: s
                                                        .tracksForPlaylist(p)
                                                        .isEmpty
                                                    ? ColoredBox(
                                                        color: theme.colorScheme
                                                            .surfaceContainerHighest,
                                                        child: const Center(
                                                            child:
                                                                PhosphorAssetIcon(
                                                                    name:
                                                                        'queue',
                                                                    size: 20)))
                                                    : Art(
                                                        song: s
                                                            .tracksForPlaylist(
                                                                p)
                                                            .first,
                                                        size: 36))),
                                        const SizedBox(width: 12),
                                        Expanded(
                                            child: Column(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                              Text(p,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme.bodyMedium),
                                              Text(
                                                  '${s.playlistTracks[p]?.length ?? 0} songs',
                                                  style: theme
                                                      .textTheme.bodySmall
                                                      ?.copyWith(
                                                          color: theme
                                                              .colorScheme
                                                              .onSurfaceVariant)),
                                            ])),
                                      ]))),
                          ])),
              ]));
        });
      });
}

/// Equalizer presets: pick one, or delete one of your own.
Future<void> showPresetsDialog(BuildContext context, MusicSession s) =>
    showDialog<void>(
        context: context,
        builder: (c) => SessionView(
            session: s,
            aspects: const [SessionAspect.equalizer],
            builder: (c) {
              final theme = Theme.of(c);
              final state = s.equalizer.state;
              List<double> gainsOf(String name) => name == 'Custom'
                  ? state.bands
                  : EqualizerViewModel.presets[name] ??
                      state.savedPresets[name] ??
                      const [0.0];
              Widget row(String name, {bool removable = false}) => InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () {
                    s.selectPreset(name);
                    Navigator.pop(c);
                  },
                  child: SizedBox(
                      height: 40,
                      child: Row(children: [
                        const SizedBox(width: 8),
                        SizedBox.square(
                            dimension: 20,
                            child: s.preset == name
                                ? const PhosphorAssetIcon(name: 'check')
                                : null),
                        const SizedBox(width: 12),
                        SizedBox(
                            width: 64,
                            height: 24,
                            child: CustomPaint(
                                painter: _PresetSparkPainter(gainsOf(name),
                                    theme.colorScheme.onSurfaceVariant))),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Text(name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium)),
                        if (removable)
                          IconButton(
                              tooltip: 'Delete preset $name',
                              onPressed: () => s.equalizer.deletePreset(name),
                              icon: const PhosphorAssetIcon(
                                  name: 'trash', size: 20)),
                      ])));
              return DesktopDialog(
                  title: 'Equalizer presets',
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Close'))
                  ],
                  child: ListView(shrinkWrap: true, children: [
                    Text('Built in', style: theme.textTheme.labelSmall),
                    for (final name in [
                      ...EqualizerViewModel.presets.keys,
                      'Custom'
                    ])
                      row(name),
                    if (state.savedPresets.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text('Yours', style: theme.textTheme.labelSmall),
                      for (final name in state.savedPresets.keys)
                        row(name, removable: true),
                    ],
                  ]));
            }));

/// An [AlertDialog] on the phone and a [DesktopDialog] on the compact desktop,
/// so call sites keep one shape. [title] must be a [Text].
class AppDialog extends StatelessWidget {
  const AppDialog(
      {super.key,
      this.title,
      this.content,
      this.actions = const [],
      this.contentPadding,
      this.width = 400});
  final Widget? title;
  final Widget? content;
  final List<Widget> actions;
  final EdgeInsetsGeometry? contentPadding;
  final double width;

  @override
  Widget build(BuildContext context) {
    if (!_compact) {
      return AlertDialog(
          title: title,
          content: content,
          contentPadding: contentPadding,
          actions: actions);
    }
    final label = title is Text ? (title! as Text).data ?? '' : '';
    return DesktopDialog(
        title: label,
        width: width,
        actions: actions,
        child: content == null
            ? const SizedBox.shrink()
            : SingleChildScrollView(child: content));
  }
}

/// A 64 × 24 outline of a preset's band gains.
class _PresetSparkPainter extends CustomPainter {
  const _PresetSparkPainter(this.gains, this.color);
  final List<double> gains;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = Paint()
      ..color = color.withValues(alpha: .25)
      ..strokeWidth = 1;
    canvas.drawLine(
        Offset(0, size.height / 2), Offset(size.width, size.height / 2), mid);
    if (gains.length < 2) return;
    final path = Path();
    for (var i = 0; i < gains.length; i++) {
      final x = i / (gains.length - 1) * size.width;
      final y = size.height / 2 -
          gains[i].clamp(-12.0, 12.0) / 12 * (size.height / 2 - 2);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(covariant _PresetSparkPainter old) =>
      !listEquals(gains, old.gains) || color != old.color;
}
