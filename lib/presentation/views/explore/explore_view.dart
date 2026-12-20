part of '../../../app/app.dart';

/// The Explore tab: one song per screen, swipe up for the next. Each card
/// plays a short clip from the song's hook; reactions teach the feed.
class ExplorePage extends StatefulWidget {
  const ExplorePage({super.key, required this.s});
  final MusicSession s;
  @override
  State<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<ExplorePage> {
  late final PageController _pages =
      PageController(initialPage: widget.s.explore.state.index);
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<int>? _tabs;
  bool _visible = true, _routeCurrent = true;

  /// Bumped by a double tap; drives the heart burst.
  int _burst = 0;

  ExploreViewModel get _vm => widget.s.explore;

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
    _tabs = widget.s.navigation.stream.listen((_) => _sync());
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Another screen pushed over the tabs (player, artist page) covers us.
    final current = ModalRoute.of(context)?.isCurrent ?? true;
    if (current != _routeCurrent) {
      _routeCurrent = current;
      _sync(autoplay: false);
    }
  }

  void _sync({bool autoplay = true}) {
    if (!mounted) return;
    final wanted = _visible &&
        _routeCurrent &&
        widget.s.tab == NavigationViewModel.explore;
    if (wanted) {
      unawaited(_vm.activate(autoplay: autoplay));
    } else {
      unawaited(_vm.deactivate());
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _tabs?.cancel();
    _pages.dispose();
    super.dispose();
  }

  /// Keeps the pager on the view model's card (clip end, Not interested,
  /// trimming old cards).
  void _follow(ExploreState state) {
    if (!_pages.hasClients) return;
    final page = _pages.page?.round() ?? _pages.initialPage;
    if (page == state.index) return;
    if ((page - state.index).abs() == 1 &&
        motionDuration(context) != Duration.zero) {
      _pages.animateToPage(state.index,
          duration: motionDuration(context, 380), curve: Curves.easeOutCubic);
    } else {
      _pages.jumpToPage(state.index);
    }
  }

  Future<void> _leaveFor(Future<void> Function() open) async {
    await _vm.deactivate();
    await open();
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: widget.s,
      aspects: const [
        SessionAspect.library,
        SessionAspect.listening,
        SessionAspect.preferences
      ],
      builder: (context) => BlocConsumer<ExploreViewModel, ExploreState>(
          bloc: _vm,
          listenWhen: (a, b) => a.index != b.index || a.cards != b.cards,
          listener: (_, state) => _follow(state),
          builder: (context, state) {
            final s = widget.s;
            final Widget body;
            if (s.offline && s.repository.isOnline) {
              body = _ExploreMessage(
                  icon: 'wifi-slash',
                  title: 'Explore needs the internet',
                  message: 'Previews stream from YouTube Music. Turn off '
                      'offline mode or reconnect to keep exploring.');
            } else if (state.cards.isEmpty && state.loading) {
              body = const _ExploreLoading();
            } else if (state.cards.isEmpty) {
              body = _ExploreMessage(
                  icon: 'compass',
                  title: state.mode == ExploreMode.following
                      ? 'Follow an artist first'
                      : 'Nothing to explore yet',
                  message: state.mode == ExploreMode.following
                      ? 'Follow artists from a song or their page and their '
                          'music shows up here.'
                      : 'Play a few songs you love, then come back. '
                          'Explore learns from what you listen to.',
                  action: FilledButton.tonalIcon(
                      onPressed: _vm.retry,
                      icon: const PhosphorAssetIcon(
                          name: 'arrow-clockwise', size: 20),
                      label: const Text('Try again')));
            } else {
              body = PageView.builder(
                  key: const ValueKey('explore-pager'),
                  controller: _pages,
                  scrollDirection: Axis.vertical,
                  itemCount: state.cards.length + 1,
                  onPageChanged: (i) {
                    if (i != _vm.state.index) _vm.show(i);
                  },
                  itemBuilder: (context, i) {
                    if (i >= state.cards.length) {
                      return state.exhausted && !state.loading
                          ? _ExploreMessage(
                              icon: 'sparkle',
                              title: 'You are all caught up',
                              message:
                                  'Try another mode, or look again for more.',
                              action: FilledButton.tonalIcon(
                                  onPressed: _vm.retry,
                                  icon: const PhosphorAssetIcon(
                                      name: 'arrow-clockwise', size: 20),
                                  label: const Text('Look again')))
                          : const _ExploreLoading();
                    }
                    final card = state.cards[i];
                    final onScreen = i == state.index;
                    return _ExploreCardView(
                        key: ValueKey('explore-card-${card.song.id}'),
                        s: s,
                        card: card,
                        onScreen: onScreen,
                        status: onScreen ? state.status : PreviewStatus.ready,
                        failed: state.failed.contains(card.song.id),
                        burst: onScreen ? _burst : 0,
                        onDoubleTap: () {
                          setState(() => _burst++);
                          if (!s.likes.contains(card.song.id)) {
                            s.like(card.song);
                            _vm.markLiked(card, true);
                          }
                        },
                        leaveFor: _leaveFor);
                  });
            }
            // The artwork backdrop is drawn by the shell ([ExploreBackdrop])
            // so it runs under the status bar.
            return Stack(fit: StackFit.expand, children: [
              body,
              Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: _ExploreHeader(state: state, vm: _vm)),
            ]);
          }));
}

