part of '../../app/app.dart';

const pagePadding = EdgeInsets.fromLTRB(16, 8, 16, 16);
const contentWidth = 1120.0;
/// Hero and card artwork radius (Studio card radius).
const artworkCornerRadius = Radii.card;

Widget collectionArtworkFrame(
        {required String kind, required Widget child, int variant = 0}) =>
    ClipPath(
        clipper: _CollectionArtworkClipper(kind: kind, variant: variant),
        child: child);

int collectionArtworkVariant(String value) =>
    value.codeUnits.fold(0, (hash, unit) => (hash * 31 + unit) & 0x7fffffff);

/// Studio artwork geometry: artists are circles, every other collection a
/// rounded square whose radius follows its size ([artworkRadius]). The
/// [variant] is kept for callers but no longer changes the shape.
class _CollectionArtworkClipper extends CustomClipper<Path> {
  const _CollectionArtworkClipper({required this.kind, required this.variant});
  final String kind;
  final int variant;

  @override
  Path getClip(Size size) {
    final rect = Offset.zero & size;
    if (kind == 'Artist') return Path()..addOval(rect);
    return Path()
      ..addRRect(RRect.fromRectAndRadius(
          rect, Radius.circular(artworkRadius(size.shortestSide))));
  }

  @override
  bool shouldReclip(covariant _CollectionArtworkClipper oldClipper) =>
      oldClipper.kind != kind;
}

/// The corner radius for artwork of [size]: compact (8) in dense rows,
/// control (12) for mid tiles, card (16) for cards and heroes. The compact
/// desktop scale keeps its own smaller radii.
double artworkRadius(double size) {
  if (DesktopTokens.enabled) {
    return size <= 64
        ? 4
        : size <= 240
            ? 6
            : 8;
  }
  return size <= 56
      ? Radii.compact
      : size <= 120
          ? Radii.control
          : Radii.card;
}

/// Missing artwork: a neutral tile with the wave mark (or a person for an
/// artist). Never a blank gap and never a borrowed album photo.
class ArtworkPlaceholder extends StatelessWidget {
  const ArtworkPlaceholder(
      {super.key, this.size, this.person = false, this.mark = true});
  final double? size;
  final bool person, mark;

  @override
  Widget build(BuildContext context) {
    final studio = context.studio;
    Widget glyph(double extent) => person
        ? PhosphorAssetIcon(
            name: 'user',
            size: extent * .42,
            fixed: true,
            color: studio.foregroundMuted)
        : WaveMark(size: extent * .42, color: studio.foregroundMuted);
    final fill = LayoutBuilder(
        builder: (context, box) => ColoredBox(
            color: studio.placeholder,
            child: mark
                ? Center(
                    child: glyph(size ??
                        (box.biggest.shortestSide.isFinite
                            ? box.biggest.shortestSide
                            : 64)))
                : const SizedBox.expand()));
    return size == null ? fill : SizedBox.square(dimension: size, child: fill);
  }
}

Future<void> openScreen(BuildContext context, Widget screen,
        {bool slide = true}) =>
    Navigator.of(context).push(_DetailRoute(
        screen: screen,
        slide: slide,
        duration: motionDuration(context, StudioMotion.navigation),
        reverseDuration: motionDuration(context, StudioMotion.state)));

class _DetailRoute extends PageRouteBuilder<void> {
  _DetailRoute(
      {required this.screen,
      required this.slide,
      required this.duration,
      required this.reverseDuration})
      : super(
            pageBuilder: (_, __, ___) => screen,
            transitionDuration: duration,
            reverseTransitionDuration: reverseDuration,
            transitionsBuilder: (context, animation, secondary, child) =>
                _recede(context, secondary,
                    _arrive(context, animation, child, slide: slide)));

  final Widget screen;
  final bool slide;
  final Duration duration;
  final Duration reverseDuration;

  /// A phone page slides in from the trailing edge; a desktop window keeps
  /// its rail and bars still, so the page only eases in.
  static bool _deep(BuildContext context) =>
      MediaQuery.sizeOf(context).width < desktopRailWidth &&
      !Features.current.has(Feature.desktopShell);

  static Widget _arrive(
      BuildContext context, Animation<double> animation, Widget child,
      {required bool slide}) {
    final deep = _deep(context);
    final move =
        CurvedAnimation(parent: animation, curve: StudioMotion.enter);
    return FadeTransition(
        opacity: CurvedAnimation(
            parent: animation,
            curve: const Interval(0, .7, curve: StudioMotion.enter)),
        child: slide
            ? SlideTransition(
                position: Tween<Offset>(
                        begin: deep
                            ? const Offset(.08, 0)
                            : const Offset(.025, .01),
                        end: Offset.zero)
                    .animate(move),
                child: child)
            : child);
  }

  /// The page underneath steps back while a page is pushed over it: it
  /// drifts toward the leading edge and dims a little, which gives the push
  /// depth. Phones only (see [_deep]).
  static Widget _recede(
      BuildContext context, Animation<double> secondary, Widget child) {
    if (!_deep(context)) return child;
    final t = CurvedAnimation(parent: secondary, curve: StudioMotion.standard);
    return SlideTransition(
        position: Tween<Offset>(begin: Offset.zero, end: const Offset(-.06, 0))
            .animate(t),
        child: FadeTransition(
            opacity: Tween<double>(begin: 1, end: .6).animate(t),
            child: child));
  }

  // Only another detail page moves this one aside; the player slides up
  // over it and leaves it still.
  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) =>
      nextRoute is _DetailRoute;

  // The tab shell is a Material route: it borrows [_recede] when a detail
  // page opens over it.
  @override
  DelegatedTransitionBuilder? get delegatedTransition => _delegate;

  // A static tear-off compares equal across detail routes, so a detail page
  // under another uses its own transitions rather than this delegate.
  static Widget? _delegate(BuildContext context, Animation<double> animation,
          Animation<double> secondary, bool allowSnapshotting, Widget? child) =>
      child == null ? null : _recede(context, secondary, child);

  _DetailRoute replay() => _DetailRoute(
      screen: screen,
      slide: slide,
      duration: duration,
      reverseDuration: reverseDuration);
}

Future<void> openPlayer(BuildContext context, MusicSession s,
        {Object? artworkTag}) =>
    Navigator.of(context).push(PageRouteBuilder<void>(
        // On a phone the page underneath shows while the player is
        // dragged down to close.
        opaque: Features.current.has(Feature.desktopPlayer) ||
            TvLayout.of(context),
        pageBuilder: (_, __, ___) => NowPlaying(s: s, artworkTag: artworkTag),
        transitionDuration: motionDuration(context, StudioMotion.player),
        reverseTransitionDuration: motionDuration(context, StudioMotion.player),
        transitionsBuilder: (context, animation, _, child) =>
            // A window or a TV fades the player in; a phone slides it up
            // like a sheet.
            Features.current.has(Feature.desktopPlayer) || TvLayout.of(context)
                ? FadeTransition(
                    opacity: CurvedAnimation(
                        parent: animation, curve: StudioMotion.enter),
                    child: child)
                : SlideTransition(
                    position: Tween<Offset>(
                            begin: const Offset(0, 1), end: Offset.zero)
                        .animate(CurvedAnimation(
                            parent: animation, curve: StudioMotion.enter)),
                    child: child)));
void openAlbum(BuildContext context, MusicSession s, Song song,
        {Object? artworkTag}) =>
    openScreen(
        context,
        CollectionPage(
            s: s,
            title: song.album,
            items:
                s.knownTracks.where((x) => x.albumId == song.albumId).toList(),
            kind: 'Album',
            artworkTag: artworkTag,
            providerId: song.providerAlbumId));
class Brand extends StatelessWidget {
  const Brand({super.key, this.showMark = true, this.fontSize = 16});
  final bool showMark;
  final double fontSize;
  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        if (showMark) ...[
          const BrandIcon(size: 26),
          const SizedBox(width: 8),
        ],
        Flexible(
            child: Text('ARIA',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontFamily: 'SpaceGrotesk',
                    fontSize: fontSize * 1.05,
                    fontWeight: FontWeight.w600,
                    // Capitals need air: the wordmark is tracked out.
                    letterSpacing: fontSize * .14)))
      ]);
}

class Page extends StatelessWidget {
  const Page(
      {super.key,
      required this.title,
      required this.child,
      this.action,
      this.s,
      this.animateEntrance = true,
      this.edgeToEdge = false});
  final String title;
  final Widget child;
  final Widget? action;

  /// The body pads itself with [GutterScope] and runs sideways rows edge to
  /// edge (D14), so the frame adds no side padding and hands it the gutter.
  final bool edgeToEdge;

  /// Library passes the session so its header can open Settings; every
  /// other page shows the wordmark in that corner.
  final MusicSession? s;
  final bool animateEntrance;
  @override
  Widget build(BuildContext context) {
    // A page pushed on top of the tabs needs its own way back.
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    // On the compact desktop the top bar has back, forward and search, the
    // rail has Settings, and the wordmark leaves the page header.
    final bar =
        _compact && MediaQuery.sizeOf(context).width >= desktopRailWidth;
    final tokens = DesktopTokens.of(context);
    final body = animateEntrance ? Entrance(child: child) : child;
    return Center(
        child: ConstrainedBox(
            constraints:
                BoxConstraints(maxWidth: _compact ? 1800 : contentWidth),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                  padding: bar
                      ? EdgeInsets.fromLTRB(tokens.gutter, 4, tokens.gutter, 8)
                      : EdgeInsets.fromLTRB(canPop ? 4 : 16, 12, 8, 12),
                  child: Row(children: [
                    if (canPop && !bar) const BackButton(),
                    Expanded(
                        child: Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.headlineLarge)),
                    if (action != null) action!,
                    if (bar)
                      const SizedBox.shrink()
                    else if (s != null)
                      SettingsButton(s: s!)
                    else ...[
                      const SizedBox(width: 12),
                      const Padding(
                          padding: EdgeInsets.only(right: 8),
                          child: Brand(showMark: false)),
                    ],
                  ])),
              Expanded(
                  child: edgeToEdge
                      ? FrameGutter(
                          gutter: bar ? tokens.gutter : PageGutter.phone,
                          child: body)
                      : bar
                          // Pages pad themselves by 16; the gutter is 24.
                          ? Padding(
                              padding: EdgeInsets.symmetric(
                                  horizontal: tokens.gutter - 16),
                              child: body)
                          : body)
            ])));
  }
}

