part of '../../app/app.dart';

const pagePadding = EdgeInsets.fromLTRB(16, 8, 16, 16);
const contentWidth = 1120.0;

void openScreen(BuildContext context, Widget screen) => Navigator.of(context)
    .push(PageRouteBuilder<void>(
        pageBuilder: (_, __, ___) => screen,
        transitionDuration: motionDuration(context, 240),
        reverseTransitionDuration: motionDuration(context, 180),
        transitionsBuilder: (context, animation, secondary, child) =>
            FadeTransition(
                opacity: CurvedAnimation(
                    parent: animation, curve: Curves.easeOutCubic),
                child: SlideTransition(
                    position: Tween<Offset>(
                            begin: const Offset(.025, .01), end: Offset.zero)
                        .animate(CurvedAnimation(
                            parent: animation, curve: Curves.easeOutCubic)),
                    child: child))));
void openPlayer(BuildContext context, MusicSession s) =>
    openScreen(context, NowPlaying(s: s));
void openAlbum(BuildContext context, MusicSession s, Song song) => openScreen(
    context,
    CollectionPage(
        s: s,
        title: song.album,
        items: s.knownTracks.where((x) => x.albumId == song.albumId).toList(),
        kind: 'Album',
        providerId: song.providerAlbumId));
void openArtist(BuildContext context, MusicSession s, Song song) => openScreen(
    context,
    CollectionPage(
        s: s,
        title: song.artist,
        items: s.knownTracks.where((x) => x.artistId == song.artistId).toList(),
        kind: 'Artist',
        providerId: song.providerArtistId));

class Brand extends StatelessWidget {
  const Brand({super.key});
  @override
  Widget build(BuildContext context) =>
      const Row(mainAxisSize: MainAxisSize.min, children: [
        WaveMark(size: 26),
        SizedBox(width: 8),
        Flexible(
            child: Text('Stillwave',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)))
      ]);
}

