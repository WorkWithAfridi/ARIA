part of '../../app/app.dart';

/// Width at which the desktop shell uses a rail instead of bottom navigation.
const desktopRailWidth = 760.0;

/// Width at which the queue/lyrics panel docks beside the page instead of
/// opening over it.
const desktopDockWidth = 1280.0;

bool get _desktopShell => Features.current.has(Feature.desktopShell);

/// The always-visible transport on desktop. Phones reach the player through
/// the bottom bar; a desktop window has the room to keep it on screen.
///
/// Only [_BarSeek] listens to position ticks, so the rest of the bar rebuilds
/// when the track or the play state changes, not every progress event.
class NowPlayingBar extends StatelessWidget {
  const NowPlayingBar({super.key, required this.s, this.compact = false});
  final MusicSession s;
  final bool compact;

  /// The bar when the desktop shell is on, and nothing otherwise.
  static Widget maybe(MusicSession s, {required bool compact}) => _desktopShell
      ? NowPlayingBar(s: s, compact: compact)
      : const SizedBox.shrink();

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      // `library` carries the liked set, so the heart follows a toggle.
      aspects: const [SessionAspect.track, SessionAspect.library],
      builder: (context) {
        if (!s.hasCurrent) return const SizedBox.shrink();
        final scheme = Theme.of(context).colorScheme;
        final bar = Material(
            color: scheme.surfaceContainer,
            child: DecoratedBox(
                decoration: BoxDecoration(
                    border: Border(
                        top: BorderSide(
                            color: scheme.outlineVariant, width: 1))),
                child: SizedBox(
                    height: compact ? 64 : 88,
                    child: compact ? _CompactBar(s: s) : _WideBar(s: s))));
        if (!Features.current.has(Feature.desktopInput)) return bar;
        return SongDropTarget(
            radius: 0,
            onDrop: (song) => s.addToQueue(song, next: true),
            child: bar);
      });
}

class _BarTrack extends StatelessWidget {
  const _BarTrack({required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) {
    final song = s.current;
    final style = Theme.of(context).textTheme;
    return InkWell(
        borderRadius: BorderRadius.circular(12),
        // A window keeps browsing beside the song (Now playing panel); the
        // full-screen player is the button at the end of the bar.
        onTap: () => Features.current.has(Feature.desktopPlayer)
            ? DesktopController.instance.togglePanel(DesktopPanel.nowPlaying)
            : openPlayer(context, s),
        child: Row(children: [
          ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Art(song: song, size: 56)),
          const SizedBox(width: 12),
          Expanded(
              child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style.titleSmall),
                Text(song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ])),
        ]));
  }
}

class _TransportButtons extends StatelessWidget {
  const _TransportButtons(
      {required this.s, this.size = 44, this.extras = true});
  final MusicSession s;
  final double size;
  final bool extras;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButtonTheme(
        data: IconButtonThemeData(
            style: IconButton.styleFrom(
                minimumSize: const Size.square(40),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (extras)
            IconButton(
                tooltip: 'Shuffle (Ctrl+S)',
                isSelected: s.shuffle,
                onPressed: () => s.setShuffle(!s.shuffle),
                icon: PhosphorAssetIcon.fromMaterialIcon(Icons.shuffle,
                    color: s.shuffle ? scheme.secondary : null)),
          IconButton(
              tooltip: 'Previous (Ctrl+←)',
              onPressed: () => s.next(-1),
              icon: PhosphorAssetIcon.fromMaterialIcon(Icons.skip_previous)),
          IconButton.filled(
              tooltip: s.busy
                  ? 'Loading'
                  : s.playing
                      ? 'Pause (Space)'
                      : 'Play (Space)',
              onPressed: s.busy ? null : s.toggle,
              icon: s.busy
                  ? SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: scheme.onPrimary))
                  : TransportIcon(playing: s.playing),
              style: IconButton.styleFrom(
                  minimumSize: Size.square(size),
                  maximumSize: Size.square(size),
                  shape: const CircleBorder())),
          IconButton(
              tooltip: 'Next (Ctrl+→)',
              onPressed: () => s.next(),
              icon: PhosphorAssetIcon.fromMaterialIcon(Icons.skip_next)),
          if (extras)
            IconButton(
                tooltip: switch (s.repeatMode) {
                  QueueRepeat.off => 'Repeat queue (Ctrl+R)',
                  QueueRepeat.all => 'Repeat track (Ctrl+R)',
                  QueueRepeat.one => 'Turn repeat off (Ctrl+R)',
                },
                isSelected: s.repeatMode != QueueRepeat.off,
                onPressed: s.cycleRepeat,
                icon: PhosphorAssetIcon.fromMaterialIcon(
                    s.repeatMode == QueueRepeat.one
                        ? Icons.repeat_one
                        : Icons.repeat,
                    color: s.repeatMode != QueueRepeat.off
                        ? scheme.secondary
                        : null)),
        ]));
  }
}

class _WideBar extends StatelessWidget {
  const _WideBar({required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(children: [
        Expanded(flex: 3, child: _BarTrack(s: s)),
        const SizedBox(width: 16),
        Expanded(
            flex: 5,
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _TransportButtons(s: s),
                          _BarSeek(s: s),
                        ])))),
        const SizedBox(width: 16),
        Expanded(flex: 3, child: _BarActions(s: s)),
      ]));
}

class _CompactBar extends StatelessWidget {
  const _CompactBar({required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) => Column(children: [
        _BarProgressLine(s: s),
        Expanded(
            child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Row(children: [
                  Expanded(child: _BarTrack(s: s)),
                  _TransportButtons(s: s, size: 40, extras: false),
                ]))),
      ]);
}

