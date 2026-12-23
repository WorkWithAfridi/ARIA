part of '../../../app/app.dart';

class EntryPage extends StatefulWidget {
  const EntryPage({super.key, required this.s});
  final MusicSession s;
  @override
  State<EntryPage> createState() => _EntryPageState();
}

class _EntryPageState extends State<EntryPage> {
  bool _whatsNewShown = false;

  @override
  void initState() {
    super.initState();
    widget.s.intro.initialize(widget.s.ready);
  }

  void _maybeShowWhatsNew(IntroState state) {
    if (_whatsNewShown || !state.complete || !state.whatsNew) return;
    _whatsNewShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showWhatsNew(context, widget.s);
    });
  }

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<IntroViewModel, IntroState>(
          bloc: widget.s.intro,
          listenWhen: (a, b) =>
              a.whatsNew != b.whatsNew || a.complete != b.complete,
          listener: (_, state) => _maybeShowWhatsNew(state),
          builder: (context, state) {
            _maybeShowWhatsNew(state);
            return AnimatedSwitcher(
                duration: motionDuration(context, StudioMotion.player),
                switchInCurve: StudioMotion.enter,
                switchOutCurve: StudioMotion.exit,
                layoutBuilder: (current, previous) =>
                    Stack(fit: StackFit.expand, children: [
                      for (final child in previous) IgnorePointer(child: child),
                      if (current != null) current,
                    ]),
                child: state.loading
                    ? SplashPage(key: const ValueKey('splash'), s: widget.s)
                    : state.complete
                        ? Shell(key: const ValueKey('app'), state: widget.s)
                        : IntroFlow(key: const ValueKey('intro'), s: widget.s));
          });
}

class SplashPage extends StatelessWidget {
  const SplashPage({super.key, required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.track],
      builder: (context) {
        final surface = Theme.of(context).colorScheme.surface;
        return Scaffold(
            backgroundColor: surface,
            body: Stack(fit: StackFit.expand, children: [
              if (s.hasCurrent)
                TrackBackdrop(song: s.current, surfaceColor: surface),
              const Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                BrandIcon(size: 96),
                SizedBox(height: 20),
                Brand(showMark: false, fontSize: 24),
              ])),
            ]));
      });
}

/// The first-run flow: welcome, what's inside, taste, setup, then building.
class IntroFlow extends StatefulWidget {
  const IntroFlow({super.key, required this.s});
  final MusicSession s;
  @override
  State<IntroFlow> createState() => _IntroFlowState();
}

class _IntroFlowState extends State<IntroFlow> {
  MusicSession get s => widget.s;
  IntroViewModel get vm => s.intro;
  int _direction = 1;

  @override
  void initState() {
    super.initState();
    if (vm.state.page == IntroStep.taste.index) unawaited(vm.loadGenres());
  }

  void go(int page) {
    _direction = page >= vm.state.page ? 1 : -1;
    vm.selectPage(page);
  }

  Future<void> _restoreBackup() async {
    String? text;
    try {
      text = await BackupFiles.open();
    } catch (_) {
      text = null;
    }
    if (text == null || !mounted) return;
    final message = await confirmBackupRestore(context, s, text);
    if (message == null || !mounted) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
    if (message.startsWith('Restored') || s.likes.isNotEmpty) {
      _direction = 1;
      vm.useRestoredTaste(s.favoriteTracks.take(5).toList());
    }
  }

  @override
  Widget build(BuildContext context) =>
      _onboardingScope(context, _flow(context));