/// The header gear that replaced the wordmark on the top-level tabs.
class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) => IconButton(
      key: const ValueKey('open-settings'),
      tooltip: 'Settings',
      onPressed: () => openSettings(context, s),
      icon: const PhosphorAssetIcon(name: 'gear-six'));
}

void openSettings(BuildContext context, MusicSession s) => openScreen(
    context,
    TvLayout.of(context)
        ? TvSettingsPane(s: s, standalone: true)
        : SettingsPage(s: s));

class TrackBackdrop extends StatelessWidget {
  const TrackBackdrop(
      {super.key,
      required this.song,
      this.extendCover = false,
      this.surfaceColor});
  final Song song;
  final bool extendCover;
  final Color? surfaceColor;

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final surface = surfaceColor ?? Theme.of(context).colorScheme.surface;
        // Track colours off: a pure monochrome canvas.
        if (!context.studio.artworkAmbience) {
          return ColoredBox(color: surface);
        }
        // TV GPUs are weak: no live blur. A tiny decode, scaled up smoothly,
        // gives the same wash (docs/TV.md T5).
        final tv = TvLayout.of(context);
        // A phone fades the cover into a solid page 58% of the way down. A
        // wide window is mostly short and wide, so that band reads as a hard
        // edge: there the cover runs the full height and only the very
        // bottom settles into the page colour.
        final extendCover =
            this.extendCover || Features.current.has(Feature.desktopLayouts);
        return Stack(fit: StackFit.expand, children: [
          Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: constraints.maxHeight * (extendCover ? 1 : .58),
              child: ClipRect(
                  child: tv
                      ? Transform.scale(
                          scale: 1.15,
                          child: _PlayerCoverImage(song: song, pixels: 12))
                      : ImageFiltered(
                      imageFilter: ui.ImageFilter.blur(sigmaX: 32, sigmaY: 32),
                      child: Transform.scale(
                          scale: 1.15,
                          // Heavy blur makes a small source image sufficient.
                          // This matches palette extraction and lets the
                          // backdrop reuse its cached artwork request.
                          child: _PlayerCoverImage(song: song, pixels: 96))))),
          Positioned.fill(
              child: DecoratedBox(
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: extendCover
                              ? const [0, .48, .82, 1]
                              : const [0, .18, .42, .58, 1],
                          // Studio: the artwork is an ambient wash, never a
                          // loud field behind text.
                          colors: extendCover
                              ? [
                                  surface.withValues(alpha: .46),
                                  surface.withValues(alpha: .58),
                                  surface.withValues(alpha: .8),
                                  surface,
                                ]
                              : [
                                  surface.withValues(alpha: .5),
                                  surface.withValues(alpha: .64),
                                  surface.withValues(alpha: .88),
                                  surface,
                                  surface,
                                ])))),
        ]);
      });
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
      padding: EdgeInsets.only(bottom: DesktopTokens.of(context).headingGap),
      child: Text(text,
          style: _compact
              ? Theme.of(context).textTheme.titleMedium
              : Theme.of(context).textTheme.titleLarge));
}

class EmptyView extends StatelessWidget {
  const EmptyView(
      {super.key,
      required this.title,
      required this.message,
      this.icon = Icons.library_music_outlined,
      this.illustration,
      this.action});
  final String title, message;
  final IconData icon;
  final Widget? illustration;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    if (_compact) {
      final theme = Theme.of(context);
      return Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 24, 16, 24),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        illustration ??
                            PhosphorAssetIcon.fromMaterialIcon(icon,
                                size: 40,
                                color: theme.colorScheme.onSurfaceVariant),
                        const SizedBox(height: 12),
                        Text(title, style: theme.textTheme.titleMedium),
                        const SizedBox(height: 4),
                        Text(message,
                            style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant)),
                        if (action != null)
                          Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: action!)
                      ]))));
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        illustration ??
            PhosphorAssetIcon.fromMaterialIcon(icon,
                size: 36,
                color: Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(height: 16),
        Text(title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(message, textAlign: TextAlign.center),
        if (action != null)
          Padding(padding: const EdgeInsets.only(top: 16), child: action!)
      ]));
  }
}

/// A rail entry that opens a page instead of switching tab.
class _RailAction extends StatelessWidget {
  const _RailAction(
      {super.key,
      required this.icon,
      required this.label,
      required this.onTap});
  final String icon, label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
      button: true,
      label: label,
      child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                PhosphorAssetIcon(name: icon),
                const SizedBox(height: 4),
                ExcludeSemantics(
                    child: Text(label,
                        style: Theme.of(context).textTheme.labelMedium)),
              ]))));
}

class AppNavigation extends StatelessWidget {
  const AppNavigation(
      {super.key,
      required this.s,
      this.rail = false,
      this.nested = false,
      this.mark});
  final MusicSession s;
  final bool rail, nested;

  /// The rail button of the tool page showing ("equalizer", "settings").
  final String? mark;

  static const labels = ['Home', 'Search', 'Library', 'Explore'];
  static const icons = ['house', 'magnifying-glass', 'music-notes', 'sparkle'];

  void _selectTab(BuildContext c, int tab) {
    s.selectTab(tab);
    if (nested) Navigator.of(c).popUntil((r) => r.isFirst);
  }

  /// Selected tabs draw the filled glyph, so the state is shape as well as
  /// colour.
  static const selectedIcons = [
    'house-fill',
    'magnifying-glass-bold',
    'music-notes-fill',
    'sparkle-fill'
  ];

  Widget _icon(int tab, {bool selected = false}) =>
      PhosphorAssetIcon(name: selected ? selectedIcons[tab] : icons[tab]);

  Widget _record(BuildContext context) => Opacity(
      opacity: s.hasCurrent ? 1 : .38,
      child: SpinningRecordIcon(song: s.current, playing: s.playing));

  @override
  Widget build(BuildContext context) {
    if (rail && _compact) {
      return _ReportsRail(
          child: CompactRail(s: s, nested: nested, mark: mark));
    }
    if (rail) {
      return NavigationRail(
          selectedIndex: s.tab,
          onDestinationSelected: (i) => _selectTab(context, i),
          labelType: NavigationRailLabelType.all,
          leading: Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 12),
              child: Tooltip(
                  message: 'Player',
                  child: InkResponse(
                      key: const ValueKey('rail-player'),
                      onTap: s.hasCurrent ? () => openPlayer(context, s) : null,
                      child: _record(context)))),
          // Desktop windows keep Settings and the equalizer one click away.
          trailing: Features.current.has(Feature.desktopLayouts)
              ? Expanded(
                  child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                            if (Features.current.showsEqualizer)
                              _RailAction(
                                key: const ValueKey('rail-equalizer'),
                                icon: 'equalizer',
                                label: 'Equalizer',
                                onTap: () =>
                                    openScreen(context, EqualizerPage(s: s))),
                            const SizedBox(height: 8),
                            _RailAction(
                                key: const ValueKey('rail-settings'),
                                icon: 'gear-six',
                                label: 'Settings',
                                onTap: () => openSettings(context, s)),
                          ]))))
              : null,
          destinations: List.generate(
              labels.length,
              (i) => NavigationRailDestination(
                  icon: _icon(i),
                  selectedIcon: _icon(i, selected: true),
                  label: Text(labels[i]))));
    }
    final explore = s.tab == NavigationViewModel.explore && !nested;
    final slot = s.tab;
    final slots = labels.length;
    return MediaQuery.removePadding(
        context: context,
        removeTop: true,
        child: SizedBox(
            height: 64,
            child: Stack(fit: StackFit.expand, children: [
              NavigationBar(
                  height: 64,
                  // Explore is full-bleed: the bar floats over the feed.
                  backgroundColor: explore ? Colors.transparent : null,
                  labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
                  animationDuration:
                      motionDuration(context, StudioMotion.navigation),
                  selectedIndex: slot,
                  onDestinationSelected: (i) => _selectTab(context, i),
                  destinations: [
                    for (var i = 0; i < slots; i++)
                      NavigationDestination(
                          icon: _icon(i),
                          selectedIcon: _icon(i, selected: true),
                          label: labels[i]),
                  ]),
              IgnorePointer(
                  child: AnimatedAlign(
                      duration:
                          motionDuration(context, StudioMotion.navigation),
                      curve: StudioMotion.standard,
                      alignment: AlignmentDirectional(
                          (2 * slot + 1 - slots) / (slots - 1), 1),
                      child: FractionallySizedBox(
                          widthFactor: 1 / slots,
                          child: Center(
                              heightFactor: 1,
                              child: Container(
                                  width: 16,
                                  height: 3,
                                  margin: const EdgeInsets.only(bottom: 6),
                                  decoration: BoxDecoration(
                                      color: context.studio.foreground,
                                      borderRadius:
                                          BorderRadius.circular(2))))))),
            ])));
  }
}

class SpinningRecordIcon extends StatefulWidget {
  const SpinningRecordIcon(
      {super.key, required this.song, required this.playing, this.size = 40});
  final Song song;
  final bool playing;
  final double size;

  @override
  State<SpinningRecordIcon> createState() => _SpinningRecordIconState();
}