class _BarProgressLine extends StatelessWidget {
  const _BarProgressLine({required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.progress],
      builder: (context) => LinearProgressIndicator(
          value: s.busy ? null : (s.position / s.duration).clamp(0, 1),
          minHeight: 2,
          color: Theme.of(context).colorScheme.primary,
          backgroundColor: Theme.of(context).colorScheme.outlineVariant));
}

/// Seek slider with elapsed and total time.
class _BarSeek extends StatefulWidget {
  const _BarSeek({required this.s});
  final MusicSession s;
  @override
  State<_BarSeek> createState() => _BarSeekState();
}

class _BarSeekState extends State<_BarSeek> {
  double? _scrub;
  MusicSession get s => widget.s;

  String fmt(int v) => '${v ~/ 60}:${(v % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.progress],
      builder: (context) {
        final duration = s.duration.toDouble();
        final position = (_scrub ?? s.position.toDouble()).clamp(0.0, duration);
        final canScrub = !s.busy && duration > 0;
        final label = Theme.of(context).textTheme.bodySmall;
        return SizedBox(
            height: 28,
            child: Row(children: [
              SizedBox(
                  width: 44,
                  child: Text(fmt(position.round()),
                      textAlign: TextAlign.end, style: label)),
              Expanded(
                  child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                          trackHeight: 3,
                          thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 6),
                          overlayShape:
                              const RoundSliderOverlayShape(overlayRadius: 12)),
                      child: Semantics(
                          label: 'Track progress',
                          value:
                              '${fmt(position.round())} of ${fmt(s.duration)}',
                          increasedValue:
                              '${fmt((position + 5).clamp(0, duration).round())} of ${fmt(s.duration)}',
                          decreasedValue:
                              '${fmt((position - 5).clamp(0, duration).round())} of ${fmt(s.duration)}',
                          child: ExcludeSemantics(
                              child: Slider(
                                  min: 0,
                                  max: max(duration, 1),
                                  value: position,
                                  onChanged: canScrub
                                      ? (value) =>
                                          setState(() => _scrub = value)
                                      : null,
                                  onChangeEnd: canScrub
                                      ? (value) {
                                          s.seek(value.round());
                                          setState(() => _scrub = null);
                                        }
                                      : null))))),
              SizedBox(width: 44, child: Text(fmt(s.duration), style: label)),
            ]));
      });
}

/// Like, panels, equalizer, volume.
class _BarActions extends StatelessWidget {
  const _BarActions({required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) {
    final desktop = DesktopController.instance;
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
        builder: (context, box) => ListenableBuilder(
            listenable: desktop,
            builder: (context, _) => FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: IconButtonTheme(
                    data: IconButtonThemeData(
                        style: IconButton.styleFrom(
                            minimumSize: const Size.square(40),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                      tooltip: s.liked ? 'Unlike (Ctrl+L)' : 'Like (Ctrl+L)',
                      onPressed: () => s.like(s.current),
                      icon: PhosphorAssetIcon.fromMaterialIcon(
                          s.liked ? Icons.favorite : Icons.favorite_border,
                          color: s.liked ? scheme.secondary : null)),
                  IconButton(
                      tooltip: 'Now playing view',
                      isSelected: desktop.panelOpen &&
                          desktop.panel == DesktopPanel.nowPlaying,
                      onPressed: () =>
                          desktop.togglePanel(DesktopPanel.nowPlaying),
                      icon: PhosphorAssetIcon.fromMaterialIcon(
                          Icons.play_circle_outline,
                          color: desktop.panelOpen &&
                                  desktop.panel == DesktopPanel.nowPlaying
                              ? scheme.secondary
                              : null)),
                  IconButton(
                      tooltip: 'Lyrics (Ctrl+Y)',
                      isSelected: desktop.panelOpen &&
                          desktop.panel == DesktopPanel.lyrics,
                      onPressed: () => desktop.togglePanel(DesktopPanel.lyrics),
                      icon: PhosphorAssetIcon.fromMaterialIcon(
                          Icons.lyrics_outlined,
                          color: desktop.panelOpen &&
                                  desktop.panel == DesktopPanel.lyrics
                              ? scheme.secondary
                              : null)),
                  IconButton(
                      tooltip: 'Queue (Ctrl+Q)',
                      isSelected: desktop.panelOpen &&
                          desktop.panel == DesktopPanel.queue,
                      onPressed: () => desktop.togglePanel(DesktopPanel.queue),
                      icon: PhosphorAssetIcon(
                          name: 'queue',
                          color: desktop.panelOpen &&
                                  desktop.panel == DesktopPanel.queue
                              ? scheme.secondary
                              : null)),
                  if (desktop.devices.length > 1)
                    IconButton(
                        tooltip: 'Audio output',
                        onPressed: () => showOutputPicker(context),
                        icon: const PhosphorAssetIcon(name: 'headphones')),
                  IconButton(
                      tooltip: desktop.muted ? 'Unmute (M)' : 'Mute (M)',
                      onPressed: desktop.toggleMute,
                      icon: PhosphorAssetIcon(
                          name: desktop.effectiveVolume == 0
                              ? 'speakerSlash'
                              : 'speakerHigh')),
                  if (box.maxWidth >= (desktop.devices.length > 1 ? 400 : 360))
                    SizedBox(
                        width: 104,
                        child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                                trackHeight: 3,
                                thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 6),
                                overlayShape: const RoundSliderOverlayShape(
                                    overlayRadius: 12)),
                            child: Slider(
                                semanticFormatterCallback: (v) =>
                                    '${(v * 100).round()} percent',
                                value: desktop.effectiveVolume,
                                onChanged: desktop.setVolume))),
                  IconButton(
                      tooltip: 'Full screen player',
                      onPressed: () => openPlayer(context, s),
                      icon: const PhosphorAssetIcon(name: 'corners-out')),
                ])))));
  }
}