/// The blurred artwork of the card on screen, full screen behind the shell's
/// safe area (under the status bar and the navigation bar).
class ExploreBackdrop extends StatelessWidget {
  const ExploreBackdrop({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) =>
      BlocBuilder<ExploreViewModel, ExploreState>(
          bloc: s.explore,
          buildWhen: (a, b) => a.current?.song.id != b.current?.song.id,
          builder: (context, state) {
            final current = state.current;
            return Stack(fit: StackFit.expand, children: [
              ColoredBox(color: Theme.of(context).colorScheme.surface),
              if (current != null)
                AnimatedSwitcher(
                    duration: motionDuration(context, 420),
                    child: TrackBackdrop(
                        key: ValueKey(current.song.id),
                        song: current.song,
                        extendCover: true)),
            ]);
          });
}

class _ExploreHeader extends StatelessWidget {
  const _ExploreHeader({required this.state, required this.vm});
  final ExploreState state;
  final ExploreViewModel vm;
  @override
  Widget build(BuildContext context) => SizedBox(
      height: 56,
      child: Row(children: [
        Expanded(
            child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
                children: [
              for (final mode in ExploreMode.values)
                Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                        key: ValueKey('explore-mode-${mode.name}'),
                        label: Text(mode.label),
                        selected: state.mode == mode,
                        showCheckmark: false,
                        onSelected: (_) => vm.setMode(mode))),
            ])),
        const Padding(
            padding: EdgeInsets.fromLTRB(4, 4, 16, 0),
            child: Brand(showMark: false)),
      ]));
}

class _ExploreCardView extends StatelessWidget {
  const _ExploreCardView(
      {super.key,
      required this.s,
      required this.card,
      required this.onScreen,
      required this.status,
      required this.failed,
      required this.burst,
      required this.onDoubleTap,
      required this.leaveFor});
  final MusicSession s;
  final ExploreCard card;
  final bool onScreen, failed;
  final PreviewStatus status;
  final int burst;
  final VoidCallback onDoubleTap;
  final Future<void> Function(Future<void> Function() open) leaveFor;

  Song get song => card.song;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final paused = onScreen &&
        (status == PreviewStatus.paused || status == PreviewStatus.ended);
    final loading = onScreen && status == PreviewStatus.loading;
    return LayoutBuilder(builder: (context, constraints) {
      final width = min(constraints.maxWidth, 480.0);
      // The art shrinks on short screens so the details and actions fit.
      final art = max(120.0, min(width - 48, constraints.maxHeight - 56 - 260));
      return Center(
          child: SizedBox(
              width: width,
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 56, 8, 12),
                  child: Column(children: [
                    Expanded(
                        child: Center(
                            child: Semantics(
                                button: true,
                                label:
                                    paused ? 'Play preview' : 'Pause preview',
                                child: GestureDetector(
                                    onTap:
                                        onScreen ? s.explore.togglePlay : null,
                                    onDoubleTap: onDoubleTap,
                                    onLongPress: () => _showExploreActions(
                                        context, s, card, leaveFor),
                                    child: SizedBox.square(
                                        dimension: art,
                                        child: Stack(
                                            fit: StackFit.expand,
                                            children: [
                                              ClipRRect(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          artworkCornerRadius),
                                                  child: Art(
                                                      song: song,
                                                      size: double.infinity)),
                                              if (paused || loading || failed)
                                                Center(
                                                    child: _ArtBadge(
                                                        child: loading
                                                            ? const SizedBox
                                                                .square(
                                                                dimension: 24,
                                                                child: CircularProgressIndicator(
                                                                    strokeWidth:
                                                                        2))
                                                            : PhosphorAssetIcon(
                                                                name: failed
                                                                    ? 'speaker-slash'
                                                                    : 'play',
                                                                size: 28,
                                                                color: scheme
                                                                    .onSurface))),
                                              Center(
                                                  child: _HeartBurst(
                                                      count: burst)),
                                            ])))))),
                    const SizedBox(height: 16),
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                            _ReasonChip(text: card.reason),
                            const SizedBox(height: 10),
                            Text(song.title,
                                key: const ValueKey('explore-title'),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.headlineSmall),
                            const SizedBox(height: 2),
                            InkWell(
                                borderRadius: BorderRadius.circular(6),
                                onTap: () => leaveFor(
                                    () => openArtist(context, s, song)),
                                child: Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 4),
                                    child: Text(
                                        song.album.isEmpty ||
                                                song.album == song.artist
                                            ? song.artist
                                            : '${song.artist} · ${song.album}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodyLarge
                                            ?.copyWith(
                                                color:
                                                    scheme.onSurfaceVariant)))),
                            const SizedBox(height: 12),
                            FilledButton.tonalIcon(
                                key: const ValueKey('explore-play-full'),
                                onPressed: () async {
                                  await s.explore.markPlayedFull(card);
                                  s.startRadio(song);
                                  if (context.mounted) {
                                    await openPlayer(context, s);
                                  }
                                },
                                icon: const PhosphorAssetIcon(
                                    name: 'play', size: 20),
                                label: const Text('Play full song')),
                          ])),
                      const SizedBox(width: 8),
                      _ActionRail(s: s, card: card, leaveFor: leaveFor),
                    ]),
                    const SizedBox(height: 14),
                    Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: onScreen
                            ? ValueListenableBuilder<double>(
                                valueListenable: s.explore.progress,
                                builder: (context, value, _) =>
                                    _ClipProgress(value: value))
                            : const _ClipProgress(value: 0)),
                  ]))));
    });
  }
}