class _SpinningRecordIconState extends State<SpinningRecordIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rotation = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 4200));

  @override
  void initState() {
    super.initState();
    if (widget.playing) _rotation.repeat();
  }

  @override
  void didUpdateWidget(covariant SpinningRecordIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.playing && !_rotation.isAnimating) {
      _rotation.repeat();
    } else if (!widget.playing && _rotation.isAnimating) {
      _rotation.stop();
    }
  }

  @override
  void dispose() {
    _rotation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: widget.size,
        child: RotationTransition(
          turns: _rotation,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [
                Color(0xFF44464B),
                Color(0xFF17181B),
                Color(0xFF08090B),
              ]),
            ),
            child: Stack(alignment: Alignment.center, children: [
              for (final inset in [3.0, 6.0, 9.0])
                Positioned.fill(
                  child: Padding(
                    padding: EdgeInsets.all(inset),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: const Color(0x40FFFFFF), width: .5),
                      ),
                    ),
                  ),
                ),
              SizedBox.square(
                dimension: widget.size * .76,
                child: ClipOval(
                  child: _PlayerCoverImage(song: widget.song, pixels: 64),
                ),
              ),
              Container(
                width: max(3, widget.size * .085),
                height: max(3, widget.size * .085),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Theme.of(context).colorScheme.surface,
                  border: Border.all(color: const Color(0xCCFFFFFF), width: .6),
                ),
              ),
            ]),
          ),
        ),
      );
}

/// A toggle's icon (shuffle, repeat, filters): full foreground with a dot
/// beneath when on, muted when off. The dot keeps the state readable
/// without colour.
class ToggleGlyph extends StatelessWidget {
  const ToggleGlyph(
      {super.key, required this.name, required this.selected, this.size});
  final String name;
  final bool selected;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final studio = context.studio;
    final extent = PhosphorAssetIcon.resolve(size);
    // The dot hangs below the glyph without adding height, so a toggle
    // fits the same button box as its neighbours.
    return SizedBox.square(
        dimension: extent,
        child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
          PhosphorAssetIcon(
              name: name,
              size: size,
              color: selected ? studio.foreground : studio.foregroundSecondary),
          Positioned(
              bottom: -7,
              child: AnimatedOpacity(
                  opacity: selected ? 1 : 0,
                  duration: motionDuration(context, StudioMotion.state),
                  child: Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                          color: studio.foreground, shape: BoxShape.circle)))),
        ]));
  }
}

class PhosphorAssetIcon extends StatelessWidget {
  const PhosphorAssetIcon(
      {super.key,
      required this.name,
      this.size,
      this.color,
      this.fixed = false});
  factory PhosphorAssetIcon.fromMaterialIcon(IconData icon,
          {Key? key, double? size, Color? color}) =>
      PhosphorAssetIcon(
          key: key,
          name:
              _phosphorNamesByMaterialCodePoint[icon.codePoint] ?? 'musicNotes',
          size: size,
          color: color);
  final String name;

  /// The phone size; null is the standard 24.
  final double? size;
  final Color? color;

  /// Draws [size] as given. Otherwise the compact desktop draws icons at four
  /// fifths of the phone size (20 becomes 16) and the standard icon at 16.
  final bool fixed;

  /// The drawn size for a phone size of [size].
  static double resolve(double? size, {bool fixed = false}) {
    if (fixed && size != null) return size;
    if (!DesktopTokens.enabled) return size ?? 24;
    return size == null ? 16 : (size * .8).roundToDouble();
  }

  @override
  Widget build(BuildContext context) {
    final assetName = name.replaceAllMapped(
        RegExp('[A-Z]'), (match) => '-${match.group(0)!.toLowerCase()}');
    final drawn = resolve(size, fixed: fixed);
    // Like Material's Icon: keep the glyph at its size and centre it when a
    // parent (an input's prefix slot, a tight button) forces a larger box.
    return Align(
        widthFactor: 1,
        heightFactor: 1,
        child: SvgPicture.asset('assets/icons/phosphor/light/$assetName.svg',
            width: drawn,
            height: drawn,
            excludeFromSemantics: true,
            colorFilter: ColorFilter.mode(
                color ??
                    IconTheme.of(context).color ??
                    Theme.of(context).colorScheme.onSurfaceVariant,
                BlendMode.srcIn)));
  }
}

final _phosphorNamesByMaterialCodePoint = <int, String>{
  Icons.add.codePoint: 'plus',
  Icons.all_inclusive.codePoint: 'infinity',
  Icons.bedtime_outlined.codePoint: 'moon',
  Icons.sensors.codePoint: 'radio',
  Icons.playlist_add.codePoint: 'listPlus',
  Icons.timer_outlined.codePoint: 'timer',
  Icons.queue_play_next.codePoint: 'arrowBendDownRight',
  Icons.album.codePoint: 'vinylRecord',
  Icons.album_outlined.codePoint: 'vinylRecord',
  Icons.arrow_back.codePoint: 'arrowLeft',
  Icons.auto_awesome_outlined.codePoint: 'sparkle',
  Icons.bookmark_add_outlined.codePoint: 'bookmarkSimple',
  Icons.bookmark_border.codePoint: 'bookmarkSimple',
  Icons.check.codePoint: 'check',
  Icons.check_circle.codePoint: 'checkCircle',
  Icons.chevron_right.codePoint: 'caretRight',
  Icons.circle.codePoint: 'circle',
  Icons.circle_outlined.codePoint: 'circle',
  Icons.close.codePoint: 'x',
  Icons.cloud_off_outlined.codePoint: 'cloudSlash',
  Icons.delete_outline.codePoint: 'trash',
  Icons.download_done.codePoint: 'downloadSimple',
  Icons.download_outlined.codePoint: 'downloadSimple',
  Icons.drag_handle.codePoint: 'dotsSixVertical',
  Icons.equalizer.codePoint: 'equalizer',
  Icons.error_outline.codePoint: 'warningCircle',
  Icons.expand_more.codePoint: 'caretDown',
  Icons.favorite.codePoint: 'heartFill',
  Icons.favorite_border.codePoint: 'heart',
  Icons.folder_outlined.codePoint: 'folderSimple',
  Icons.graphic_eq.codePoint: 'waveform',
  Icons.headphones.codePoint: 'headphones',
  Icons.history.codePoint: 'clockCounterClockwise',
  Icons.home_outlined.codePoint: 'house',
  Icons.info_outline.codePoint: 'info',
  Icons.library_music_outlined.codePoint: 'musicNotes',
  Icons.lyrics_outlined.codePoint: 'textAa',
  Icons.more_horiz.codePoint: 'dotsThree',
  Icons.music_note.codePoint: 'musicNote',
  Icons.nightlight.codePoint: 'moon',
  Icons.nightlight_round.codePoint: 'moon',
  Icons.north_west.codePoint: 'arrowUpLeft',
  Icons.offline_pin_outlined.codePoint: 'cloudCheck',
  Icons.pause.codePoint: 'pause',
  Icons.palette_outlined.codePoint: 'palette',
  Icons.person.codePoint: 'user',
  Icons.person_outline.codePoint: 'user',
  Icons.phone_android.codePoint: 'deviceMobile',
  Icons.play_arrow_rounded.codePoint: 'play',
  Icons.play_circle_outline.codePoint: 'playCircle',
  Icons.queue_music.codePoint: 'queue',
  Icons.radio_button_unchecked.codePoint: 'circle',
  Icons.refresh.codePoint: 'arrowClockwise',
  Icons.remove.codePoint: 'minus',
  Icons.remove_circle_outline.codePoint: 'minusCircle',
  Icons.repeat.codePoint: 'repeat',
  Icons.repeat_one.codePoint: 'repeatOnce',
  Icons.restart_alt.codePoint: 'arrowCounterClockwise',
  Icons.search.codePoint: 'magnifyingGlass',
  Icons.search_off.codePoint: 'magnifyingGlassMinus',
  Icons.settings_outlined.codePoint: 'gearSix',
  Icons.shuffle.codePoint: 'shuffle',
  Icons.skip_next.codePoint: 'skipForward',
  Icons.skip_previous.codePoint: 'skipBack',
  Icons.sort_by_alpha.codePoint: 'sortAscending',
  Icons.speaker_outlined.codePoint: 'speakerHigh',
  Icons.tune.codePoint: 'slidersHorizontal',
  Icons.widgets_outlined.codePoint: 'squaresFour',
  Icons.copy_all_outlined.codePoint: 'copy',
  Icons.backup_outlined.codePoint: 'fileArrowDown',
  Icons.waves.codePoint: 'waves',
  Icons.wifi_off.codePoint: 'wifiSlash',
  Icons.wifi_outlined.codePoint: 'wifiHigh',
};

class DetailFrame extends StatelessWidget {
  const DetailFrame(
      {super.key,
      required this.s,
      required this.title,
      required this.child,
      this.actions = const [],
      this.transport = true,
      this.section = false,
      this.showTitle = true,
      this.narrow = false,
      this.railMark,
      this.backdropSong,
      this.edgeToEdge = false});
  final MusicSession s;
  final String title;
  final Widget child;

  /// See [Page.edgeToEdge].
  final bool edgeToEdge;

  /// The artwork behind an album or playlist header. Null pages (lists,
  /// settings, tools) sit on the monochrome canvas.
  final Song? backdropSong;
  final List<Widget> actions;
  final bool transport;
  final bool section;

  /// On the compact desktop the title is part of the page, under the top bar.
  /// Pages that draw their own heading (a collection's hero, the Equalizer's
  /// toolbar) turn it off.
  final bool showTitle;

  /// Settings-style pages: on the compact desktop their content is a 760 px
  /// column at the left, not the full width.
  final bool narrow;

  /// Rail button to show as selected on a tool page.
  final String? railMark;

  /// Shell chrome (rail, now playing bar, panel) around the page. The compact
  /// desktop keeps it on Settings and the Equalizer too.
  bool _chrome(BuildContext context) =>
      transport ||
      (_compact && MediaQuery.sizeOf(context).width >= desktopRailWidth);