  Widget _flow(BuildContext context) => BlocBuilder<IntroViewModel, IntroState>(
      bloc: vm,
      builder: (context, state) {
        final page = state.page;
        final Widget content;
        if (state.seeding) {
          content =
              _IntroBuilding(key: const ValueKey('building'), state: state);
        } else {
          content = switch (IntroStep.values[page]) {
            IntroStep.welcome => _IntroWelcome(
                key: const ValueKey('welcome'),
                onStart: () => go(1),
                onRestore: BackupFiles.available ? _restoreBackup : null),
            IntroStep.tour =>
              _IntroTour(key: const ValueKey('tour'), onContinue: () => go(2)),
            IntroStep.taste => _IntroTaste(
                key: const ValueKey('taste'),
                s: s,
                state: state,
                onContinue: () => go(3)),
            IntroStep.setup => _IntroSetup(
                key: const ValueKey('setup'), s: s, onBuild: vm.finish),
          };
        }
        final slide = motionDuration(context) == Duration.zero ? 0.0 : 24.0;
        final desktopCard = Features.current.has(Feature.desktopLayouts) &&
            MediaQuery.sizeOf(context).width >= 900;
        final twoColumn = _compact && desktopCard &&
            MediaQuery.sizeOf(context).width >= 1000;
        final step = AnimatedSwitcher(
            duration: motionDuration(context, StudioMotion.navigation),
            switchInCurve: StudioMotion.enter,
            switchOutCurve: StudioMotion.exit,
            transitionBuilder: (child, animation) {
              final incoming = child.key == content.key ? 1.0 : -1.0;
              return FadeTransition(
                  opacity: animation,
                  child: AnimatedBuilder(
                      animation: animation,
                      builder: (context, child) => Transform.translate(
                          offset: Offset(
                              (1 - animation.value) *
                                  slide *
                                  _direction *
                                  incoming,
                              0),
                          child: child),
                      child: child));
            },
            child: content);
        final panel = Column(children: [
          if (page > 0 && !state.seeding)
            _IntroHeader(
                page: page,
                onBack: () => go(page - 1),
                onSkip: page == IntroStep.tour.index
                    ? () => go(IntroStep.taste.index)
                    : null),
          Expanded(child: step),
        ]);
        return PopScope(
            canPop: page == 0 && !state.seeding,
            onPopInvokedWithResult: (popped, _) {
              if (!popped && !state.seeding && page > 0) go(page - 1);
            },
            child: Scaffold(
                backgroundColor: Theme.of(context).colorScheme.surface,
                body: Stack(fit: StackFit.expand, children: [
                  _IntroBackdrop(sharp: page == 0 && !state.seeding),
                  SafeArea(
                      child: desktopCard
                          ? Center(
                              child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                          maxWidth: twoColumn ? 1040 : 760,
                                          maxHeight: twoColumn ? 680 : 800),
                                      child: Material(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .surface,
                                          borderRadius:
                                              BorderRadius.circular(24),
                                          clipBehavior: Clip.antiAlias,
                                          child: twoColumn
                                              ? Row(children: [
                                                  Expanded(
                                                      flex: 5,
                                                      child: _IntroCollage(
                                                          s: s)),
                                                  Expanded(
                                                      flex: 6, child: panel),
                                                ])
                                              : panel))))
                          : panel),
                ])));
      });
}

/// Step bar and the back and skip actions above steps 2–4.
class _IntroHeader extends StatelessWidget {
  const _IntroHeader(
      {required this.page, required this.onBack, required this.onSkip});
  final int page;
  final VoidCallback onBack;
  final VoidCallback? onSkip;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const steps = IntroViewModel.pages;
    return Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
        child: Row(children: [
          IconButton(
              tooltip: 'Back',
              onPressed: onBack,
              icon: const PhosphorAssetIcon(name: 'arrow-left')),
          Expanded(
              child: Semantics(
                  label: 'Step ${page + 1} of $steps',
                  child: ExcludeSemantics(
                      child: Row(children: [
                    for (var i = 0; i < steps; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                          child: AnimatedContainer(
                              duration: motionDuration(context, StudioMotion.state),
                              height: 4,
                              decoration: BoxDecoration(
                                  color: i <= page
                                      ? scheme.primary
                                      : scheme.surfaceContainerHigh,
                                  borderRadius: BorderRadius.circular(2)))),
                    ],
                  ])))),
          // At least the back button's width keeps the bar centred; the
          // desktop button padding needs more, so it may grow.
          ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 72),
              child: onSkip == null
                  ? null
                  : TextButton(
                      onPressed: onSkip,
                      child: const Text('Skip', maxLines: 1, softWrap: false))),
        ]));
  }
}

/// A wall of album art behind the flow: crisp on the welcome step, blurred
/// on the rest (like every other screen's artwork backdrop). It drifts
/// slowly unless reduced motion is on.
class _IntroBackdrop extends StatefulWidget {
  const _IntroBackdrop({required this.sharp});
  final bool sharp;
  @override
  State<_IntroBackdrop> createState() => _IntroBackdropState();
}

