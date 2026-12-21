part of '../../app/app.dart';

/// Queue and lyrics beside the page (docked from [desktopDockWidth], over the
/// page below that). Shares the queue sections, rows and lyrics view with the
/// phone screens.
class PlayerSidePanel extends StatelessWidget {
  const PlayerSidePanel({super.key, required this.s});
  final MusicSession s;

  static const width = 360.0;

  @override
  Widget build(BuildContext context) {
    final desktop = DesktopController.instance;
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
        listenable: desktop,
        builder: (context, _) => Material(
            color: scheme.surfaceContainerLow,
            child: DecoratedBox(
                decoration: BoxDecoration(
                    border:
                        Border(left: BorderSide(color: scheme.outlineVariant))),
                child: SizedBox(
                    width: width,
                    child: Column(children: [
                      Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                          child: Row(children: [
                            Expanded(
                                child: SegmentedButton<DesktopPanel>(
                                    showSelectedIcon: false,
                                    segments: const [
                                      ButtonSegment(
                                          value: DesktopPanel.queue,
                                          label: Text('Queue')),
                                      ButtonSegment(
                                          value: DesktopPanel.lyrics,
                                          label: Text('Lyrics')),
                                    ],
                                    selected: {desktop.panel},
                                    onSelectionChanged: (value) =>
                                        desktop.togglePanel(value.first))),
                            IconButton(
                                tooltip: 'Close panel',
                                onPressed: desktop.closePanel,
                                icon: PhosphorAssetIcon(name: 'x')),
                          ])),
                      Expanded(
                          child: desktop.panel == DesktopPanel.queue
                              ? _PanelQueue(s: s)
                              : _PanelLyrics(s: s)),
                    ])))));
  }
}

class _PanelQueue extends StatelessWidget {
  const _PanelQueue({required this.s});
  final MusicSession s;

  Widget _section(BuildContext context, String title, List<Song> songs,
      {required bool autoplay}) {
    if (songs.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(title, style: Theme.of(context).textTheme.titleSmall)),
      ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: true,
          itemCount: songs.length,
          onReorder: (from, to) {
            final ids = [for (final song in songs) song.id];
            if (to > from) to--;
            ids.insert(to, ids.removeAt(from));
            s.playback.reorderSection(ids);
          },
          itemBuilder: (context, i) => GestureDetector(
              key: ValueKey('panel-${songs[i].id}'),
              behavior: HitTestBehavior.translucent,
              onSecondaryTapUp: (d) =>
                  showTrackMenu(context, s, songs[i], d.globalPosition),
              child: QueueSongRow(s: s, song: songs[i], autoplay: autoplay))),
    ]);
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.queue],
      builder: (context) {
        final state = s.playback.state;
        final sections = QueueSections.of(state);
        final source = state.source;
        return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text('Now playing',
                  style: Theme.of(context).textTheme.titleSmall)),
          QueueSongRow(s: s, song: s.current),
          _section(context, 'Next in queue', sections.queued, autoplay: false),
          _section(
              context,
              source == null ? 'Next up' : 'Next from ${source.label}',
              sections.context,
              autoplay: false),
          _section(context, 'Autoplay', sections.autoplay, autoplay: true),
          if (sections.all.isEmpty)
            Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Nothing is queued after this song.',
                    style: Theme.of(context).textTheme.bodySmall)),
        ]);
      });
}

class _PanelLyrics extends StatefulWidget {
  const _PanelLyrics({required this.s});
  final MusicSession s;
  @override
  State<_PanelLyrics> createState() => _PanelLyricsState();
}

class _PanelLyricsState extends State<_PanelLyrics> {
  final _lyrics = LyricsRepository();
  late Future<TrackLyrics?> _loaded;
  late String _key;
  late final StreamSubscription<PlaybackState> _subscription;
  MusicSession get s => widget.s;

  @override
  void initState() {
    super.initState();
    _key = LyricsRepository.metadataKey(s.current);
    _loaded = _lyrics.forSong(s.current);
    _subscription = s.playback.stream.listen((_) {
      final key = LyricsRepository.metadataKey(s.current);
      if (key == _key || !mounted) return;
      _key = key;
      setState(() => _loaded = _lyrics.forSong(s.current));
    });
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.progress],
      builder: (context) => LyricsPanel(
          key: ValueKey(s.current.id),
          lyrics: _loaded,
          position: s.position,
          positionMilliseconds: s.positionMilliseconds));
}

/// In-flow panel for windows wide enough to dock it.
class DesktopPanelSlot extends StatelessWidget {
  const DesktopPanelSlot({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: DesktopController.instance,
      builder: (context, _) => DesktopController.instance.panelOpen &&
              MediaQuery.sizeOf(context).width >= desktopDockWidth
          ? PlayerSidePanel(s: s)
          : const SizedBox.shrink());
}

/// The same panel over the page for narrower windows.
class DesktopPanelOverlay extends StatelessWidget {
  const DesktopPanelOverlay({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: DesktopController.instance,
      builder: (context, _) {
        final width = MediaQuery.sizeOf(context).width;
        if (!DesktopController.instance.panelOpen ||
            width >= desktopDockWidth) {
          return const SizedBox.shrink();
        }
        return Positioned(
            top: 0,
            right: 0,
            bottom: 0,
            width: min(PlayerSidePanel.width, width),
            child: Material(elevation: 8, child: PlayerSidePanel(s: s)));
      });
}