  /// With the desktop shell the title bar sits in the middle column, between
  /// the rail and the side panel, not across the whole window.
  bool _barInContent(BuildContext context) =>
      (!section || _compact) &&
      _chrome(context) &&
      Features.current.has(Feature.desktopShell) &&
      MediaQuery.sizeOf(context).width >= desktopRailWidth;

  AppBar _appBar(BuildContext context) => AppBar(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      forceMaterialTransparency: true,
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle: studioOverlayStyle(context),
      title: Row(children: [
        Expanded(
            child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis)),
        const SizedBox(width: 12),
        const Brand(showMark: false),
      ]),
      actions: actions);

  /// Phone pages with transport float the mini player over their bottom.
  Widget _dock(BuildContext context, Widget page) => transport &&
          MediaQuery.sizeOf(context).width < desktopRailWidth &&
          !Features.current.has(Feature.desktopShell)
      ? MiniPlayerDock(s: s, child: page)
      : page;

  Widget _detailBody(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= desktopRailWidth;
    final desktop =
        Features.current.has(Feature.desktopShell) && _chrome(context);
    final content = Expanded(
        child: Column(children: [
      if (_barInContent(context))
        if (_compact)
          DesktopTopBar(s: s, actions: actions)
        else
          SizedBox(height: kToolbarHeight, child: _appBar(context)),
      if (_barInContent(context) && _compact && showTitle && !section)
        Align(
            alignment: Alignment.centerLeft,
            child: Padding(
                padding: EdgeInsets.fromLTRB(
                    DesktopTokens.of(context).gutter, 4, 24, 8),
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.headlineLarge))),
      Expanded(
          child: _dock(
              context,
              Align(
                  alignment:
                      _compact && narrow ? Alignment.topLeft : Alignment.center,
              child: ConstrainedBox(
                  constraints: BoxConstraints(
                      maxWidth: _compact && wide
                          ? (narrow ? 760 : 1800)
                          : contentWidth),
                  child: section
                      ? Page(title: title, edgeToEdge: edgeToEdge, child: child)
                      : edgeToEdge
                          ? FrameGutter(
                              gutter: _compact && wide
                                  ? DesktopTokens.of(context).gutter
                                  : PageGutter.phone,
                              child: Entrance(child: child))
                      : _compact && wide
                          // Pages pad themselves by 16; the gutter is 24.
                          ? Padding(
                              padding: EdgeInsets.symmetric(
                                  horizontal:
                                      DesktopTokens.of(context).gutter - 16),
                              child: Entrance(child: child))
                          : Entrance(child: child))))),
      if (desktop && !wide) NowPlayingBar.maybe(s, compact: true),
      if (transport && !wide) AppNavigation(s: s, nested: true)
    ]));
    final row = Row(children: [
      if (_chrome(context) && wide)
        AppNavigation(s: s, rail: true, nested: true, mark: railMark),
      content,
      if (desktop) DesktopPanelSlot(s: s),
    ]);
    if (!desktop) return row;
    final withPanel = Stack(fit: StackFit.expand, children: [
      Positioned.fill(child: row),
      DesktopPanelOverlay(s: s),
    ]);
    if (!wide) return withPanel;
    return Column(children: [
      Expanded(child: withPanel),
      NowPlayingBar.maybe(s, compact: false),
    ]);
  }

  Widget _embedded(BuildContext context, SettingsPaneScope pane) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(children: [
            InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: pane.close,
                child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                    child: Text('Settings',
                        style: theme.textTheme.titleMedium
                            ?.copyWith(color: muted)))),
            PhosphorAssetIcon(name: 'caret-right', size: 20, color: muted),
            Expanded(
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium)),
          ])),
      Expanded(
          child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: child))),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final pane = _compact ? SettingsPaneScope.maybeOf(context) : null;
    if (pane != null) return _embedded(context, pane);
    return _framed(context);
  }

  Widget _framed(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.navigation, SessionAspect.track],
      builder: (context) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: studioOverlayStyle(context),
          child: Scaffold(
              extendBodyBehindAppBar: !section,
              backgroundColor: Colors.transparent,
              appBar: section || _barInContent(context) ? null : _appBar(context),
              body: Stack(children: [
                Positioned.fill(
                    child: backdropSong == null || section
                        // Lists, settings and tools sit on the canvas.
                        ? ColoredBox(color: context.studio.canvas)
                        : TrackBackdrop(song: backdropSong!)),
                SafeArea(
                  top: false,
                  child: Padding(
                      padding: EdgeInsets.only(
                          top: section || _barInContent(context)
                              ? 0
                              : MediaQuery.paddingOf(context).top +
                                  kToolbarHeight),
                      child: _detailBody(context)),
                )
              ]))));
}

class TrackRow extends StatelessWidget {
  const TrackRow(
      {super.key,
      required this.song,
      required this.s,
      this.onPlay,
      this.showDownload = false,
      this.sizeLabel,
      this.columns = false,
      this.index,
      this.onSelect});
  final Song song;
  final MusicSession s;
  final VoidCallback? onPlay;
  final bool showDownload;

  /// File size shown in its own compact column (Downloads).
  final String? sizeLabel;

  /// Desktop table form: an album column and a time column, with the hover
  /// buttons taking the place of the time. Pair it with [TrackTableHeader].
  final bool columns;

  /// The 1-based place in a numbered table (compact desktop): the number
  /// column shows it, a play glyph on hover, and bars on the current song.
  final int? index;

  /// Ctrl+click (⌘-click on macOS, false) or Shift+click (true) picks the row instead of
  /// playing it, for lists that support picking several songs.
  final void Function(bool range)? onSelect;

  /// Play next and More, shown while the mouse is on the row.
  List<Widget> _hoverButtons(BuildContext context) => [
        IconButton(
            tooltip: 'Play next',
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            padding: EdgeInsets.zero,
            icon: const PhosphorAssetIcon(
                name: 'arrow-bend-down-right', size: 20),
            onPressed: () => s.addToQueue(song, next: true)),
        Builder(
            builder: (buttonContext) => IconButton(
                tooltip: 'More',
                constraints:
                    const BoxConstraints.tightFor(width: 40, height: 40),
                padding: EdgeInsets.zero,
                icon: const PhosphorAssetIcon(name: 'dots-three', size: 20),
                onPressed: () {
                  final menu = buttonContext
                      .getInheritedWidgetOfExactType<_ActionMenuScope>();
                  if (menu != null) {
                    menu.open(buttonContext);
                  } else {
                    showActionMenuFor(
                        buttonContext, trackActions(context, s, song));
                  }
                })),
      ];

  /// Width of the like, time and more cells at the end of a compact row.
  /// Fixed so [TrackTableHeader] lines up with every row.
  static double compactTrailingWidth({required bool showDownload}) =>
      32 + 52 + 32 + (showDownload ? 32 : 0);

