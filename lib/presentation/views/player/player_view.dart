part of '../../../app/app.dart';

class NowPlaying extends StatefulWidget {
  const NowPlaying({super.key, required this.s});
  final MusicSession s;
  @override
  State<NowPlaying> createState() => _NowPlayingState();
}

class _NowPlayingState extends State<NowPlaying> {
  late final LyricsRepository _lyrics = LyricsRepository();
  late Future<TrackLyrics?> _loaded;
  late String _trackId = widget.s.current.id;
  late final StreamSubscription<PlaybackState> _trackSubscription;
  MusicSession get s => widget.s;

  @override
  void initState() {
    super.initState();
    _loaded = _lyrics.forSong(s.current);
    _trackSubscription = s.playback.stream.listen((_) => _trackChanged());
  }

  void _trackChanged() {
    if (_trackId == s.current.id) return;
    _trackId = s.current.id;
    setState(() => _loaded = _lyrics.forSong(s.current));
  }

  @override
  void dispose() {
    _trackSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [
        SessionAspect.track,
        SessionAspect.preferences,
        SessionAspect.library
      ],
      builder: (context) => Scaffold(
          appBar: AppBar(
              title: Row(children: [
                const Expanded(
                    child: Text('Now Playing',
                        maxLines: 1, overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 8),
                const Brand(),
              ]),
              actions: [
                IconButton(
                    tooltip: 'Track actions',
                    onPressed: () => showTrackActions(context, s, s.current),
                    icon: const Icon(Icons.more_horiz)),
                IconButton(
                    tooltip: 'Open queue',
                    onPressed: () => openScreen(context, QueuePage(s: s)),
                    icon: const Icon(Icons.queue_music))
              ]),
          body: SafeArea(
              top: false,
              child: LayoutBuilder(builder: (context, box) {
                final wide = box.maxWidth >= 900;
                final art = AnimatedSize(
                    duration: motionDuration(context),
                    child: MotionSwitcher(
                        duration: 240,
                        child: Art(
                            key: ValueKey(s.current.id),
                            song: s.current,
                            size: s.playbackError
                                ? 112
                                : wide
                                    ? min(320, box.maxHeight - 80)
                                    : min(min(box.maxWidth - 48, 280),
                                        max(120, box.maxHeight - 330)))));
                final controls = Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(s.current.title,
                              maxLines: 2,
                              style: Theme.of(context).textTheme.titleLarge),
                          subtitle: Text(s.current.artist),
                          trailing: IconButton(
                              tooltip: s.liked ? 'Unlike track' : 'Like track',
                              onPressed: () => s.like(s.current),
                              icon: MotionSwitcher(
                                  child: Icon(
                                      s.liked
                                          ? Icons.favorite
                                          : Icons.favorite_border,
                                      key: ValueKey(s.liked))))),
                      if (s.playbackError) ...[
                        const SizedBox(height: 20),
                        StatePanel(
                            title: 'Playback failed',
                            message: s.offline
                                ? 'This track is not downloaded. Choose a song from your offline library.'
                                : s.playbackMessage.isNotEmpty
                                    ? '${s.playbackMessage}. Try another track or retry.'
                                    : 'This track could not be loaded. Choose another track or try again.',
                            icon: Icons.error_outline,
                            button: s.offline ? 'Offline library' : 'Retry',
                            onPressed: () {
                              if (s.offline) {
                                openScreen(
                                    context,
                                    CollectionPage(
                                        s: s,
                                        title: 'Offline library',
                                        items: const [],
                                        kind: 'Offline library'));
                              } else {
                                s.play(s.current);
                              }
                            })
                      ] else ...[
                        if (s.busy)
                          const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: LinearProgressIndicator()),
                        PlaybackControls(s: s),
                        const SizedBox(height: 8),
                        Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              TextButton.icon(
                                  onPressed: () =>
                                      openScreen(context, DevicesPage(s: s)),
                                  icon: const Icon(Icons.speaker_outlined),
                                  label: Text(s.device)),
                              TextButton.icon(
                                  onPressed: () =>
                                      openScreen(context, EqualizerPage(s: s)),
                                  icon: const Icon(Icons.tune),
                                  label: const Text('EQ')),
                              TextButton.icon(
                                  onPressed: () =>
                                      openScreen(context, QueuePage(s: s)),
                                  icon: const Icon(Icons.queue_music),
                                  label: const Text('Queue'))
                            ]),
                        if ((wide || box.maxHeight > 720) &&
                            s.queue.any((song) => song.id != s.current.id)) ...[
                          const SizedBox(height: 12),
                          SectionHeading(
                              title: 'Up next',
                              action: 'View queue',
                              onAction: () =>
                                  openScreen(context, QueuePage(s: s))),
                          ...s.queue
                              .where((song) => song.id != s.current.id)
                              .take(wide ? 3 : 2)
                              .map((song) => TrackRow(song: song, s: s)),
                        ]
                      ]
                    ]);
                return CustomScrollView(slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                    sliver: SliverToBoxAdapter(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1000),
                          child: wide
                              ? Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                      Expanded(
                                          flex: 5, child: Center(child: art)),
                                      const SizedBox(width: 44),
                                      Expanded(flex: 4, child: controls),
                                    ])
                              : ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 460),
                                  child: Column(children: [
                                    SizedBox(
                                        height: max(
                                            0, (box.maxHeight - 650) * .16)),
                                    art,
                                    const SizedBox(height: 24),
                                    controls,
                                  ])),
                        ),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
                    sliver: SliverToBoxAdapter(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 760),
                          child: SessionView(
                            session: s,
                            aspects: const [SessionAspect.progress],
                            builder: (context) => LyricsPanel(
                                lyrics: _loaded, position: s.position),
                          ),
                        ),
                      ),
                    ),
                  ),
                ]);
              }))));
}