class _IntroBackdropState extends State<_IntroBackdrop>
    with SingleTickerProviderStateMixin {
  late final _drift =
      AnimationController(vsync: this, duration: const Duration(seconds: 90));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeOf(context)?.disableAnimations == true;
    if (still) {
      _drift.stop();
    } else if (!_drift.isAnimating) {
      _drift.repeat();
    }
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return LayoutBuilder(builder: (context, box) {
      final tile = max(box.maxWidth / 3.2, 120.0);
      final rows = (box.maxHeight / tile).ceil() + 3;
      Widget wall(double offset) => Transform.rotate(
          angle: -.2,
          child: OverflowBox(
              maxWidth: double.infinity,
              maxHeight: double.infinity,
              child: Transform.translate(
                  offset: Offset(0, -offset * tile * 2),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (var r = 0; r < rows; r++)
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        for (var c = 0; c < 6; c++)
                          Padding(
                              padding: const EdgeInsets.all(6),
                              child: ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                      artworkCornerRadius),
                                  child: Art(
                                      song:
                                          songs[(r * 5 + c * 7) % songs.length],
                                      size: tile - 12,
                                      showFallbackMark: false))),
                      ]),
                  ]))));
      return ExcludeSemantics(
          child: Stack(fit: StackFit.expand, children: [
        ClipRect(
            child: TweenAnimationBuilder<double>(
                tween: Tween(end: widget.sharp ? 3 : 30),
                duration: motionDuration(context, StudioMotion.player),
                curve: StudioMotion.enter,
                builder: (context, sigma, child) => ImageFiltered(
                    imageFilter:
                        ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                    child: child),
                child: AnimatedBuilder(
                    animation: _drift,
                    builder: (context, _) => wall(_drift.value)))),
        DecoratedBox(
            decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [
              0,
              .35,
              .7,
              1
            ],
                    colors: [
              surface.withValues(alpha: widget.sharp ? .45 : .62),
              surface.withValues(alpha: widget.sharp ? .6 : .74),
              surface.withValues(alpha: .9),
              surface,
            ]))),
      ]));
    });
  }
}

/// A centred, scrolling column with the step's actions pinned below it.
class _IntroStepFrame extends StatelessWidget {
  const _IntroStepFrame(
      {required this.children,
      required this.actions,
      this.maxWidth = 640,
      this.center = false});
  final List<Widget> children;
  final Widget actions;
  final double maxWidth;
  final bool center;
  @override
  Widget build(BuildContext context) => Column(children: [
        Expanded(
            child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                    child: ConstrainedBox(
                        constraints: BoxConstraints(
                            minHeight: max(0, box.maxHeight - 32)),
                        child: Align(
                            alignment:
                                center ? Alignment.center : Alignment.topCenter,
                            child: ConstrainedBox(
                                constraints: BoxConstraints(maxWidth: maxWidth),
                                child: Column(
                                    mainAxisAlignment: center
                                        ? MainAxisAlignment.center
                                        : MainAxisAlignment.start,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: children))))))),
        Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
            child: Center(
                child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxWidth),
                    child: actions))),
      ]);
}

class _IntroTitle extends StatelessWidget {
  const _IntroTitle(this.title, this.subtitle);
  final String title, subtitle;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Entrance(
        distance: 12,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(
              header: true,
              child: Text(title, style: theme.textTheme.headlineLarge)),
          const SizedBox(height: 8),
          Text(subtitle,
              style: theme.textTheme.bodyLarge
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ]));
  }
}

/// An icon, a title and one line: the rows of the welcome and tour steps.
class _FeatureRow extends StatelessWidget {
  const _FeatureRow(
      {required this.icon, required this.title, this.subtitle, this.order = 0});
  final String icon, title;
  final String? subtitle;
  final int order;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Entrance(
        order: order,
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
                crossAxisAlignment: subtitle == null
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
                children: [
                  PhosphorAssetIcon(name: icon, color: scheme.primary),
                  const SizedBox(width: 16),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(title, style: theme.textTheme.titleMedium),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(subtitle!,
                              style: theme.textTheme.bodyMedium
                                  ?.copyWith(color: scheme.onSurfaceVariant)),
                        ],
                      ])),
                ])));
  }
}