class Page extends StatelessWidget {
  const Page(
      {super.key, required this.title, required this.child, this.action});
  final String title;
  final Widget child;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Center(
      child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: contentWidth),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Row(children: [
                  Expanded(
                      child: Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.headlineLarge)),
                  if (action != null) action!,
                  const SizedBox(width: 12),
                  const Brand(),
                ])),
            Expanded(child: Entrance(child: child))
          ])));
}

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
        return Stack(fit: StackFit.expand, children: [
          Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: constraints.maxHeight * (extendCover ? 1 : .58),
              child: ClipRect(
                  child: ImageFiltered(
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
                          colors: extendCover
                              ? [
                                  surface.withValues(alpha: .28),
                                  surface.withValues(alpha: .38),
                                  surface.withValues(alpha: .64),
                                  surface,
                                ]
                              : [
                                  surface.withValues(alpha: .4),
                                  surface.withValues(alpha: .52),
                                  surface.withValues(alpha: .82),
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
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text,
          style:
              Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 18)));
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
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        illustration ??
            Icon(icon,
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

class AppNavigation extends StatelessWidget {
  const AppNavigation(
      {super.key, required this.s, this.rail = false, this.nested = false});
  final MusicSession s;
  final bool rail, nested;
  void select(BuildContext c, int i) {
    s.selectTab(i);
    if (nested) Navigator.of(c).popUntil((r) => r.isFirst);
  }

  static const labels = ['Home', 'Search', 'Library', 'Settings'];
  static const icons = [
    Icons.home_outlined,
    Icons.search,
    Icons.library_music_outlined,
    Icons.light_mode_outlined
  ];
  @override
  Widget build(BuildContext context) => rail
      ? NavigationRail(
          selectedIndex: s.tab,
          onDestinationSelected: (i) => select(context, i),
          labelType: NavigationRailLabelType.all,
          destinations: List.generate(
              4,
              (i) => NavigationRailDestination(
                  icon: Icon(icons[i]), label: Text(labels[i]))))
      : MediaQuery.removePadding(
          context: context,
          removeTop: true,
          child: NavigationBar(
              height: 64,
              selectedIndex: s.tab,
              onDestinationSelected: (i) => select(context, i),
              destinations: List.generate(
                  4,
                  (i) => NavigationDestination(
                      icon: Icon(icons[i]), label: labels[i]))));
}

class DetailFrame extends StatelessWidget {
  const DetailFrame(
      {super.key,
      required this.s,
      required this.title,
      required this.child,
      this.actions = const [],
      this.transport = true,
      this.section = false});
  final MusicSession s;
  final String title;
  final Widget child;
  final List<Widget> actions;
  final bool transport;
  final bool section;
  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.navigation, SessionAspect.track],
      builder: (context) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light.copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: Colors.black),
          child: Scaffold(
              extendBodyBehindAppBar: !section,
              backgroundColor: Colors.transparent,
              appBar: section
                  ? null
                  : AppBar(
                      backgroundColor: Colors.transparent,
                      surfaceTintColor: Colors.transparent,
                      forceMaterialTransparency: true,
                      elevation: 0,
                      scrolledUnderElevation: 0,
                      systemOverlayStyle: SystemUiOverlayStyle.light,
                      title: Row(children: [
                        Expanded(
                            child: Text(title,
                                maxLines: 1, overflow: TextOverflow.ellipsis)),
                        const SizedBox(width: 12),
                        const Brand(),
                      ]),
                      actions: actions),
              body: SafeArea(
                  top: false,
                  child: Stack(children: [
                    Positioned.fill(child: TrackBackdrop(song: s.current)),
                    Padding(
                        padding: EdgeInsets.only(
                            top: section
                                ? 0
                                : MediaQuery.paddingOf(context).top +
                                    kToolbarHeight),
                        child: Row(children: [
                          if (transport &&
                              MediaQuery.sizeOf(context).width >= 760)
                            AppNavigation(s: s, rail: true, nested: true),
                          Expanded(
                              child: Column(children: [
                            Expanded(
                                child: Center(
                                    child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                            maxWidth: contentWidth),
                                        child: section
                                            ? Page(title: title, child: child)
                                            : Entrance(child: child)))),
                            if (transport && s.hasCurrent)
                              Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(12, 0, 12, 8),
                                  child: MiniPlayer(
                                      s: s,
                                      onTap: () => openPlayer(context, s))),
                            if (transport &&
                                MediaQuery.sizeOf(context).width < 760)
                              AppNavigation(s: s, nested: true)
                          ]))
                        ]))
                  ])))));
}

class TrackRow extends StatelessWidget {
  const TrackRow(
      {super.key,
      required this.song,
      required this.s,
      this.onPlay,
      this.showDownload = false});
  final Song song;
  final MusicSession s;
  final VoidCallback? onPlay;
  final bool showDownload;
  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.track, SessionAspect.downloads],
      builder: (context) {
        final active = s.current.id == song.id && s.playing;
        final progress = s.downloading[song.id];
        return AnimatedContainer(
            duration: motionDuration(context, 160),
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: active
                        ? Theme.of(context)
                            .colorScheme
                            .secondary
                            .withValues(alpha: .35)
                        : Colors.transparent)),
            child: ListTile(
                minTileHeight: 56,
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                minVerticalPadding: 4,
                leading: Art(song: song, size: 40),
                title: Text(song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight:
                            active ? FontWeight.w600 : FontWeight.w400)),
                subtitle: progress != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                            Text('${s.downloads.state.stages[song.id] == 'converting' ? 'Converting to MP3' : 'Downloading'} ${(progress * 100).round()}%',
                                style: const TextStyle(fontSize: 12)),
                            LinearProgressIndicator(
                                value: progress,
                                color: Theme.of(context).colorScheme.primary)
                          ])
                    : Text(s.downloads.state.errors[song.id] ?? song.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12)),
                onTap: onPlay ?? () => s.play(song),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (showDownload)
                    IconButton(
                        tooltip: progress != null ? 'Cancel download' : s.downloaded.contains(song.id) ? 'Delete downloaded file' : 'Download ${song.title}',
                        icon: Icon(progress != null ? Icons.close : s.downloaded.contains(song.id) ? Icons.download_done : Icons.download_outlined, size: 20),
                        onPressed: () => requestTrackDownload(context, s, song)),
                  IconButton(
                      tooltip: 'Actions for ${song.title}',
                      icon: const Icon(Icons.more_vert, size: 20),
                      onPressed: () => showTrackActions(context, s, song))
                ])));
      });
}