  /// The 52 px row of the compact desktop (docs/DESKTOP_COMPACT.md §4.3):
  /// 40 art with a hover play glyph, title and artist, an optional album
  /// column, then like, duration and more. Hover shows like and more; the
  /// time is always there.
  Widget _compactRow(BuildContext context,
      {required bool hovered,
      required bool pointer,
      required bool active,
      required double? progress}) {
    final tokens = DesktopTokens.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final current = s.current.id == song.id;
    final liked = s.likes.contains(song.id);
    final showActions = hovered || !pointer;
    final downloaded = s.downloaded.contains(song.id);
    final numbered = index != null;
    Widget numberCell() => SizedBox(
        width: 32,
        child: Align(
            alignment: Alignment.centerRight,
            child: hovered
                ? PhosphorAssetIcon(
                    name: active ? 'pause-fill' : 'play-fill',
                    size: 20,
                    color: scheme.onSurface)
                : current && s.playing
                    ? PhosphorAssetIcon(
                        name: 'waveform', size: 20, color: scheme.primary)
                    : Text('$index',
                        style: theme.textTheme.bodyMedium?.copyWith(
                            fontFeatures: const [
                              ui.FontFeature.tabularFigures()
                            ],
                            color: current
                                ? scheme.primary
                                : scheme.onSurfaceVariant))));
    Widget art() => SizedBox.square(
        dimension: tokens.rowArt,
        child: Stack(fit: StackFit.expand, children: [
          Art(song: song, size: tokens.rowArt),
          if (!numbered && (hovered || (current && s.playing)))
            Positioned.fill(
                child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: ColoredBox(
                        color: Colors.black.withValues(alpha: .5),
                        child: Center(
                            child: PhosphorAssetIcon(
                                name: hovered
                                    ? (active ? 'pause-fill' : 'play-fill')
                                    : 'waveform',
                                size: 20,
                                color: Colors.white))))),
        ]));
    final titleStyle = theme.textTheme.titleSmall?.copyWith(
        color: current ? scheme.primary : null,
        fontWeight: current ? FontWeight.w700 : FontWeight.w500);
    final detail = progress != null
        ? '${switch (s.downloads.state.stages[song.id]) {
            'converting' => 'Converting to MP3',
            'saving' => 'Saving',
            _ => 'Downloading'
          }} ${(progress * 100).round()}%'
        : s.downloads.state.errors[song.id] ??
            (song.isLocal ? '${song.artist} · ${song.localLabel}' : song.artist);
    Widget cell(double width, Widget child) =>
        SizedBox(width: width, child: Center(child: child));
    return Padding(
        padding: EdgeInsets.symmetric(
            horizontal: 8, vertical: (tokens.rowHeight - tokens.rowArt) / 2),
        child: Row(children: [
          if (numbered) ...[numberCell(), const SizedBox(width: 12)],
          art(),
          const SizedBox(width: 12),
          Expanded(
              flex: columns ? 3 : 1,
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(song.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: titleStyle),
                    if (progress != null) ...[
                      Text(detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall),
                      const SizedBox(height: 2),
                      LinearProgressIndicator(
                          value: progress, minHeight: 2, color: scheme.primary)
                    ] else
                      Text(detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall),
                  ])),
          if (columns)
            Expanded(
                flex: 2,
                child: Text(song.album,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: scheme.onSurfaceVariant))),
          if (sizeLabel != null)
            cell(
                72,
                Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: Text(sizeLabel!,
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant))))),
          if (showDownload)
            cell(
                32,
                progress != null || downloaded || showActions
                    ? IconButton(
                        tooltip: progress != null
                            ? 'Cancel download'
                            : downloaded
                                ? 'Delete downloaded file'
                                : 'Download ${song.title}',
                        onPressed: () => requestTrackDownload(context, s, song),
                        icon: _DownloadMotionIcon(
                            downloaded: downloaded,
                            progress: progress,
                            showCancel: true,
                            size: 16))
                    : const SizedBox.shrink()),
          cell(
              32,
              showActions || liked
                  ? IconButton(
                      tooltip: liked ? 'Unlike' : 'Like',
                      onPressed: () => s.like(song),
                      icon: PhosphorAssetIcon(
                          name: liked ? 'heart-fill' : 'heart',
                          color: liked ? scheme.primary : null))
                  : const SizedBox.shrink()),
          SizedBox(
              width: 52,
              child: Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Text(formatSongDuration(song.duration),
                          style: theme.textTheme.bodySmall?.copyWith(
                              fontFeatures: const [
                                ui.FontFeature.tabularFigures()
                              ]))))),
          cell(
              32,
              showActions
                  ? Builder(
                      builder: (buttonContext) => IconButton(
                          tooltip: 'More',
                          onPressed: () {
                            final menu =
                                buttonContext.getInheritedWidgetOfExactType<
                                    _ActionMenuScope>();
                            if (menu != null) {
                              menu.open(buttonContext);
                            } else {
                              showActionMenuFor(buttonContext,
                                  trackActions(context, s, song));
                            }
                          },
                          icon: const PhosphorAssetIcon(name: 'dots-three')))
                  : const SizedBox.shrink()),
        ]));
  }

  /// The phone row: 56 art, title and artist, optional download, and a
  /// play control. The current song gets a surface fill, a waveform glyph
  /// and a heavier title, so the state never rests on colour alone.
  Widget _phoneRow(BuildContext context,
      {required bool hovered,
      required bool active,
      required bool current,
      required double? progress}) {
    final theme = Theme.of(context);
    final studio = context.studio;
    final downloaded = s.downloaded.contains(song.id);
    final subtitle = progress != null
        ? '${switch (s.downloads.state.stages[song.id]) {
            'converting' => 'Converting to MP3',
            'saving' => 'Saving',
            _ => 'Downloading'
          }} ${(progress * 100).round()}%'
        : s.downloads.state.errors[song.id] ??
            (song.isLocal
                ? 'By ${song.artist} · ${song.localLabel}'
                : 'By ${song.artist}');
    final error = progress == null && s.downloads.state.errors[song.id] != null;
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.s8, vertical: Space.s8),
        child: Row(children: [
          SizedBox.square(dimension: 56, child: Art(song: song, size: 56)),
          const SizedBox(width: Space.s12),
          Expanded(
              flex: columns ? 3 : 1,
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      if (current) ...[
                        PhosphorAssetIcon(
                            name: 'waveform',
                            size: 16,
                            fixed: true,
                            color: studio.foreground),
                        const SizedBox(width: Space.s4),
                      ],
                      Expanded(
                          child: Text(song.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                  fontSize: 15,
                                  height: 22 / 15,
                                  fontWeight: current
                                      ? FontWeight.w600
                                      : FontWeight.w500))),
                    ]),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: 13,
                            height: 18 / 13,
                            color: error
                                ? studio.negative
                                : studio.foregroundSecondary)),
                    if (progress != null) ...[
                      const SizedBox(height: Space.s4),
                      LinearProgressIndicator(value: progress, minHeight: 2),
                    ],
                  ])),
          if (columns) ...[
            Expanded(
                flex: 2,
                child: Text(song.album,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: studio.foregroundSecondary))),
            SizedBox(
                width: TrackTableHeader.timeWidth,
                child: hovered
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: _hoverButtons(context))
                    : Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                            padding: const EdgeInsets.only(right: Space.s8),
                            child: Text(formatSongDuration(song.duration),
                                style: theme.textTheme.labelSmall)))),
          ] else if (hovered)
            ..._hoverButtons(context),
          if (showDownload)
            IconButton(
                tooltip: progress != null
                    ? 'Cancel download'
                    : downloaded
                        ? 'Delete downloaded file'
                        : 'Download ${song.title}',
                constraints: const BoxConstraints.tightFor(width: 44, height: 44),
                padding: EdgeInsets.zero,
                icon: _DownloadMotionIcon(
                    downloaded: downloaded,
                    progress: progress,
                    showCancel: true),
                onPressed: () => requestTrackDownload(context, s, song)),
          _RowPlayButton(
              label: song.title,
              active: active,
              onPressed: onPlay ?? () => s.play(song)),
        ]));
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.track, SessionAspect.downloads],
      builder: (context) {
        final current = s.current.id == song.id;
        final active = current && s.playing;
        final progress = s.downloading[song.id];
        final radius = BorderRadius.circular(_compact ? 6 : Radii.control);
        return DraggableSong(
            song: song,
            // The row gives a little under the finger.
            child: PressScale(
                builder: (context, onHighlight) => AnimatedContainer(
                duration: motionDuration(context, StudioMotion.state),
                curve: StudioMotion.standard,
                decoration: BoxDecoration(
                    borderRadius: radius,
                    color: current && !_compact
                        ? context.studio.surface
                        : Colors.transparent),
                child: Material(
                    color: Colors.transparent,
                    borderRadius: radius,
                    clipBehavior: Clip.antiAlias,
                    child: HoverBuilder(
                        builder: (context, hovered, pointer) => ActionMenuArea(
                            actions: (menuContext) =>
                                trackActions(menuContext, s, song),
                            playlist: (s, song),
                            child: CallbackShortcuts(
                                bindings: {
                                  if (Features.current
                                      .has(Feature.desktopInput))
                                    primaryShortcut(
                                            LogicalKeyboardKey.keyC):
                                        () => _copyTrack(context, song),
                                },
                                child: InkWell(
                                    borderRadius: radius,
                                    onHighlightChanged: onHighlight,
                                    onTap: () {
                                      final keys = HardwareKeyboard.instance;
                                      if (onSelect != null &&
                                          (primaryModifierPressed ||
                                              keys.isShiftPressed)) {
                                        onSelect!(keys.isShiftPressed);
                                      } else {
                                        (onPlay ?? () => s.play(song))();
                                      }
                                    },
                                    // A mouse has the right-click menu; a held click is not
                                    // a gesture there.
                                    onLongPress: pointer
                                        ? null
                                        : () =>
                                            showTrackActions(context, s, song),
                                    child: _compact
                                        ? _compactRow(context,
                                            hovered: hovered,
                                            pointer: pointer,
                                            active: active,
                                            progress: progress)
                                        : _phoneRow(context,
                                            hovered: hovered,
                                            active: active,
                                            current: current,
                                            progress: progress)))))))));
      });
}

/// The play control at the end of a song row: a quiet glyph, and an ink
/// pause button while that song plays.
class _RowPlayButton extends StatelessWidget {
  const _RowPlayButton(
      {required this.label, required this.active, required this.onPressed});
  final String label;
  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final studio = context.studio;
    return IconButton(
        tooltip: active ? 'Pause $label' : 'Play $label',
        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
        padding: EdgeInsets.zero,
        isSelected: active,
        style: IconButton.styleFrom(
            shape: const CircleBorder(),
            backgroundColor: active ? studio.action : Colors.transparent,
            foregroundColor: active ? studio.onAction : studio.foreground),
        onPressed: onPressed,
        icon: AnimatedSwitcher(
            duration: motionDuration(context, StudioMotion.state),
            child: PhosphorAssetIcon(
                key: ValueKey(active),
                name: active ? 'pause-fill' : 'play-fill',
                size: 20,
                color: active ? studio.onAction : studio.foreground)));
  }
}

/// "m:ss" for a song length in seconds; empty when unknown.
String formatSongDuration(int seconds) => seconds <= 0
    ? ''
    : '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

/// Column titles for a list of [TrackRow]s in table form. [sort] and
/// [onSort] make Title and Artist clickable where the list can sort.
class TrackTableHeader extends StatelessWidget {
  const TrackTableHeader(
      {super.key,
      required this.showDownload,
      this.sort,
      this.onSort,
      this.numbered = false,
      this.sizeColumn = false,
      this.trailingWidth = 0});
  final bool showDownload;

  /// The rows carry a size cell ([TrackRow.sizeLabel]).
  final bool sizeColumn;

  /// The rows carry a number column ([TrackRow.index]).
  final bool numbered;
  final SongSort? sort;
  final double trailingWidth;
  final void Function(SongSort sort)? onSort;