class _IntroWelcome extends StatelessWidget {
  const _IntroWelcome({super.key, required this.onStart, this.onRestore});
  final VoidCallback onStart;
  final Future<void> Function()? onRestore;
  @override
  Widget build(BuildContext context) => _IntroStepFrame(
          center: true,
          maxWidth: 520,
          actions: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                FilledButton.icon(
                    key: const ValueKey('intro-start'),
                    onPressed: onStart,
                    icon:
                        const PhosphorAssetIcon(name: 'arrow-right', size: 20),
                    label: const Text('Get started')),
                if (onRestore != null) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                      key: const ValueKey('intro-restore'),
                      onPressed: onRestore,
                      icon: const PhosphorAssetIcon(
                          name: 'file-arrow-up', size: 20),
                      label: const Text('Restore a backup')),
                ],
              ]),
          children: [
            const Row(children: [
              BrandIcon(size: 40),
              SizedBox(width: 12),
              Flexible(child: Brand(showMark: false, fontSize: 20)),
            ]),
            const SizedBox(height: 28),
            const _IntroTitle('All your music.\nTuned to you.',
                'A calm music player that learns what you love.'),
            const SizedBox(height: 20),
            const _FeatureRow(
                icon: 'music-notes',
                title: 'Millions of songs, no account needed',
                order: 1),
            const _FeatureRow(
                icon: 'sparkle',
                title: 'A home and a feed that learn what you love',
                order: 2),
            _FeatureRow(
                icon: 'download-simple',
                title: Features.current.has(Feature.downloads)
                    ? 'Downloads, lyrics and a 10-band equalizer'
                    : 'Lyrics and a 10-band equalizer',
                order: 3),
          ]);
}

class _IntroTour extends StatelessWidget {
  const _IntroTour({super.key, required this.onContinue});
  final VoidCallback onContinue;
  @override
  Widget build(BuildContext context) {
    final features = Features.current;
    final theme = Theme.of(context);
    return _IntroStepFrame(
        actions: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
                key: const ValueKey('intro-tour-continue'),
                onPressed: onContinue,
                icon: const PhosphorAssetIcon(name: 'arrow-right', size: 20),
                label: const Text('Continue'))),
        children: [
          const _IntroTitle('What’s inside',
              'Everything works from the first song you play.'),
          const SizedBox(height: 24),
          const SectionTitle('Listen'),
          const _FeatureRow(
              icon: 'house',
              title: 'Home',
              subtitle: 'Mixes and shelves built from your listening, '
                  'refreshed every day',
              order: 1),
          _FeatureRow(
              icon: 'sparkle',
              title: 'Explore',
              subtitle: '${touchOrDesktop('Swipe', 'Scroll')} through clips of '
                  'songs picked for you. Like, follow or play the full song',
              order: 2),
          const _FeatureRow(
              icon: 'infinity',
              title: 'Endless radio',
              subtitle: 'Every song keeps going with similar music',
              order: 3),
          const _FeatureRow(
              icon: 'text-aa',
              title: 'Lyrics and equalizer',
              subtitle: 'Synced lyrics, and a 10-band equalizer with presets',
              order: 4),
          const SizedBox(height: 16),
          const SectionTitle('Keep'),
          const _FeatureRow(
              icon: 'music-notes',
              title: 'Library',
              subtitle: 'Likes, playlists, and the albums and artists you '
                  'follow',
              order: 5),
          if (features.has(Feature.downloads))
            const _FeatureRow(
                icon: 'download-simple',
                title: 'Downloads',
                subtitle: 'Save songs as MP3 to play offline',
                order: 6),
          if (features.has(Feature.homeWidgets))
            const _FeatureRow(
                icon: 'squares-four',
                title: 'Widgets',
                subtitle: 'Control music from your home screen',
                order: 7),
          const _FeatureRow(
              icon: 'file-arrow-down',
              title: 'Backup',
              subtitle: 'Save your library to a file and restore it anywhere',
              order: 8),
          const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PhosphorAssetIcon(
                name: 'lock-simple',
                size: 18,
                color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
                child: Text(
                    'Your listening history and taste stay on this device. '
                    'Stillwave has no servers and no account.',
                    style: theme.textTheme.bodySmall)),
          ]),
        ]);
  }
}

class _IntroTaste extends StatelessWidget {
  const _IntroTaste(
      {super.key,
      required this.s,
      required this.state,
      required this.onContinue});
  final MusicSession s;
  final IntroState state;
  final VoidCallback onContinue;