Future<void> requestTrackDownload(BuildContext context, MusicSession s, Song song) async {
  if (s.downloaded.contains(song.id)) {
    final remove = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: const Text('Delete downloaded file?'),
      content: Text('Remove “${song.title}” from device storage? Other apps will also lose access to this copy.'),
      actions: [TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Delete'))]));
    if (remove != true) return;
  }
  s.download(song);
}

void showTrackActions(BuildContext context, MusicSession s, Song song) {
  showModalBottomSheet<void>(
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
                        for (final item in [
                          'Play now',
                          'Play next',
                          'Add to queue',
                          'Add to playlist',
                          s.likes.contains(song.id) ? 'Unfavorite' : 'Favorite',
                          'Go to artist',
                          'Go to album',
                          if (s.downloaded.contains(song.id)) 'Share audio file',
                          s.downloading.containsKey(song.id)
                              ? 'Cancel download'
                              : s.downloaded.contains(song.id)
                                  ? 'Remove download'
                                  : 'Download'
                        ])
                          ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(item),
                              onTap: () {
                                Navigator.pop(c);
                                switch (item) {
                                  case 'Play now':
                                    s.play(song);
                                    break;
                                  case 'Play next':
                                    s.addToQueue(song, next: true);
                                    break;
                                  case 'Add to queue':
                                    s.addToQueue(song);
                                    break;
                                  case 'Favorite':
                                  case 'Unfavorite':
                                    s.like(song);
                                    break;
                                  case 'Go to artist':
                                    openArtist(context, s, song);
                                    break;
                                  case 'Go to album':
                                    openAlbum(context, s, song);
                                    break;
                                  case 'Share audio file':
                                    DownloadsViewModel._channel.invokeMethod<void>('share', {'uri': s.downloads.state.files[song.id]});
                                    break;
                                  case 'Add to playlist':
                                    showPlaylistPicker(context, s, song);
                                    break;
                                  default:
                                    requestTrackDownload(context, s, song);
                                }
                              })
                      ])))));
}

Future<String?> playlistNameDialog(BuildContext context, MusicSession s,
    {String? current}) async {
  final controller = TextEditingController(text: current);
  final form = PlaylistFormViewModel();
  final result = await showDialog<String>(
      context: context,
      builder: (c) => BlocBuilder<PlaylistFormViewModel, String?>(
          bloc: form,
          builder: (c, error) => AlertDialog(
                  title: Text(
                      current == null ? 'Create playlist' : 'Rename playlist'),
                  content: TextField(
                      autofocus: true,
                      controller: controller,
                      maxLength: 60,
                      decoration: InputDecoration(
                          labelText: 'Playlist name', errorText: error),
                      onChanged: (_) {
                        form.validate(null);
                      }),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: () {
                          final name = controller.text.trim();
                          final problem = current == null
                              ? s.createPlaylist(name)
                              : s.renamePlaylist(current, name);
                          if (problem != null) {
                            form.validate(problem);
                          } else {
                            Navigator.pop(c, name);
                          }
                        },
                        child: Text(current == null ? 'Create' : 'Save'))
                  ])));
  // Dispose after the dialog's closing transition has released its text field.
  Future<void>.delayed(const Duration(milliseconds: 300), controller.dispose);
  await form.close();
  return result;
}

void showPlaylistPicker(BuildContext context, MusicSession s, Song song) {
  showModalBottomSheet<void>(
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
                    s.addPlaylistTrack(p, song);
                    Navigator.pop(c);
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text('Added to $p')));
                  }),
            ListTile(
                leading: const Icon(Icons.add),
                title: const Text('Create playlist'),
                onTap: () async {
                  Navigator.pop(c);
                  final name = await playlistNameDialog(context, s);
                  if (name != null) s.addPlaylistTrack(name, song);
                })
          ])));
}