class LyricsPanel extends StatelessWidget {
  const LyricsPanel({super.key, required this.lyrics, required this.position});
  final Future<TrackLyrics?> lyrics;
  final int position;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Expanded(child: SectionTitle('Lyrics')),
            Text('LRCLIB', style: Theme.of(context).textTheme.labelSmall),
          ]),
          const SizedBox(height: 12),
          FutureBuilder<TrackLyrics?>(
            future: lyrics,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(child: CircularProgressIndicator()));
              }
              final data = snapshot.data;
              if (data == null || data.lines.isEmpty) {
                return Card(
                    child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(children: [
                          const Icon(Icons.lyrics_outlined, size: 30),
                          const SizedBox(height: 10),
                          Text(
                              snapshot.hasError
                                  ? 'Lyrics could not be loaded'
                                  : 'Lyrics aren’t available for this track',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 6),
                          Text(
                              'Lyrics are provided by LRCLIB when a match is available.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall),
                        ])));
              }
              if (!data.synced)
                return Card(
                    child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                            data.lines.map((line) => line.text).join('\n'),
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(height: 1.8))));
              var active = data.lines
                  .lastIndexWhere((line) => line.at.inSeconds <= position);
              if (active < 0) active = 0;
              final start = max(0, min(active - 2, data.lines.length - 7));
              final end = min(data.lines.length, start + 8);
              return Card(
                  child: Padding(
                      padding: const EdgeInsets.symmetric(
                          vertical: 20, horizontal: 22),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var i = start; i < end; i++)
                              Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 7),
                                  child: AnimatedDefaultTextStyle(
                                      duration:
                                          const Duration(milliseconds: 220),
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineSmall!
                                          .copyWith(
                                              fontWeight: i == active
                                                  ? FontWeight.w800
                                                  : FontWeight.w500,
                                              color: i == active
                                                  ? Theme.of(context)
                                                      .colorScheme
                                                      .onSurface
                                                  : Theme.of(context)
                                                      .colorScheme
                                                      .onSurface
                                                      .withOpacity(.42),
                                              height: 1.15),
                                      child: Text(data.lines[i].text))),
                          ])));
            },
          ),
        ],
      );
}

class PlaybackControls extends StatefulWidget {
  const PlaybackControls({super.key, required this.s});
  final MusicSession s;
  @override
  State<PlaybackControls> createState() => _PlaybackControlsState();
}