class _ClipProgress extends StatelessWidget {
  const _ClipProgress({required this.value});
  final double value;
  @override
  Widget build(BuildContext context) => Semantics(
      label: 'Preview progress',
      value: '${(value * 100).round()}%',
      child: ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
              value: value,
              minHeight: 3,
              backgroundColor: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: .12))));
}

class _ArtBadge extends StatelessWidget {
  const _ArtBadge({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => DecoratedBox(
      decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface.withValues(alpha: .72),
          shape: BoxShape.circle),
      child: Padding(padding: const EdgeInsets.all(18), child: child));
}

class _ReasonChip extends StatelessWidget {
  const _ReasonChip({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
        decoration: BoxDecoration(
            color: scheme.secondaryContainer.withValues(alpha: .8),
            borderRadius: BorderRadius.circular(999)),
        child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              PhosphorAssetIcon(
                  name: 'sparkle',
                  size: 14,
                  color: scheme.onSecondaryContainer),
              const SizedBox(width: 6),
              Flexible(
                  child: Text(text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .labelMedium
                          ?.copyWith(color: scheme.onSecondaryContainer))),
            ])));
  }
}

/// The big heart a double tap leaves on the artwork.
class _HeartBurst extends StatelessWidget {
  const _HeartBurst({required this.count});
  final int count;
  @override
  Widget build(BuildContext context) {
    if (count == 0 || motionDuration(context) == Duration.zero) {
      return const SizedBox.shrink();
    }
    return TweenAnimationBuilder<double>(
        key: ValueKey(count),
        tween: Tween(begin: 0, end: 1),
        duration: motionDuration(context, 700),
        builder: (context, t, _) {
          final scale = t < .3 ? .6 + t / .3 * .5 : 1.1 - (t - .3) * .15;
          final opacity = t < .6 ? 1.0 : (1 - (t - .6) / .4).clamp(0.0, 1.0);
          return Opacity(
              opacity: opacity,
              child: Transform.scale(
                  scale: scale,
                  child: PhosphorAssetIcon(
                      name: 'heart-fill',
                      size: 96,
                      color: Theme.of(context).colorScheme.primary)));
        });
  }
}

class _ActionRail extends StatelessWidget {
  const _ActionRail(
      {required this.s, required this.card, required this.leaveFor});
  final MusicSession s;
  final ExploreCard card;
  final Future<void> Function(Future<void> Function() open) leaveFor;

  @override
  Widget build(BuildContext context) {
    final song = card.song;
    final scheme = Theme.of(context).colorScheme;
    final liked = s.likes.contains(song.id);
    final artistId = song.providerArtistId?.trim() ?? '';
    final followed =
        artistId.isNotEmpty && s.library.hasSavedCollection('Artist', artistId);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      _RailButton(
          key: const ValueKey('explore-like'),
          icon: liked ? 'heart-fill' : 'heart',
          color: liked ? scheme.primary : null,
          label: liked ? 'Liked' : 'Like',
          tooltip: liked ? 'Remove from favorites' : 'Add to favorites',
          onPressed: () {
            s.like(song);
            s.explore.markLiked(card, !liked);
          }),
      _RailButton(
          key: const ValueKey('explore-follow'),
          icon: followed ? 'user-check' : 'user-plus',
          color: followed ? scheme.primary : null,
          label: followed ? 'Following' : 'Follow',
          tooltip: artistId.isEmpty
              ? 'Artist not available'
              : followed
                  ? 'Unfollow ${song.artist}'
                  : 'Follow ${song.artist}',
          onPressed: artistId.isEmpty
              ? null
              : () {
                  if (followed) {
                    s.library.removeSavedCollection('Artist', artistId);
                  } else {
                    s.library.saveCollection(SavedCollection(
                        kind: 'Artist',
                        providerId: artistId,
                        title: song.artist,
                        artworkUrl: song.artworkUrl));
                    s.explore.markFollowed(card);
                  }
                }),
      _RailButton(
          key: const ValueKey('explore-save'),
          icon: 'list-plus',
          label: 'Save',
          tooltip: 'Add to playlist',
          onPressed: () {
            s.explore.markSaved(card);
            showPlaylistPicker(context, s, song);
          }),
      _RailButton(
          key: const ValueKey('explore-more'),
          icon: 'dots-three',
          label: 'More',
          tooltip: 'More options',
          onPressed: () => _showExploreActions(context, s, card, leaveFor)),
    ]);
  }
}