  IntroViewModel get vm => s.intro;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final searching = state.query.trim().length >= 2;
    final offline = s.offline && s.repository.isOnline;
    final count = state.pickCount;
    return _IntroStepFrame(
        actions: Row(children: [
          Expanded(
              child: Semantics(
                  liveRegion: true,
                  child: Text(
                      count == 0
                          ? 'Pick ${IntroViewModel.recommendedPicks} or more'
                          : '$count picked',
                      key: const ValueKey('intro-pick-count'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: scheme.onSurfaceVariant)))),
          FilledButton.icon(
              key: const ValueKey('intro-taste-continue'),
              onPressed: state.canContinueTaste ? onContinue : null,
              icon: const PhosphorAssetIcon(name: 'arrow-right', size: 20),
              label: const Text('Continue')),
        ]),
        children: [
          const _IntroTitle('Pick a few artists you love',
              'Three or more works best. Your listening shapes it from here.'),
          const SizedBox(height: 20),
          TextFormField(
              key: const ValueKey('intro-search'),
              initialValue: state.query,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                  labelText: 'Search artists or songs',
                  prefixIcon: Padding(
                      padding: EdgeInsets.all(14),
                      child: PhosphorAssetIcon(
                          name: 'magnifying-glass', size: 20))),
              onChanged: vm.searchSongs,
              onFieldSubmitted: (value) =>
                  vm.searchSongs(value, immediately: true)),
          if (state.pickedSongs.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final song in state.pickedSongs)
                InputChip(
                    label: Text(song.title,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    avatar: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Art(song: song, size: 24)),
                    deleteButtonTooltipMessage: 'Remove ${song.title}',
                    onDeleted: () => vm.selectSong(song)),
            ]),
          ],
          const SizedBox(height: 16),
          if (state.error.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Semantics(
                    liveRegion: true,
                    child: Text(state.error,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: scheme.error)))),
          if (searching)
            ..._searchResults(context)
          else if (offline)
            _noGrid(context, 'You’re offline',
                'Connect to pick artists, or go on and let your listening shape Stillwave.')
          else ...[
            if (state.genres.isNotEmpty) ...[
              SizedBox(
                  height: 48,
                  child: ShelfScroller(
                      child: ListView(
                          primary: true,
                          scrollDirection: Axis.horizontal,
                          children: [
                        for (final tile in state.genres)
                          Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                  label: Text(tile.title),
                                  selected: state.genre == tile,
                                  showCheckmark: false,
                                  onSelected: (_) => vm.selectGenre(tile))),
                      ]))),
              const SizedBox(height: 12),
            ],
            if (state.gridArtists.isEmpty && state.gridLoading)
              const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(child: CircularProgressIndicator()))
            else if (state.gridArtists.isEmpty)
              _noGrid(context, 'Search for your artists',
                  'Type an artist or a song you love above.',
                  retry: s.repository.isOnline ? vm.loadGenres : null)
            else ...[
              _ArtistGrid(
                  artists: state.gridArtists,
                  isPicked: state.isPicked,
                  onTap: vm.toggleArtist),
              if (state.gridLoading)
                const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: LinearProgressIndicator(minHeight: 2)),
            ],
          ],
          const SizedBox(height: 12),
          SwitchListTile(
              key: const ValueKey('intro-follow'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Follow the artists I pick'),
              subtitle: const Text('They show in Library and in Explore'),
              value: state.follow,
              onChanged: vm.setFollow),
        ]);
  }

  Widget _noGrid(BuildContext context, String title, String message,
          {VoidCallback? retry}) =>
      EmptyView(
          title: title,
          message: message,
          illustration: PhosphorAssetIcon(
              name: 'music-notes',
              size: 36,
              color: Theme.of(context).colorScheme.onSurfaceVariant),
          action: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                if (retry != null)
                  FilledButton.tonalIcon(
                      onPressed: retry,
                      icon: const PhosphorAssetIcon(
                          name: 'arrow-clockwise', size: 20),
                      label: const Text('Retry')),
                TextButton(
                    key: const ValueKey('intro-without-picks'),
                    onPressed: vm.continueWithoutPicks,
                    child: const Text('Continue without picks')),
              ]));

  List<Widget> _searchResults(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return [
      if (state.searching)
        const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: LinearProgressIndicator(minHeight: 2)),
      if (state.error.isNotEmpty && state.results.isEmpty)
        Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
                onPressed: state.searching
                    ? null
                    : () => vm.searchSongs(state.query, immediately: true),
                icon:
                    const PhosphorAssetIcon(name: 'arrow-clockwise', size: 20),
                label: const Text('Retry search'))),
      if (!state.searching &&
          state.error.isEmpty &&
          state.searched &&
          state.results.isEmpty &&
          state.artistResults.isEmpty)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text('Nothing found. Try another name.',
                style: theme.textTheme.bodyMedium)),
      if (state.artistResults.isNotEmpty) ...[
        const SectionTitle('Artists'),
        _ArtistGrid(
            artists: state.artistResults,
            isPicked: state.isPicked,
            onTap: vm.toggleArtist),
        const SizedBox(height: 16),
      ],
      if (state.results.isNotEmpty) const SectionTitle('Songs'),
      for (final song in state.results)
        Builder(builder: (context) {
          final picked = state.pickedSongs.any((p) => p.id == song.id);
          return Semantics(
              selected: picked,
              button: true,
              child: ListTile(
                  key: ValueKey('intro-song-${song.id}'),
                  contentPadding: EdgeInsets.zero,
                  leading: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Art(song: song, size: 48)),
                  title: Text(song.title,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: song.artist.trim().isEmpty
                      ? null
                      : Text(song.artist,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: PhosphorAssetIcon(
                      name: picked ? 'check-circle' : 'plus',
                      color: picked ? scheme.primary : null),
                  onTap: () {
                    FocusScope.of(context).unfocus();
                    vm.selectSong(song);
                  }));
        }),
    ];
  }
}

