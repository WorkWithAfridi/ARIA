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
            color: _compact
                ? scheme.surfaceContainerLowest
                : scheme.surfaceContainer,
            child: DecoratedBox(
                decoration: BoxDecoration(
                    border: Border(
                        top: BorderSide(
                            color: scheme.outlineVariant, width: 1))),
                child: SizedBox(
                    height: compact
                        ? 64
                        : DesktopTokens.of(context).barHeight,
                    child: compact
                        ? _CompactBar(s: s)
                        : _compact
                            ? _CompactWideBar(s: s)
                            : _WideBar(s: s))));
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
        // full-screen player opens from the panel's artwork.
        onTap: () => Features.current.has(Feature.desktopPlayer)
            ? desktopController.togglePanel(DesktopPanel.nowPlaying)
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
                _BarArtist(
                    s: s,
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
                tooltip: shortcutLabel('Shuffle (Ctrl+S)'),
                isSelected: s.shuffle,
                onPressed: () => s.setShuffle(!s.shuffle),
                icon: ToggleGlyph(name: 'shuffle', selected: s.shuffle)),
          IconButton(
              tooltip: shortcutLabel('Previous (Ctrl+←)'),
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
              tooltip: shortcutLabel('Next (Ctrl+→)'),
              onPressed: () => s.next(),
              icon: PhosphorAssetIcon.fromMaterialIcon(Icons.skip_next)),
          if (extras)
            IconButton(
                tooltip: switch (s.repeatMode) {
                  QueueRepeat.off => shortcutLabel('Repeat queue (Ctrl+R)'),
                  QueueRepeat.all => shortcutLabel('Repeat track (Ctrl+R)'),
                  QueueRepeat.one => shortcutLabel('Turn repeat off (Ctrl+R)'),
                },
                isSelected: s.repeatMode != QueueRepeat.off,
                onPressed: s.cycleRepeat,
                icon: ToggleGlyph(
                    name: s.repeatMode == QueueRepeat.one
                        ? 'repeat-once'
                        : 'repeat',
                    selected: s.repeatMode != QueueRepeat.off)),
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
  const _BarSeek({required this.s, this.compact = false});
  final MusicSession s;
  final bool compact;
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
        final label = widget.compact
            ? Theme.of(context).textTheme.labelSmall
            : Theme.of(context).textTheme.bodySmall;
        return SizedBox(
            height: widget.compact ? 20 : 28,
            child: Row(children: [
              SizedBox(
                  width: widget.compact ? 40 : 44,
                  child: Text(fmt(position.round()),
                      textAlign: TextAlign.end, style: label)),
              if (widget.compact) const SizedBox(width: 4),
              Expanded(
                  child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                          trackHeight: widget.compact ? 4 : 3,
                          activeTrackColor: widget.compact
                              ? Theme.of(context).colorScheme.onSurface
                              : null,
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
              if (widget.compact) const SizedBox(width: 4),
              SizedBox(
                  width: widget.compact ? 40 : 44,
                  child: Text(fmt(s.duration), style: label)),
            ]));
      });
}

/// Like, panels, equalizer, volume.
class _BarActions extends StatelessWidget {
  const _BarActions({required this.s, this.compact = false});
  final MusicSession s;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final desktop = desktopController;
    final scheme = Theme.of(context).colorScheme;
    if (compact) return _compactActions(context, desktop, scheme);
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
                      tooltip: s.liked ? shortcutLabel('Unlike (Ctrl+L)') : shortcutLabel('Like (Ctrl+L)'),
                      onPressed: () => s.like(s.current),
                      icon: PhosphorAssetIcon.fromMaterialIcon(
                          s.liked ? Icons.favorite : Icons.favorite_border,
                          color: s.liked ? scheme.onSurface : null)),
                  IconButton(
                      tooltip: shortcutLabel('Queue (Ctrl+Q)'),
                      isSelected: desktop.panelOpen &&
                          desktop.panel == DesktopPanel.queue,
                      onPressed: () => desktop.togglePanel(DesktopPanel.queue),
                      icon: PhosphorAssetIcon(
                          name: 'queue',
                          color: desktop.panelOpen &&
                                  desktop.panel == DesktopPanel.queue
                              ? scheme.onSurface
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
                  // Heart, queue, output and mute (40 each) plus the slider.
                  if (box.maxWidth >= (desktop.devices.length > 1 ? 270 : 230))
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
                ])))));
  }
}

/// The 72 px bar of the compact desktop: track and like on the left,
/// transport and a thin seek bar in the middle, queue, lyrics, output and
/// volume on the right.
class _CompactWideBar extends StatelessWidget {
  const _CompactWideBar({required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(children: [
        Expanded(child: _CompactBarTrack(s: s)),
        ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 380, maxWidth: 560),
            child: SizedBox(
                width: 560,
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _CompactTransport(s: s),
                      _BarSeek(s: s, compact: true),
                    ]))),
        Expanded(child: _BarActions(s: s, compact: true)),
      ]));
}

