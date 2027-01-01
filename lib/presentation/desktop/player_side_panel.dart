part of '../../app/app.dart';

/// The Now playing column beside the page (docked from [desktopDockWidth],
/// over the page below that). One scrolling view holds the artwork, lyrics,
/// artist, credits and the queue, so there is a single side menu; the bar's
/// Lyrics and Queue buttons scroll to their section instead of swapping tabs.
class PlayerSidePanel extends StatelessWidget {
  const PlayerSidePanel({super.key, required this.s});
  final MusicSession s;

  /// 320 on the compact desktop, 360 otherwise.
  static double get width =>
      DesktopTokens.enabled ? DesktopTokens.compact.panelWidth : 360;

  @override
  Widget build(BuildContext context) {
    final desktop = desktopController;
    final scheme = Theme.of(context).colorScheme;
    return Material(
        color: scheme.surfaceContainerLow,
        child: DecoratedBox(
            decoration: BoxDecoration(
                border: Border(left: BorderSide(color: scheme.outlineVariant))),
            child: SizedBox(
                width: width,
                child: _compact
                    ? _CompactPanelBody(s: s)
                    : Column(children: [
                  Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
                      child: Row(children: [
                        Expanded(
                            child: Text('Now playing',
                                style: panelHeadingStyle(context))),
                        IconButton(
                            tooltip: 'Close panel',
                            onPressed: desktop.closePanel,
                            icon: const PhosphorAssetIcon(name: 'x')),
                      ])),
                  Expanded(child: NowPlayingPanel(s: s)),
                ]))));
  }
}

class _PanelQueue extends StatefulWidget {
  const _PanelQueue({required this.s});
  final MusicSession s;

  @override
  State<_PanelQueue> createState() => _PanelQueueState();
}

class _PanelQueueState extends State<_PanelQueue>
    with _QueueSelection<_PanelQueue> {
  @override
  MusicSession get s => widget.s;

  Widget _section(BuildContext context, String title, List<Song> songs,
      {required bool autoplay}) {
    if (songs.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(title, style: panelMetaStyle(context))),
      if (autoplay)
        Padding(
            padding: const EdgeInsets.fromLTRB(
                Space.s16, Space.s4, Space.s16, Space.s8),
            child: QueueMixPicker(s: s)),
      ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: !_compact,
          itemCount: songs.length,
          onReorder: (from, to) {
            final ids = [for (final song in songs) song.id];
            if (to > from) to--;
            ids.insert(to, ids.removeAt(from));
            s.playback.reorderSection(ids);
          },
          itemBuilder: (context, i) {
            final song = songs[i];
            final desktop = Features.current.has(Feature.desktopInput);
            void remove() {
              final before = s.playback.state;
              final index =
                  before.queue.indexWhere((item) => item.id == song.id);
              if (index < 0) return;
              s.removeFromQueue(index);
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
                  content: Text('Removed ${song.title}'),
                  action: SnackBarAction(
                      label: 'Undo',
                      onPressed: () => s.playback.restoreQueue(before))));
            }

            void move(int delta) {
              final to = i + delta;
              if (to < 0 || to >= songs.length) return;
              final ids = songs.map((song) => song.id).toList();
              ids.insert(to, ids.removeAt(i));
              s.playback.reorderSection(ids);
            }

            final row = QueueSongRow(
                s: s,
                song: song,
                selected: _pickedQueueIds.contains(song.id),
                onSelect:
                    desktop ? (range) => _pickQueueSong(song, range) : null,
                hoverTrailing: desktop
                    ? IconButton(
                        tooltip: 'Remove from queue',
                        onPressed: remove,
                        icon: const PhosphorAssetIcon(name: 'x', size: 20))
                    : null,
                autoplay: autoplay);
            return CallbackShortcuts(
                key: ValueKey('panel-${song.id}'),
                bindings: {
                  if (desktop) ...{
                    const SingleActivator(LogicalKeyboardKey.delete): remove,
                    const SingleActivator(LogicalKeyboardKey.arrowUp,
                        alt: true): () => move(-1),
                    const SingleActivator(LogicalKeyboardKey.arrowDown,
                        alt: true): () => move(1),
                  }
                },
                child: _compact
                    ? Row(children: [
                        ReorderableDragStartListener(
                            index: i,
                            child: MouseRegion(
                                cursor: SystemMouseCursors.grab,
                                child: SizedBox(
                                    width: 24,
                                    height: 52,
                                    child: Center(
                                        child: PhosphorAssetIcon(
                                            name: 'dots-six-vertical',
                                            size: 20,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant
                                                .withValues(alpha: .6)))))),
                        Expanded(child: row),
                      ])
                    : row);
          }),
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
        return SongDropTarget(
            radius: 0,
            onDrop: (song) {
              s.addToQueue(song);
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                  SnackBar(content: Text('Added ${song.title} to the queue')));
            },
            // Inside the Now playing column: no scrolling of its own and no
            // current-song row (the artwork above is the current song).
            child: ListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 8),
                children: [
              _queueSelectionBar(sections.all),
              _section(context, 'Next in queue', sections.queued,
                  autoplay: false),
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
            ]));
      });
}