  static const timeWidth = 84.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelMedium
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    Widget cell(String label, {SongSort? by, int flex = 1}) {
      final active = by != null && sort == by;
      final text = Text(label,
          style: active
              ? style?.copyWith(color: theme.colorScheme.primary)
              : style);
      return Expanded(
          flex: flex,
          child: by == null || onSort == null
              ? text
              : Align(
                  alignment: Alignment.centerLeft,
                  child: InkWell(
                      onTap: () => onSort!(by),
                      child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: text))));
    }

    if (_compact) {
      final tokens = DesktopTokens.of(context);
      final muted = theme.colorScheme.onSurfaceVariant;
      return DecoratedBox(
          decoration: BoxDecoration(
              border: Border(
                  bottom: BorderSide(
                      color: theme.colorScheme.outlineVariant, width: 1))),
          child: Padding(
              padding: EdgeInsets.fromLTRB(8, 0, 8 + 32 + trailingWidth, 0),
              child: SizedBox(
                  height: 32,
                  child: Row(children: [
                    if (numbered)
                      SizedBox(
                          width: 32,
                          child: Align(
                              alignment: Alignment.centerRight,
                              child: Text('#', style: style))),
                    if (numbered) const SizedBox(width: 12),
                    SizedBox(width: tokens.rowArt + 12),
                    cell('Title', by: SongSort.title, flex: 3),
                    cell('Album', by: SongSort.album, flex: 2),
                    if (sizeColumn)
                      SizedBox(
                          width: 72,
                          child: Align(
                              alignment: Alignment.centerRight,
                              child: Padding(
                                  padding: const EdgeInsets.only(right: 12),
                                  child: Text('Size', style: style)))),
                    SizedBox(width: 32 + (showDownload ? 32 : 0)),
                    SizedBox(
                        width: 52,
                        child: Align(
                            alignment: Alignment.centerRight,
                            child: Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Tooltip(
                                    message: 'Duration',
                                    child: PhosphorAssetIcon(
                                        name: 'clock', color: muted))))),
                  ]))));
    }
    return Padding(
        padding: EdgeInsets.fromLTRB(8 + 64 + 12, 0,
            8 + 48 + (showDownload ? 44 : 0) + trailingWidth, 0),
        child: Row(children: [
          cell('Title', by: SongSort.title, flex: 3),
          cell('Album', by: SongSort.album, flex: 2),
          SizedBox(
              width: timeWidth,
              child: Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Text('Time', style: style)))),
        ]));
  }
}

class _DownloadMotionIcon extends StatelessWidget {
  const _DownloadMotionIcon({
    required this.downloaded,
    this.progress,
    this.showCancel = false,
    this.size = 20,
  });
  final bool downloaded;
  final double? progress;
  final bool showCancel;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
      dimension: size,
      child: MotionSwitcher(
          duration: 240,
          child: progress == null
              ? PhosphorAssetIcon.fromMaterialIcon(
                  downloaded ? Icons.download_done : Icons.download_outlined,
                  key: ValueKey(downloaded),
                  size: size)
              : TweenAnimationBuilder<double>(
                  key: const ValueKey('progress'),
                  tween: Tween(end: progress!.clamp(0.0, 1.0)),
                  duration: motionDuration(context, StudioMotion.state),
                  builder: (context, value, _) => Stack(
                          fit: StackFit.expand,
                          alignment: Alignment.center,
                          children: [
                            CircularProgressIndicator(
                                value: value,
                                strokeWidth: 2,
                                backgroundColor: Theme.of(context)
                                    .colorScheme
                                    .outlineVariant),
                            if (showCancel)
                              PhosphorAssetIcon.fromMaterialIcon(Icons.close,
                                  size: size * .56),
                          ]))));
}

Future<void> requestTrackDownload(
    BuildContext context, MusicSession s, Song song) async {
  if (s.downloaded.contains(song.id)) {
    final remove = await showConfirmDialog(context,
        title: 'Delete downloaded file?',
        message: 'Remove “${song.title}” from device storage? Other apps will '
            'also lose access to this copy.',
        icon: 'trash',
        destructive: true,
        confirmLabel: 'Delete file');
    if (!remove) return;
  }
  s.download(song);
}

void _showHideUndo(BuildContext context, String message, VoidCallback undo) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
        content: Text(message),
        action: SnackBarAction(label: 'Undo', onPressed: undo)));
}

typedef TrackAction = ({String label, VoidCallback run});

String? _trackLink(Song song) {
  final id = song.videoId?.trim();
  if (id == null || id.isEmpty) return null;
  return Uri.https('music.youtube.com', '/watch', {'v': id}).toString();
}

Future<void> _copyTrack(BuildContext context, Song song,
    {bool linkOnly = false}) async {
  final link = _trackLink(song);
  final description = '${song.title} – ${song.artist}';
  if (linkOnly && link == null) return;
  await Clipboard.setData(ClipboardData(
      text:
          linkOnly ? link! : [description, if (link != null) link].join('\n')));
  if (context.mounted) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(linkOnly ? 'Link copied' : 'Song copied')));
  }
}

/// The actions for a song, in order. The phone sheet and the desktop
/// right-click menu both read this list.
List<TrackAction> trackActions(
    BuildContext context, MusicSession s, Song song) {
  TrackAction action(String label, VoidCallback run) =>
      (label: label, run: run);
  return [
    action('Play now', () => s.play(song)),
    if (song.isStream || !s.repository.isOnline)
      action('Start radio', () => s.startRadio(song)),
    // Steering the queue needs a provider to draw from.
    if (s.repository.isOnline && song.isStream)
      action('More like this', () {
        unawaited(s.autoplay.moreLike(song));
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
              content: Text('Autoplay leans toward ${song.title}')));
      }),
    if (s.playback.state.autoplayIds.contains(song.id)) ...[
      action('Not now', () => s.notNow(song)),
      if (s.autoplay.reasonFor(song.id) != null)
        action('Why this song', () => showWhyThisSong(context, s, song)),
    ],
    action('Play next', () => s.addToQueue(song, next: true)),
    action('Add to queue', () => s.addToQueue(song)),
    action('Add to playlist', () => showPlaylistPicker(context, s, song)),
    action(s.likes.contains(song.id) ? 'Unfavorite' : 'Favorite',
        () => s.like(song)),
    action('Go to artist', () => openArtist(context, s, song)),
    action('Go to album', () => openAlbum(context, s, song)),
    if (s.providerChain != null &&
        song.isStream &&
        s.current.id == song.id &&
        s.playback.activeSource != null)
      action('Try another source', () => showSourcePicker(context, s, song)),
    if (_trackLink(song) != null && Features.current.has(Feature.desktopMenus))
      action('Copy link', () => _copyTrack(context, song, linkOnly: true)),
    action('Not interested', () {
      s.hideTrack(song);
      _showHideUndo(context, 'Hidden from Home recommendations',
          () => s.unhideTrack(song.id));
    }),
    if (homeArtistKey(song).isNotEmpty)
      action('Don\'t recommend this artist', () {
        s.hideArtist(song);
        _showHideUndo(context, '${song.artist} hidden from Home',
            () => s.unhideArtist(homeArtistKey(song)));
      }),
    if (s.downloaded.contains(song.id) && !song.isLocal)
      action('Share audio file', () => s.downloads.share(song.id)),
    // Without downloads here only an existing file can still be removed.
    if (!song.isLocal &&
        (Features.current.has(Feature.downloads) ||
            s.downloaded.contains(song.id)))
      action(
          s.downloading.containsKey(song.id)
              ? 'Cancel download'
              : s.downloaded.contains(song.id)
                  ? 'Remove download'
                  : 'Download',
          () => requestTrackDownload(context, s, song)),
  ];
}

void showTrackActions(BuildContext context, MusicSession s, Song song) {
  if (TvLayout.of(context)) {
    unawaited(showTvTrackActions(context, s, song));
    return;
  }
  final actions = trackActions(context, s, song);
  showAdaptiveSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
          child: SingleChildScrollView(
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(song.title,
                            style: Theme.of(c).textTheme.titleLarge),
                        const SizedBox(height: 8),
                        for (final item in actions)
                          ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(item.label),
                              onTap: () {
                                Navigator.pop(c);
                                item.run();
                              })
                      ])))));
}

/// Desktop: the same actions as a menu at the pointer (right-click).
Future<void> showTrackMenu(
        BuildContext context, MusicSession s, Song song, Offset position) =>
    showActionMenu(context, trackActions(context, s, song), position);

/// Whether right-click and key-opened menus are on for this platform.
bool get contextMenusOn =>
    Features.current.has(Feature.desktopShell) ||
    Features.current.has(Feature.desktopMenus);

/// A menu of [actions] with its top-left corner at [position].
Future<void> showActionMenu(
    BuildContext context, List<TrackAction> actions, Offset position) async {
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final chosen = await showMenu<TrackAction>(
      context: context,
      position: RelativeRect.fromRect(
          position & const Size(1, 1), Offset.zero & overlay.size),
      items: [
        if (_compact)
          for (final (item, icon, rule) in _groupedActions(actions)) ...[
            if (rule) const PopupMenuDivider(height: 9),
            PopupMenuItem(
                value: item,
                height: 32,
                child: Row(children: [
                  if (icon != null) ...[
                    PhosphorAssetIcon(name: icon, size: 20),
                    const SizedBox(width: 12),
                  ],
                  Text(item.label),
                ])),
          ]
        else
          for (final item in actions)
            PopupMenuItem(value: item, height: 40, child: Text(item.label))
      ]);
  chosen?.run();
}

/// A menu of [actions] under the widget that [anchor] belongs to: for a
/// button, or for the Menu key on a focused row.
Future<void> showActionMenuFor(BuildContext anchor, List<TrackAction> actions) {
  final box = anchor.findRenderObject() as RenderBox?;
  if (box == null || !box.attached) return Future.value();
  final at = box.localToGlobal(Offset(box.size.width * .3, box.size.height));
  return showActionMenu(anchor, actions, at);
}

/// Opens [actions] on right-click, the Menu key and Shift+F10. Does nothing
/// when menus are off for the platform.
class ActionMenuArea extends StatelessWidget {
  const ActionMenuArea(
      {super.key, required this.actions, required this.child, this.playlist});
  final List<TrackAction> Function(BuildContext context) actions;
  final Widget child;
  final (MusicSession, Song)? playlist;