class _PlaybackControlsState extends State<PlaybackControls> {
  double? _scrubPosition;
  MusicSession get s => widget.s;
  String fmt(int v) => '${v ~/ 60}:${(v % 60).toString().padLeft(2, '0')}';
  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.progress],
      builder: (context) => Column(mainAxisSize: MainAxisSize.min, children: [
            Slider(
                semanticFormatterCallback: (v) =>
                    '${fmt(v.round())} of ${fmt(s.duration)}',
                value: (_scrubPosition ?? s.position.toDouble())
                    .clamp(0, s.duration.toDouble()),
                max: s.duration.toDouble(),
                onChanged:
                    s.busy ? null : (v) => setState(() => _scrubPosition = v),
                onChangeStart: (v) => setState(() => _scrubPosition = v),
                onChangeEnd: (v) {
                  s.seek(v.round());
                  setState(() => _scrubPosition = null);
                }),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(fmt((_scrubPosition ?? s.position.toDouble()).round()),
                  style: Theme.of(context).textTheme.bodySmall),
              Text(fmt(s.duration),
                  style: Theme.of(context).textTheme.bodySmall)
            ]),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              IconButton(
                  tooltip: 'Shuffle',
                  isSelected: s.shuffle,
                  onPressed: () {
                    s.setShuffle(!s.shuffle);
                  },
                  icon: Icon(Icons.shuffle,
                      color: s.shuffle
                          ? Theme.of(context).colorScheme.secondary
                          : null)),
              IconButton(
                  tooltip: 'Previous',
                  onPressed: () => s.next(-1),
                  icon: const Icon(Icons.skip_previous)),
              IconButton.filled(
                  tooltip: s.busy
                      ? 'Loading'
                      : s.playing
                          ? 'Pause'
                          : 'Play',
                  onPressed: s.busy ? null : s.toggle,
                  icon: TransportIcon(playing: s.playing),
                  iconSize: 36),
              IconButton(
                  tooltip: 'Next',
                  onPressed: () => s.next(),
                  icon: const Icon(Icons.skip_next)),
              IconButton(
                  tooltip: 'Repeat track',
                  isSelected: s.repeat,
                  onPressed: () {
                    s.setRepeat(!s.repeat);
                  },
                  icon: Icon(Icons.repeat,
                      color: s.repeat
                          ? Theme.of(context).colorScheme.secondary
                          : null))
            ])
          ]));
}

class QueuePage extends StatelessWidget {
  const QueuePage({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      builder: (context) {
        final upcoming = s.queue.where((x) => x.id != s.current.id).toList();
        return DetailFrame(
            s: s,
            title: 'Queue',
            transport: false,
            child: ReorderableListView.builder(
                padding: pagePadding,
                header: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionTitle('Now playing'),
                      TrackRow(song: s.current, s: s),
                      const SizedBox(height: 20),
                      Row(children: [
                        const Expanded(child: SectionTitle('Up next')),
                        TextButton(
                            onPressed: upcoming.isEmpty
                                ? null
                                : () {
                                    s.clearUpcoming();
                                  },
                            child: const Text('Clear'))
                      ]),
                      if (upcoming.isEmpty)
                        const EmptyView(
                            title: 'You are all caught up',
                            message:
                                'Add songs to your queue from a track menu.')
                    ]),
                itemCount: upcoming.length,
                buildDefaultDragHandles: false,
                onReorder: (a, b) {
                  s.reorderUpcoming(a, b);
                },
                itemBuilder: (context, i) {
                  final x = upcoming[i];
                  return ListTile(
                      key: ValueKey(x.id),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      leading: Art(song: x, size: 44),
                      title: Text(x.title,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(x.artist),
                      onTap: () => s.play(x),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        PopupMenuButton<String>(
                            tooltip: 'Queue actions for ${x.title}',
                            onSelected: (v) {
                              final at = s.queue.indexOf(x);
                              if (v == 'Remove') {
                                s.removeFromQueue(at);
                              } else {
                                final move = v == 'Move up' ? -1 : 1;
                                s.moveInQueue(x, move);
                              }
                            },
                            itemBuilder: (_) => const [
                                  PopupMenuItem(
                                      value: 'Move up', child: Text('Move up')),
                                  PopupMenuItem(
                                      value: 'Move down',
                                      child: Text('Move down')),
                                  PopupMenuItem(
                                      value: 'Remove', child: Text('Remove'))
                                ]),
                        ReorderableDragStartListener(
                            index: i,
                            child: const Padding(
                                padding: EdgeInsets.all(8),
                                child: Icon(Icons.drag_handle)))
                      ]));
                }));
      });
}