class _RailButton extends StatelessWidget {
  const _RailButton(
      {super.key,
      required this.icon,
      required this.label,
      required this.tooltip,
      required this.onPressed,
      this.color});
  final String icon, label, tooltip;
  final VoidCallback? onPressed;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          IconButton(
              tooltip: tooltip,
              onPressed: onPressed,
              icon: AnimatedSwitcher(
                  duration: motionDuration(context, 180),
                  transitionBuilder: (child, animation) =>
                      ScaleTransition(scale: animation, child: child),
                  child: PhosphorAssetIcon(
                      key: ValueKey(icon),
                      name: icon,
                      size: 28,
                      color: enabled
                          ? color ?? scheme.onSurface
                          : scheme.onSurface.withValues(alpha: .38)))),
          ExcludeSemantics(
              child: Text(label,
                  style: Theme.of(context)
                      .textTheme
                      .labelSmall
                      ?.copyWith(color: scheme.onSurfaceVariant))),
        ]));
  }
}

void _showExploreActions(BuildContext context, MusicSession s, ExploreCard card,
    Future<void> Function(Future<void> Function()) leaveFor) {
  final song = card.song;
  final artistKey = homeArtistKey(song);
  showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) {
        Widget item(String icon, String title, VoidCallback onTap,
                {String? subtitle}) =>
            ListTile(
                leading: PhosphorAssetIcon(name: icon),
                title: Text(title),
                subtitle: subtitle == null ? null : Text(subtitle),
                onTap: () {
                  Navigator.pop(c);
                  onTap();
                });
        return SafeArea(
            child: ListView(shrinkWrap: true, children: [
          ListTile(
              title: Text(song.title,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(card.reason,
                  maxLines: 1, overflow: TextOverflow.ellipsis)),
          item(
              s.explore.state.loop ? 'repeat-once' : 'repeat',
              s.explore.state.loop ? 'Stop looping clips' : 'Loop this clip',
              () => s.explore.setLoop(!s.explore.state.loop)),
          item('queue', 'Play next', () => s.addToQueue(song, next: true)),
          if (song.videoId != null)
            item('copy', 'Copy link', () {
              Clipboard.setData(ClipboardData(
                  text: 'https://music.youtube.com/watch?v=${song.videoId}'));
              ScaffoldMessenger.maybeOf(context)
                  ?.showSnackBar(const SnackBar(content: Text('Link copied')));
            }),
          if (song.providerAlbumId != null || song.albumId.isNotEmpty)
            item('vinyl-record', 'Go to album',
                () => leaveFor(() async => openAlbum(context, s, song))),
          item('eye-slash', 'Not interested', () {
            s.hideTrack(song);
            s.explore.reject(card);
            _showHideUndo(context, 'You won\'t see this song again',
                () => s.unhideTrack(song.id));
          }, subtitle: 'Hide this song everywhere'),
          if (artistKey.isNotEmpty)
            item('minus-circle', 'Don\'t recommend ${song.artist}', () {
              s.hideArtist(song);
              s.explore.reject(card);
              _showHideUndo(context, '${song.artist} hidden',
                  () => s.unhideArtist(artistKey));
            }),
        ]));
      });
}

class _ExploreLoading extends StatelessWidget {
  const _ExploreLoading();
  @override
  Widget build(BuildContext context) => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox.square(
            dimension: 28, child: CircularProgressIndicator(strokeWidth: 2.5)),
        const SizedBox(height: 16),
        Text('Finding songs for you',
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ]));
}

class _ExploreMessage extends StatelessWidget {
  const _ExploreMessage(
      {required this.icon,
      required this.title,
      required this.message,
      this.action});
  final String icon, title, message;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Center(
      child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: EmptyView(
              title: title,
              message: message,
              illustration: PhosphorAssetIcon(
                  name: icon,
                  size: 40,
                  color: Theme.of(context).colorScheme.onSurfaceVariant),
              action: action)));
}
