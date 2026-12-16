part of '../../../app/app.dart';

class NowPlaying extends StatelessWidget {
  const NowPlaying({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [
        SessionAspect.track,
        SessionAspect.preferences,
        SessionAspect.library
      ],
      builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('Now Playing'), actions: [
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
                return SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Center(
                        child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 980),
                            child: wide
                                ? Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                        Expanded(child: Center(child: art)),
                                        const SizedBox(width: 28),
                                        Expanded(child: controls)
                                      ])
                                : ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 400),
                                    child: Column(children: [
                                      art,
                                      const SizedBox(height: 8),
                                      controls
                                    ])))));
              }))));
}

class PlaybackControls extends StatelessWidget {
  const PlaybackControls({super.key, required this.s});
  final MusicSession s;
  String fmt(int v) => '${v ~/ 60}:${(v % 60).toString().padLeft(2, '0')}';
  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.progress],
      builder: (context) => Column(mainAxisSize: MainAxisSize.min, children: [
            Slider(
                semanticFormatterCallback: (v) =>
                    '${fmt(v.round())} of ${fmt(s.duration)}',
                value: s.position.clamp(0, s.duration).toDouble(),
                max: s.duration.toDouble(),
                onChanged: s.busy ? null : (v) => s.seek(v.round())),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(fmt(s.position),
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