/// Round artist tiles; a picked one gets a ring and a check.
class _ArtistGrid extends StatelessWidget {
  const _ArtistGrid(
      {required this.artists, required this.isPicked, required this.onTap});
  final List<SearchHit> artists;
  final bool Function(SearchHit) isPicked;
  final void Function(SearchHit) onTap;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final columns = box.maxWidth >= 600
            ? 6
            : box.maxWidth >= 400
                ? 4
                : 3;
        const gap = 12.0;
        final size = (box.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(spacing: gap, runSpacing: 16, children: [
          for (final artist in artists)
            SizedBox(
                width: size,
                child: _ArtistTile(
                    key: ValueKey('intro-artist-${artist.id}'),
                    artist: artist,
                    picked: isPicked(artist),
                    size: size,
                    onTap: () => onTap(artist))),
        ]);
      });
}

class _ArtistTile extends StatelessWidget {
  const _ArtistTile(
      {super.key,
      required this.artist,
      required this.picked,
      required this.size,
      required this.onTap});
  final SearchHit artist;
  final bool picked;
  final double size;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final avatar = size - 8;
    final url = sizedArtworkUrl(artist.artworkUrl, 240);
    final Widget image = url != null
        ? CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.cover,
            errorWidget: (_, __, ___) => _initials(scheme, avatar),
            placeholder: (_, __) => _initials(scheme, avatar))
        : artist.song != null
            ? Art(song: artist.song!, size: avatar)
            : _initials(scheme, avatar);
    return Semantics(
        button: true,
        selected: picked,
        label: artist.title,
        child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Column(children: [
              SizedBox.square(
                  dimension: avatar,
                  child: Stack(children: [
                    Positioned.fill(
                        child: AnimatedContainer(
                            duration: motionDuration(context, StudioMotion.state),
                            padding: EdgeInsets.all(picked ? 3 : 0),
                            decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: picked
                                    ? scheme.primary
                                    : Colors.transparent),
                            child: ClipOval(child: image))),
                    if (picked)
                      Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                  color: scheme.primary,
                                  shape: BoxShape.circle),
                              child: PhosphorAssetIcon(
                                  name: 'check',
                                  size: 16,
                                  color: scheme.onPrimary))),
                  ])),
              const SizedBox(height: 6),
              ExcludeSemantics(
                  child: Text(artist.title,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight:
                              picked ? FontWeight.w700 : FontWeight.w500))),
            ])));
  }

  Widget _initials(ColorScheme scheme, double size) => ColoredBox(
      color: scheme.secondaryContainer,
      child: Center(
          child: Text(
              artist.title.trim().isEmpty
                  ? '?'
                  : artist.title.trim().characters.first.toUpperCase(),
              style: TextStyle(
                  fontFamily: StudioFonts.display,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSecondaryContainer))));
}

class _IntroSetup extends StatefulWidget {
  const _IntroSetup({super.key, required this.s, required this.onBuild});
  final MusicSession s;
  final Future<void> Function() onBuild;
  @override
  State<_IntroSetup> createState() => _IntroSetupState();
}

class _IntroSetupState extends State<_IntroSetup> {
  MusicSession get s => widget.s;
  String? _notifications;

  @override
  void initState() {
    super.initState();
    AppPermissions.notificationStatus().then((status) {
      if (mounted) setState(() => _notifications = status);
    });
  }