  @override
  Widget build(BuildContext context) {
    if (!contextMenusOn) return child;
    final target = playlist;
    if (target != null && Features.current.has(Feature.desktopMenus)) {
      return _TrackMenuAnchor(
          actions: actions, s: target.$1, song: target.$2, child: child);
    }
    return Builder(
        builder: (inner) => CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.contextMenu): () =>
                      showActionMenuFor(inner, actions(inner)),
                  const SingleActivator(LogicalKeyboardKey.f10, shift: true):
                      () => showActionMenuFor(inner, actions(inner)),
                },
                child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onSecondaryTapUp: (details) => showActionMenu(
                        inner, actions(inner), details.globalPosition),
                    child: child)));
  }
}

class _ActionMenuScope extends InheritedWidget {
  const _ActionMenuScope({required this.open, required super.child});
  final void Function(BuildContext anchor) open;

  @override
  bool updateShouldNotify(_ActionMenuScope oldWidget) => oldWidget.open != open;
}

class _TrackMenuAnchor extends StatefulWidget {
  const _TrackMenuAnchor(
      {required this.actions,
      required this.s,
      required this.song,
      required this.child});
  final List<TrackAction> Function(BuildContext) actions;
  final MusicSession s;
  final Song song;
  final Widget child;

  @override
  State<_TrackMenuAnchor> createState() => _TrackMenuAnchorState();
}

/// Where an action sits in the compact desktop menu: its group (groups are
/// split by a rule) and its icon.
({int group, String icon}) _menuMeta(String label) => switch (label) {
      'Play now' => (group: 0, icon: 'play'),
      'Play next' => (group: 0, icon: 'arrow-bend-down-right'),
      'Add to queue' => (group: 0, icon: 'queue'),
      'Add to playlist' => (group: 1, icon: 'list-plus'),
      'Favorite' => (group: 1, icon: 'heart'),
      'Unfavorite' => (group: 1, icon: 'heart-fill'),
      'Start radio' => (group: 2, icon: 'radio'),
      'More like this' => (group: 2, icon: 'sparkle'),
      'Not now' => (group: 2, icon: 'minus-circle'),
      'Why this song' => (group: 2, icon: 'info'),
      'Go to artist' => (group: 2, icon: 'user'),
      'Go to album' => (group: 2, icon: 'vinyl-record'),
      'Copy link' => (group: 2, icon: 'copy'),
      'Try another source' => (group: 2, icon: 'arrow-clockwise'),
      'Not interested' || "Don't recommend this artist" => (
          group: 3,
          icon: 'eye-slash'
        ),
      'Remove download' || 'Cancel download' => (group: 4, icon: 'trash'),
      _ => (group: 4, icon: 'download-simple'),
    };

/// [actions] ordered into groups with a rule between them.
List<(TrackAction, String?, bool)> _groupedActions(List<TrackAction> actions) {
  final sorted = [...actions.indexed]..sort((a, b) {
      final g = _menuMeta(a.$2.label).group - _menuMeta(b.$2.label).group;
      return g != 0 ? g : a.$1 - b.$1;
    });
  final out = <(TrackAction, String?, bool)>[];
  int? previous;
  for (final (_, action) in sorted) {
    final meta = _menuMeta(action.label);
    out.add((action, meta.icon, previous != null && previous != meta.group));
    previous = meta.group;
  }
  return out;
}

class _TrackMenuAnchorState extends State<_TrackMenuAnchor> {
  final _controller = MenuController();
  FocusNode? _previousFocus;
  List<TrackAction> _actions = const [];

  void _open(Offset position) {
    if (_controller.isOpen) _controller.close();
    _previousFocus = FocusManager.instance.primaryFocus;
    setState(() => _actions = widget.actions(context));
    _controller.open(position: position);
  }

  void _openAt(BuildContext anchor) {
    final from = anchor.findRenderObject();
    final to = context.findRenderObject();
    if (from is RenderBox && to is RenderBox && from.attached && to.attached) {
      _open(to.globalToLocal(
          from.localToGlobal(from.size.bottomLeft(Offset.zero))));
    }
  }

  @override
  Widget build(BuildContext context) => MenuAnchor(
      controller: _controller,
      consumeOutsideTap: true,
      onClose: () {
        final focus = _previousFocus;
        _previousFocus = null;
        if (focus?.context?.mounted == true) focus!.requestFocus();
      },
      menuChildren: [
        for (final (index, (action, icon, rule)) in (_compact
                ? _groupedActions(_actions)
                : [for (final a in _actions) (a, null as String?, false)])
            .indexed) ...[
          if (rule) const Divider(height: 9),
          if (action.label == 'Add to playlist')
            SubmenuButton(
                leadingIcon: icon == null ? null : PhosphorAssetIcon(name: icon, size: 20),
                menuChildren: [
              for (final title in widget.s.playlists)
                MenuItemButton(
                    onPressed: () => _addTracksToPlaylist(
                        context, widget.s, title, [widget.song]),
                    child: Text(title)),
              MenuItemButton(
                  onPressed: () async {
                    final title = await playlistNameDialog(context, widget.s);
                    if (title != null && mounted) {
                      _addTracksToPlaylist(
                          context, widget.s, title, [widget.song]);
                    }
                  },
                  child: const Text('New playlist…')),
            ], child: Text(action.label))
          else
            MenuItemButton(
                autofocus: index == 0,
                leadingIcon: icon == null ? null : PhosphorAssetIcon(name: icon, size: 20),
                trailingIcon: action.label == 'Play now'
                    ? Text('Enter', style: Theme.of(context).textTheme.labelSmall)
                    : null,
                onPressed: action.run,
                child: Text(action.label)),
        ],
      ],
      builder: (context, controller, child) => Builder(builder: (anchor) {
            void openFromKeyboard() => _openAt(anchor);
            return CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.contextMenu):
                      openFromKeyboard,
                  const SingleActivator(LogicalKeyboardKey.f10, shift: true):
                      openFromKeyboard,
                },
                child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onSecondaryTapUp: (details) => _open(details.localPosition),
                    child: _ActionMenuScope(open: _openAt, child: child!)));
          }),
      child: widget.child);
}

Future<String?> playlistNameDialog(BuildContext context, MusicSession s,
    {String? current}) async {
  final controller = TextEditingController(text: current);
  final form = PlaylistFormViewModel();
  final result = await showAppDialog<String>(
      context: context,
      builder: (c) => BlocBuilder<PlaylistFormViewModel, String?>(
          bloc: form,
          builder: (c, error) {
            void submit() {
              final name = controller.text.trim();
              final problem = current == null
                  ? s.createPlaylist(name)
                  : s.renamePlaylist(current, name);
              if (problem != null) {
                form.validate(problem);
              } else {
                Navigator.pop(c, name);
              }
            }

            return AppDialog(
                title: current == null ? 'Create playlist' : 'Rename playlist',
                icon: current == null ? 'list-plus' : null,
                width: 480,
                content: TextField(
                    autofocus: true,
                    controller: controller,
                    maxLength: 60,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                        labelText: 'Playlist name', errorText: error),
                    onChanged: (_) => form.validate(null),
                    onSubmitted: (_) => submit()),
                secondary: DialogAction.close(c),
                primary: DialogAction(current == null ? 'Create' : 'Save',
                    onPressed: submit));
          }));
  // Dispose after the dialog's closing transition has released its text field.
  Future<void>.delayed(const Duration(milliseconds: 300), controller.dispose);
  await form.close();
  return result;
}

void showPlaylistPicker(BuildContext context, MusicSession s, Song song) =>
    _showPlaylistPicker(context, s, [song]);

void _showPlaylistPicker(
    BuildContext context, MusicSession s, List<Song> tracks) {
  if (_compact) {
    unawaited(showCompactPlaylistPicker(context, s, tracks));
    return;
  }
  showAdaptiveSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
              child: ListView(shrinkWrap: true, children: [
            const ListTile(title: Text('Add to playlist')),
            for (final p in s.playlists)
              ListTile(
                  title: Text(p),
                  subtitle: Text('${s.playlistTracks[p]?.length ?? 0} tracks'),
                  onTap: () {
                    Navigator.pop(c);
                    _addTracksToPlaylist(context, s, p, tracks);
                  }),
            ListTile(
                leading: PhosphorAssetIcon.fromMaterialIcon(Icons.add),
                title: const Text('Create playlist'),
                onTap: () async {
                  Navigator.pop(c);
                  final name = await playlistNameDialog(context, s);
                  if (name != null) s.addPlaylistTracks(name, tracks);
                })
          ])));
}

void _addTracksToPlaylist(
    BuildContext context, MusicSession s, String title, List<Song> tracks) {
  final added = s.addPlaylistTracks(title, tracks);
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
      content: Text(added == 0 ? 'Already in $title' : 'Added to $title')));
}

class ArtworkCard extends StatelessWidget {
  const ArtworkCard(
      {super.key,
      required this.song,
      required this.onTap,
      this.title,
      this.artist = false,
      this.order = 0,
      this.collectionKind,
      this.artworkTag,
      this.animateEntrance = true,
      this.onPlay,
      this.actions,
      this.subtitle,
      this.playlist});
  final (MusicSession, Song)? playlist;
  final Song song;

  /// The line under the title; defaults to the song's artist.
  final String? subtitle;
  final VoidCallback onTap;

  /// Plays what the card stands for. Desktop shows it as a button over the
  /// artwork while the mouse is on the card.
  final VoidCallback? onPlay;