/// The artist under the song title: opens the artist (a picker when the
/// song credits several), as on the Now playing panel. A source note shown
/// in its place is plain text.
class _BarArtist extends StatelessWidget {
  const _BarArtist({required this.s, this.style});
  final MusicSession s;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final song = s.current;
    final note = s.sourceNote;
    final text = Text(note.isNotEmpty ? note : song.artist,
        maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    if (note.isNotEmpty || song.artist.trim().isEmpty) return text;
    return Tooltip(
        message: 'Go to artist',
        child: InkWell(
            borderRadius: BorderRadius.circular(4),
            mouseCursor: SystemMouseCursors.click,
            onTap: () => openArtist(context, s, song),
            child: text));
  }
}

class _CompactBarTrack extends StatelessWidget {
  const _CompactBarTrack({required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) {
    final song = s.current;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(children: [
      InkWell(
          borderRadius: BorderRadius.circular(4),
          onTap: () => Features.current.has(Feature.desktopPlayer)
              ? desktopController.togglePanel(DesktopPanel.nowPlaying)
              : openPlayer(context, s),
          child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Art(song: song, size: 48))),
      const SizedBox(width: 12),
      Flexible(
          child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Text(song.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall),
            const SizedBox(height: 2),
            _BarArtist(s: s, style: theme.textTheme.bodySmall),
          ])),
      const SizedBox(width: 4),
      IconButton(
          tooltip: s.liked ? shortcutLabel('Unlike (Ctrl+L)') : shortcutLabel('Like (Ctrl+L)'),
          onPressed: () => s.like(s.current),
          icon: PhosphorAssetIcon(
              name: s.liked ? 'heart-fill' : 'heart',
              color: s.liked ? scheme.primary : null)),
    ]);
  }
}

/// Shuffle, previous, play, next, repeat in 32 px targets; the play button is
/// a 36 px circle (docs/DESKTOP_COMPACT.md §4.1).
class _CompactTransport extends StatelessWidget {
  const _CompactTransport({required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(
          tooltip: shortcutLabel('Shuffle (Ctrl+S)'),
          isSelected: s.shuffle,
          onPressed: () => s.setShuffle(!s.shuffle),
          icon: ToggleGlyph(name: 'shuffle', selected: s.shuffle)),
      IconButton(
          tooltip: shortcutLabel('Previous (Ctrl+←)'),
          onPressed: () => s.next(-1),
          icon: const PhosphorAssetIcon(name: 'skip-back', size: 20, fixed: true)),
      const SizedBox(width: 4),
      IconButton(
          tooltip: s.busy
              ? 'Loading'
              : s.playing
                  ? 'Pause (Space)'
                  : 'Play (Space)',
          onPressed: s.busy ? null : s.toggle,
          style: IconButton.styleFrom(
              backgroundColor: scheme.onSurface,
              foregroundColor: scheme.surface,
              disabledBackgroundColor: scheme.onSurface.withValues(alpha: .4),
              shape: const CircleBorder(),
              minimumSize: const Size.square(36),
              maximumSize: const Size.square(36),
              padding: EdgeInsets.zero),
          icon: s.busy
              ? SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: scheme.surface))
              : PhosphorAssetIcon(
                  name: s.playing ? 'pause-fill' : 'play-fill',
                  size: 20,
                  color: scheme.surface)),
      const SizedBox(width: 4),
      IconButton(
          tooltip: shortcutLabel('Next (Ctrl+→)'),
          onPressed: () => s.next(),
          icon: const PhosphorAssetIcon(name: 'skip-forward', size: 20, fixed: true)),
      IconButton(
          tooltip: switch (s.repeatMode) {
            QueueRepeat.off => shortcutLabel('Repeat queue (Ctrl+R)'),
            QueueRepeat.all => shortcutLabel('Repeat track (Ctrl+R)'),
            QueueRepeat.one => shortcutLabel('Turn repeat off (Ctrl+R)'),
          },
          isSelected: s.repeatMode != QueueRepeat.off,
          onPressed: s.cycleRepeat,
          icon: ToggleGlyph(
              name:
                  s.repeatMode == QueueRepeat.one ? 'repeat-once' : 'repeat',
              selected: s.repeatMode != QueueRepeat.off)),
    ]);
  }
}

extension on _BarActions {
  /// Queue, lyrics, output and volume (the like button sits beside the song).
  Widget _compactActions(
      BuildContext context, DesktopController desktop, ColorScheme scheme) {
    Widget panelButton(String icon, String tooltip, DesktopPanel target) =>
        IconButton(
            tooltip: tooltip,
            isSelected: desktop.panelOpen && desktop.panel == target,
            onPressed: () => desktop.togglePanel(target),
            icon: PhosphorAssetIcon(
                name: icon,
                color: desktop.panelOpen && desktop.panel == target
                    ? scheme.primary
                    : null));
    return ListenableBuilder(
        listenable: desktop,
        builder: (context, _) => Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  panelButton('queue', shortcutLabel('Queue (Ctrl+Q)'), DesktopPanel.queue),
                  panelButton('text-aa', shortcutLabel('Lyrics (Ctrl+Y)'), DesktopPanel.lyrics),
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
                              ? 'speaker-slash'
                              : 'speaker-high')),
                  SizedBox(
                      width: 96,
                      child: Slider(
                          semanticFormatterCallback: (v) =>
                              '${(v * 100).round()} percent',
                          value: desktop.effectiveVolume,
                          onChanged: desktop.setVolume)),
                ]))));
  }
}