  Future<void> _allowNotifications() async {
    final granted = await AppPermissions.requestNotifications();
    if (mounted)
      setState(() => _notifications = granted ? 'granted' : 'denied');
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.preferences],
      builder: (context) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final downloads = Features.current.has(Feature.downloads);
        return _IntroStepFrame(
            actions: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                    key: const ValueKey('intro-build'),
                    onPressed: widget.onBuild,
                    icon: const PhosphorAssetIcon(name: 'sparkle', size: 20),
                    label: const Text('Build my home'))),
            children: [
              const _IntroTitle('Make it yours',
                  'All optional. You can change these later in Settings.'),
              const SizedBox(height: 24),
              const SectionTitle('Look'),
              const SizedBox(height: 4),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (mode, label) in const [
                  (ThemeMode.dark, 'Dark'),
                  (ThemeMode.light, 'Light'),
                  (ThemeMode.system, 'System'),
                ])
                  ChoiceChip(
                      key: ValueKey('intro-theme-${mode.name}'),
                      label: Text(label),
                      selected: s.theme == mode,
                      onSelected: (_) => s.setTheme(mode)),
              ]),
              const SizedBox(height: 4),
              SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Artwork ambience'),
                  subtitle: const Text(
                      'The player and album headers take on the artwork’s colours'),
                  value: s.dynamicTheme,
                  onChanged: s.setDynamicTheme),
              const SizedBox(height: 16),
              const SectionTitle('Sound and data'),
              SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('High quality audio'),
                  subtitle: const Text('Uses more data on mobile networks'),
                  value: s.quality,
                  onChanged: s.setQuality),
              if (downloads)
                SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Download over Wi-Fi only'),
                    value: s.wifiOnly,
                    onChanged: s.setWifiOnly),
              if (_notifications == 'denied' || _notifications == 'granted')
                ListTile(
                    key: const ValueKey('intro-notifications'),
                    contentPadding: EdgeInsets.zero,
                    leading: const PhosphorAssetIcon(name: 'bell'),
                    title: const Text('Show download progress'),
                    subtitle: const Text('Playback controls show either way'),
                    trailing: _notifications == 'granted'
                        ? PhosphorAssetIcon(
                            name: 'check-circle', color: scheme.primary)
                        : FilledButton.tonalIcon(
                            onPressed: _allowNotifications,
                            icon:
                                const PhosphorAssetIcon(name: 'bell', size: 20),
                            label: const Text('Allow'))),
              if (s.hasWidgets)
                ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const PhosphorAssetIcon(name: 'squares-four'),
                    title: const Text('Add a home screen widget'),
                    subtitle: const Text('Now playing and Start listening'),
                    trailing: const PhosphorAssetIcon(name: 'caret-right'),
                    onTap: () => openScreen(context, WidgetsPage(s: s))),
            ]);
      });
}

/// Shown while Home and Explore are being prepared.
class _IntroBuilding extends StatelessWidget {
  const _IntroBuilding({super.key, required this.state});
  final IntroState state;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final anchor = state.pickedArtists.firstOrNull?.title ??
        state.pickedSongs.firstOrNull?.artist;
    final steps = [
      anchor == null || anchor.trim().isEmpty
          ? 'Finding music for you'
          : 'Finding artists like $anchor',
      'Building your mix',
      'Getting Explore ready',
    ];
    return Center(
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const BrandIcon(size: 48),
                      const SizedBox(height: 20),
                      Semantics(
                          header: true,
                          child: Text('Building your home',
                              style: theme.textTheme.headlineLarge)),
                      const SizedBox(height: 20),
                      for (var i = 0; i < steps.length; i++)
                        Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Semantics(
                                liveRegion: i == state.buildStep,
                                child: Row(children: [
                                  SizedBox.square(
                                      dimension: 24,
                                      child: i < state.buildStep
                                          ? PhosphorAssetIcon(
                                              name: 'check-circle',
                                              color: scheme.primary)
                                          : i == state.buildStep
                                              ? const Padding(
                                                  padding: EdgeInsets.all(3),
                                                  child:
                                                      CircularProgressIndicator(
                                                          strokeWidth: 2))
                                              : PhosphorAssetIcon(
                                                  name: 'circle',
                                                  color:
                                                      scheme.onSurfaceVariant)),
                                  const SizedBox(width: 12),
                                  Expanded(
                                      child: Text(steps[i],
                                          style: theme.textTheme.bodyLarge
                                              ?.copyWith(
                                                  color: i <= state.buildStep
                                                      ? scheme.onSurface
                                                      : scheme
                                                          .onSurfaceVariant))),
                                ]))),
                    ]))));
  }
}