  /// What the right-click menu offers; none for no menu.
  final List<TrackAction> Function(BuildContext context)? actions;
  final String? title;
  final bool artist;
  final int order;
  final String? collectionKind;
  final Object? artworkTag;
  final bool animateEntrance;
  @override
  Widget build(BuildContext context) {
    final card = Material(
        color: Colors.transparent,
        child: HoverBuilder(
            builder: (context, hovered, pointer) => _menuArea(_PressMotion(
                onTap: onTap,
                child: Padding(
                    padding: EdgeInsets.all(_compact ? 8 : 0),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AspectRatio(
                              aspectRatio: 1,
                              child: Stack(fit: StackFit.expand, children: [
                                _artworkHero(
                                    context,
                                    artworkTag,
                                    artist && _compact
                                        ? ClipOval(
                                            child: Art(
                                                song: song,
                                                size: double.infinity))
                                        : collectionKind == null
                                            ? ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                        DesktopTokens.of(
                                                                context)
                                                            .cardArtRadius),
                                                child: Art(
                                                    song: song,
                                                    size: double.infinity))
                                            : collectionArtworkFrame(
                                                kind: collectionKind!,
                                                variant: order,
                                                child: Art(
                                                    song: song,
                                                    size: double.infinity))),
                                if (hovered && onPlay != null)
                                  Positioned(
                                      right: 8,
                                      bottom: 8,
                                      child: _compact
                                          ? IconButton(
                                              tooltip: 'Play',
                                              onPressed: onPlay,
                                              style: IconButton.styleFrom(
                                                  backgroundColor:
                                                      Theme.of(context)
                                                          .colorScheme
                                                          .primary,
                                                  shape: const CircleBorder(),
                                                  minimumSize:
                                                      const Size.square(40),
                                                  maximumSize:
                                                      const Size.square(40)),
                                              icon: PhosphorAssetIcon(
                                                  name: 'play-fill',
                                                  size: 20,
                                                  fixed: true,
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .onPrimary))
                                          : IconButton.filled(
                                              tooltip: 'Play',
                                              onPressed: onPlay,
                                              icon: const PhosphorAssetIcon(
                                                  name: 'play-fill',
                                                  size: 20))),
                              ])),
                          SizedBox(height: _compact ? Space.s8 : 6),
                          Text(title ?? (artist ? song.artist : song.album),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _compact
                                  ? Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600)
                                  : Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w500)),
                          Text(artist ? 'Artist' : subtitle ?? song.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _compact
                                  ? Theme.of(context).textTheme.bodySmall
                                  : Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(
                                          fontSize: 13,
                                          height: 18 / 13,
                                          color: context
                                              .studio.foregroundSecondary))
                        ]))))));
    return animateEntrance ? Entrance(order: order, child: card) : card;
  }

  Widget _menuArea(Widget child) => actions == null
      ? child
      : ActionMenuArea(actions: actions!, playlist: playlist, child: child);
}

class MiniPlayer extends StatefulWidget {
  const MiniPlayer({super.key, required this.s, this.onTap});

  /// Fixed height of the floating player; [MiniPlayerDock] pads pages by it.
  static const height = 64.0;
  final MusicSession s;
  final VoidCallback? onTap;
  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
  MusicSession get s => widget.s;
  bool _opening = false;
  Future<void> _open() async {
    if (_opening) return;
    final onTap = widget.onTap;
    if (onTap != null) {
      onTap();
      return;
    }
    _opening = true;
    try {
      await openPlayer(context, s);
    } finally {
      _opening = false;
    }
  }

  Offset _drag = Offset.zero;

  void _finishSwipe(DragEndDetails details) {
    final delta = _drag;
    _drag = Offset.zero;
    final velocity = details.velocity.pixelsPerSecond;
    if (delta.dx.abs() > delta.dy.abs()) {
      if (delta.dx.abs() >= 48 ||
          (delta.dx.abs() >= 16 &&
              velocity.dx.abs() >= 450 &&
              delta.dx.sign == velocity.dx.sign)) {
        s.next(delta.dx < 0 ? -1 : 1);
      }
    } else if (delta.dy <= -36 || (delta.dy <= -16 && velocity.dy <= -450)) {
      _open();
    }
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.track],
      builder: (context) {
        if (!s.hasCurrent) return const SizedBox.shrink();

        final theme = Theme.of(context);
        final studio = context.studio;
        final song = s.current;
        final slide = s.playback.state.trackSlide;
        const radius = BorderRadius.all(Radius.circular(Radii.card));
        // Frosted glass over the scrolling page: a translucent elevated
        // surface on a backdrop blur, so the content under the floating
        // player stays visible but the text keeps its contrast.
        final glass = studio.surfaceElevated.withValues(alpha: .72);
        return DecoratedBox(
          // The one shadow in the app: it lifts the floating player off the
          // page it covers (DESIGN_DECISIONS D8).
          decoration: const BoxDecoration(
            borderRadius: radius,
            boxShadow: [
              BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 24,
                  offset: Offset(0, 8)),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: Material(
                color: glass,
                shape: RoundedRectangleBorder(
                    borderRadius: radius,
                    side: BorderSide(color: studio.border)),
                clipBehavior: Clip.antiAlias,
                child: GestureDetector(
                  onPanStart: (_) => _drag = Offset.zero,
                  onPanUpdate: (details) => _drag += details.delta,
                  onPanEnd: _finishSwipe,
                  onPanCancel: () => _drag = Offset.zero,
                  child: InkWell(
                    onTap: _open,
                    // Chrome keeps one height: large text scales up to 1.3×
                    // here, like the navigation bar.
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.3,
                      child: SizedBox(
                        height: MiniPlayer.height,
                        child: Stack(children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: Space.s8),
                            child: Row(children: [
                              // The cover turns as a record while it plays.
                              SpinningRecordIcon(
                                  key: const ValueKey('mini-record'),
                                  song: song,
                                  playing: s.playing,
                                  size: 48),
                              const SizedBox(width: Space.s12),
                              Expanded(
                                child: ClipRect(
                                  child: MotionSwitcher(
                                    duration: StudioMotion.player,
                                    slide: slide * .10,
                                    // The switcher centres its child: pin
                                    // the text beside the record.
                                    child: Align(
                                      key: ValueKey(song.id),
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(song.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.titleSmall),
                                          Text(
                                              s.playbackError
                                                  ? 'Playback failed'
                                                  : s.sourceNote.isNotEmpty
                                                      ? s.sourceNote
                                                      : song.artist,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                      color: s.playbackError
                                                          ? studio.negative
                                                          : null)),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: Space.s4),
                              IconButton.filled(
                                tooltip: s.busy
                                    ? 'Loading'
                                    : s.playing
                                        ? 'Pause'
                                        : 'Play',
                                onPressed: s.busy ? null : s.toggle,
                                style: IconButton.styleFrom(
                                    minimumSize: const Size.square(44),
                                    maximumSize: const Size.square(44)),
                                icon:
                                    TransportIcon(playing: s.playing, size: 22),
                              ),
                              if (MediaQuery.sizeOf(context).width > 600)
                                IconButton(
                                  tooltip: 'Next track',
                                  onPressed: () => s.next(),
                                  icon: const PhosphorAssetIcon(
                                      name: 'skip-forward'),
                                ),
                            ]),
                          ),
                          Positioned(
                            left: Space.s16,
                            right: Space.s16,
                            bottom: 0,
                            child: BlocSelector<PlaybackViewModel,
                                PlaybackState, double?>(
                              bloc: s.playback,
                              selector: (state) => state.busy
                                  ? null
                                  : state.duration <= 0
                                      ? 0.0
                                      : (state.position / state.duration)
                                          .clamp(0.0, 1.0),
                              builder: (context, progress) =>
                                  LinearProgressIndicator(
                                value: progress,
                                minHeight: 2,
                                backgroundColor: Colors.transparent,
                                borderRadius: BorderRadius.circular(1),
                              ),
                            ),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      });
}

/// Extra bottom space a page's scroll view leaves so its last rows can
/// scroll clear of the floating mini player. Zero when no player floats.
class DockClearance extends InheritedWidget {
  const DockClearance({super.key, required this.extent, required super.child});
  final double extent;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DockClearance>()?.extent ?? 0;

  @override
  bool updateShouldNotify(DockClearance oldWidget) =>
      oldWidget.extent != extent;
}

/// [pagePadding] plus the floating mini player's clearance.
EdgeInsets pageInsets(BuildContext context) => dockInsets(context, pagePadding);

/// [base] with the floating mini player's clearance added at the bottom.
EdgeInsets dockInsets(BuildContext context, EdgeInsets base) =>
    base.copyWith(bottom: base.bottom + DockClearance.of(context));

/// Phone layout: the page with the mini player floating over its bottom
/// edge. The page runs under the translucent player and its scroll views
/// pad by [DockClearance] so nothing is stranded behind it.
class MiniPlayerDock extends StatelessWidget {
  const MiniPlayerDock(
      {super.key, required this.s, required this.child, this.hidden = false});
  final MusicSession s;
  final Widget child;

  /// Explore is full-bleed and has its own preview controls.
  final bool hidden;

  static const _gap = Space.s8;

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.track],
      builder: (context) {
        final show = s.hasCurrent && !hidden;
        return DockClearance(
          extent: show ? MiniPlayer.height + _gap : 0,
          child: Stack(fit: StackFit.expand, children: [
            child,
            Positioned(
              left: _gap,
              right: _gap,
              bottom: _gap,
              child: AnimatedSwitcher(
                duration: motionDuration(context, StudioMotion.state),
                switchInCurve: StudioMotion.standard,
                transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                        position: Tween<Offset>(
                                begin: const Offset(0, .3), end: Offset.zero)
                            .animate(animation),
                        child: child)),
                child: show
                    ? Center(
                        key: const ValueKey('mini-player'),
                        heightFactor: 1,
                        child: ConstrainedBox(
                            constraints:
                                const BoxConstraints(maxWidth: contentWidth),
                            // Covered by the player (which is see-through
                            // on a phone), the record stops turning.
                            child: TickerMode(
                                enabled: ModalRoute.isCurrentOf(context) ?? true,
                                child: MiniPlayer(s: s))))
                    : const SizedBox.shrink(),
              ),
            ),
          ]),
        );
      });
}