/// In-flow panel for windows wide enough to dock it.
class DesktopPanelSlot extends StatelessWidget {
  const DesktopPanelSlot({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: desktopController,
      builder: (context, _) => desktopController.panelOpen &&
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
      listenable: desktopController,
      builder: (context, _) {
        final width = MediaQuery.sizeOf(context).width;
        if (!desktopController.panelOpen ||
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

/// The compact panel: tabs for Now playing, Queue and Lyrics, one at a time.
class _CompactPanelBody extends StatelessWidget {
  const _CompactPanelBody({required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) {
    final desktop = desktopController;
    return Column(children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 8),
          child: Row(children: [
            Expanded(
                child: SegmentedTabs<DesktopPanel>(
                    expand: true,
                    options: const [
                      (DesktopPanel.nowPlaying, 'Playing'),
                      (DesktopPanel.queue, 'Queue'),
                      (DesktopPanel.lyrics, 'Lyrics'),
                    ],
                    selected: desktop.panel,
                    onChanged: desktop.selectPanel)),
            IconButton(
                tooltip: 'Close panel',
                onPressed: desktop.closePanel,
                icon: const PhosphorAssetIcon(name: 'x', size: 20)),
          ])),
      Expanded(
          child: switch (desktop.panel) {
        DesktopPanel.nowPlaying => NowPlayingPanel(s: s),
        DesktopPanel.queue => _QueueTab(s: s),
        DesktopPanel.lyrics => _LyricsTab(s: s),
      }),
    ]);
  }
}

/// The whole queue with its actions as 32 px icon buttons.
class _QueueTab extends StatelessWidget {
  const _QueueTab({required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SessionView(
        session: s,
        aspects: const [SessionAspect.queue, SessionAspect.track],
        builder: (context) {
          final state = s.playback.state;
          final upcoming = QueueSections.of(state).all;
          return Column(children: [
            Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
                child: Row(children: [
                  Expanded(
                      child: Text(
                          upcoming.isEmpty
                              ? 'Queue'
                              : 'Queue · ${upcoming.length} next',
                          style: theme.textTheme.titleMedium)),
                  IconButton(
                      tooltip: state.shuffle ? 'Shuffle is on' : 'Shuffle',
                      onPressed: () => s.setShuffle(!state.shuffle),
                      icon:
                          const PhosphorAssetIcon(name: 'shuffle', size: 20)),
                  IconButton(
                      tooltip: 'Save as playlist',
                      onPressed: upcoming.isEmpty
                          ? null
                          : () async {
                              final name = await playlistNameDialog(context, s);
                              if (name != null) {
                                s.addPlaylistTracks(name, upcoming);
                              }
                            },
                      icon:
                          const PhosphorAssetIcon(name: 'list-plus', size: 20)),
                  IconButton(
                      tooltip: 'Clear the queue',
                      onPressed: upcoming.isEmpty ? null : s.clearUpcoming,
                      icon: const PhosphorAssetIcon(name: 'trash', size: 20)),
                ])),
            Expanded(
                child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
                    child: _PanelQueue(s: s))),
          ]);
        });
  }
}

/// The lyrics of the current song, synced when the source has timing.
class _LyricsTab extends StatefulWidget {
  const _LyricsTab({required this.s});
  final MusicSession s;
  @override
  State<_LyricsTab> createState() => _LyricsTabState();
}

class _LyricsTabState extends State<_LyricsTab> {
  final _lyrics = LyricsRepository();
  late Future<TrackLyrics?> _loaded;
  String _key = '';
  MusicSession get s => widget.s;

  @override
  void initState() {
    super.initState();
    if (s.hasCurrent) {
      _key = LyricsRepository.metadataKey(s.current);
      _loaded = _lyrics.forSong(s.current);
    } else {
      _loaded = Future.value(null);
    }
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.track],
      builder: (context) {
        if (!s.hasCurrent) {
          return Center(
              child: Text('Nothing is playing yet.',
                  style: panelMetaStyle(context)));
        }
        final key = LyricsRepository.metadataKey(s.current);
        if (key != _key) {
          _key = key;
          _loaded = _lyrics.forSong(s.current);
        }
        return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: SessionView(
                session: s,
                aspects: const [SessionAspect.progress],
                builder: (context) => LyricsPanel(
                    s: s,
                    key: ValueKey(s.current.id),
                    lyrics: _loaded,
                    position: s.position,
                    positionMilliseconds: s.positionMilliseconds)));
      });
}