/// Once per update: what changed since the listener last looked.
Future<void> showWhatsNew(BuildContext context, MusicSession s) async {
  final widgets = Features.current.has(Feature.homeWidgets);
  final tryExplore = await showAdaptiveSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
          child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('What’s new',
                        style: Theme.of(c).textTheme.headlineLarge),
                    const SizedBox(height: 12),
                    _FeatureRow(
                        icon: 'sparkle',
                        title: 'Explore',
                        subtitle:
                            '${touchOrDesktop('Swipe', 'Scroll')} through clips of songs picked for your taste'),
                    const _FeatureRow(
                        icon: 'vinyl-record',
                        title: 'A new bar',
                        subtitle: 'Home, Search, Player, Library and Explore. '
                            'Settings is now in Library'),
                    const _FeatureRow(
                        icon: 'file-arrow-down',
                        title: 'Backup files',
                        subtitle: 'Save your library to Drive or a file, and '
                            'see what a backup holds before restoring'),
                    const _FeatureRow(
                        icon: 'eye-slash',
                        title: 'Hidden music',
                        subtitle: 'Bring back songs and artists you hid'),
                    if (widgets)
                      const _FeatureRow(
                          icon: 'squares-four',
                          title: 'Widgets',
                          subtitle: 'Previews, and a confirmation when one '
                              'is added'),
                    const SizedBox(height: 16),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      FilledButton.icon(
                          key: const ValueKey('whats-new-explore'),
                          onPressed: () => Navigator.pop(c, true),
                          icon: const PhosphorAssetIcon(
                              name: 'sparkle', size: 20),
                          label: const Text('Try Explore')),
                      TextButton(
                          onPressed: () => Navigator.pop(c, false),
                          child: const Text('Close')),
                    ]),
                  ]))));
  await s.intro.dismissWhatsNew();
  if (tryExplore == true) s.selectTab(NavigationViewModel.explore);
}

/// A one-time pointer to Explore on Home, after onboarding.
class ExploreHint extends StatefulWidget {
  const ExploreHint({super.key, required this.s});
  final MusicSession s;
  @override
  State<ExploreHint> createState() => _ExploreHintState();
}

class _ExploreHintState extends State<ExploreHint> {
  bool _hidden = false;

  void _dismiss() {
    widget.s.dismissExploreHint();
    setState(() => _hidden = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_hidden || !widget.s.showExploreHint) return const SizedBox.shrink();
    return Padding(
        key: const ValueKey('explore-hint'),
        padding: const EdgeInsets.only(bottom: 16),
        child: Surface(
            child: Row(children: [
          const SizedBox(width: 4),
          PhosphorAssetIcon(
              name: 'sparkle', color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
              child: Text(
                  'Try Explore: ${touchOrDesktop('swipe', 'scroll')} through songs picked for you')),
          TextButton(
              onPressed: () {
                _dismiss();
                widget.s.selectTab(NavigationViewModel.explore);
              },
              child: const Text('Open')),
          IconButton(
              tooltip: 'Dismiss',
              onPressed: _dismiss,
              icon: const PhosphorAssetIcon(name: 'x', size: 20)),
        ])));
  }
}

/// Onboarding is read once, so on the compact desktop it keeps the larger
/// 44 px buttons instead of the dense scale.
Widget _onboardingScope(BuildContext context, Widget child) {
  if (!_compact) return child;
  final theme = Theme.of(context);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  const padding = EdgeInsets.symmetric(horizontal: 24);
  return Theme(
      data: theme.copyWith(
          extensions: [DesktopTokens.comfortable],
          filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: padding,
                  shape: shape,
                  textStyle: theme.textTheme.labelLarge)),
          textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(
                  minimumSize: const Size(0, 44), padding: padding))),
      child: child);
}

/// The artwork wall beside the steps on a wide window.
class _IntroCollage extends StatelessWidget {
  const _IntroCollage({required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) {
    // A fresh install has no catalog yet: fill from the bundled artwork the
    // backdrop uses, so the wall is never a grid of blank tiles.
    final tiles = [
      ...s.availableTracks
          .where((song) => song.artworkUrl?.isNotEmpty == true),
      ...songs,
    ].take(9).toList();
    final fill = Theme.of(context).colorScheme.surfaceContainerHigh;
    return Padding(
        padding: const EdgeInsets.all(12),
        child: GridView.count(
            crossAxisCount: 3,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (var i = 0; i < 9; i++)
                ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: i < tiles.length
                        ? Art(song: tiles[i], size: 160)
                        : ColoredBox(color: fill)),
            ]));
  }
}