class ArtworkCard extends StatelessWidget {
  const ArtworkCard(
      {super.key,
      required this.song,
      required this.onTap,
      this.title,
      this.artist = false,
      this.order = 0});
  final Song song;
  final VoidCallback onTap;
  final String? title;
  final bool artist;
  final int order;
  @override
  Widget build(BuildContext context) => Entrance(
      order: order,
      child: Material(
          color: Colors.transparent,
          child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onTap,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AspectRatio(
                        aspectRatio: 1,
                        child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Art(song: song, size: double.infinity))),
                    const SizedBox(height: 6),
                    Text(title ?? (artist ? song.artist : song.album),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15)),
                    const SizedBox(height: 2),
                    Text(artist ? 'Artist' : song.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant))
                  ]))));
}

class MiniPlayer extends StatefulWidget {
  const MiniPlayer({super.key, required this.s, required this.onTap});
  final MusicSession s;
  final VoidCallback onTap;
  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
  MusicSession get s => widget.s;
  VoidCallback get onTap => widget.onTap;
  Offset _drag = Offset.zero;

  void _finishSwipe(DragEndDetails details) {
    final delta = _drag;
    _drag = Offset.zero;
    final velocity = details.velocity.pixelsPerSecond;
    if (delta.dx.abs() > delta.dy.abs()) {
      if (delta.dx.abs() >= 48 ||
          (delta.dx.abs() >= 16 && velocity.dx.abs() >= 450 &&
              delta.dx.sign == velocity.dx.sign)) {
        s.next(delta.dx < 0 ? -1 : 1);
      }
    } else if (delta.dy <= -36 ||
        (delta.dy <= -16 && velocity.dy <= -450)) {
      onTap();
    }
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.track],
      builder: (context) => !s.hasCurrent
          ? const SizedBox.shrink()
          : SessionView(
              session: s,
              aspects: const [SessionAspect.progress],
              builder: (context) => ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: Stack(children: [
                    Positioned.fill(
                        child: Opacity(
                            opacity: .6,
                            child: TrackBackdrop(
                                song: s.current, extendCover: true))),
                    BackdropFilter(
                        filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                        child: Material(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest
                                .withValues(alpha: .32),
                            elevation: 0,
                            shadowColor: Colors.black.withValues(alpha: .35),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(22),
                                side: BorderSide(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .outlineVariant
                                        .withValues(alpha: .65))),
                            clipBehavior: Clip.antiAlias,
                            child: GestureDetector(
                                onPanStart: (_) => _drag = Offset.zero,
                                onPanUpdate: (details) => _drag += details.delta,
                                onPanEnd: _finishSwipe,
                                onPanCancel: () => _drag = Offset.zero,
                                child: InkWell(
                                onTap: onTap,
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                              10, 12, 6, 13),
                                          child: Row(children: [
                                            MotionSwitcher(
                                                child: Art(
                                                    key: ValueKey(s.current.id),
                                                    song: s.current,
                                                    size: 48)),
                                            const SizedBox(width: 10),
                                            Expanded(
                                                child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                  Text(s.current.title,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                          fontSize: 15)),
                                                  Text(
                                                      s.playbackError
                                                          ? 'Playback failed'
                                                          : s.current.artist,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis)
                                                ])),
                                            IconButton(
                                                tooltip: s.busy
                                                    ? 'Loading'
                                                    : s.playing
                                                        ? 'Pause'
                                                        : 'Play',
                                                onPressed:
                                                    s.busy ? null : s.toggle,
                                                icon: TransportIcon(
                                                    playing: s.playing)),
                                            if (MediaQuery.sizeOf(context)
                                                    .width >
                                                600)
                                              IconButton(
                                                  tooltip: 'Next track',
                                                  onPressed: () => s.next(),
                                                  icon: const Icon(
                                                      Icons.skip_next))
                                          ])),
                                      Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8),
                                          child: LinearProgressIndicator(
                                              value: s.busy
                                                  ? null
                                                  : (s.position / s.duration)
                                                      .clamp(0, 1),
                                              minHeight: 3,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .primary,
                                              backgroundColor: Theme.of(context)
                                                  .dividerColor))
                                    ])))))
                  ]))));
}
