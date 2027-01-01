part of '../../app/app.dart';

/// Settings on TV (docs/TV.md §5.6): categories at the left, items at the
/// right. Switches toggle on select and choices open a side panel. Deeper
/// pages (sources, equalizer, audio output, status) open full screen.
class TvSettingsPane extends StatefulWidget {
  const TvSettingsPane({super.key, required this.s, this.standalone = false});
  final MusicSession s;

  /// Opened as a page of its own (not from the rail): it draws its own
  /// background and safe area.
  final bool standalone;

  @override
  State<TvSettingsPane> createState() => _TvSettingsPaneState();
}

enum _TvSettingsGroup {
  appearance('Appearance', 'palette'),
  playback('Playback', 'play-circle'),
  sound('Sound', 'equalizer'),
  library('Library', 'music-notes'),
  about('About', 'info');

  const _TvSettingsGroup(this.label, this.icon);
  final String label, icon;
}

class _TvSettingsPaneState extends State<TvSettingsPane> {
  MusicSession get s => widget.s;
  _TvSettingsGroup _group = _TvSettingsGroup.appearance;

  static String _theme(ThemeMode mode) => switch (mode) {
        ThemeMode.system => 'System',
        ThemeMode.light => 'Light',
        ThemeMode.dark => 'Dark',
      };

  static String _interface(InterfaceMode mode) => switch (mode) {
        InterfaceMode.automatic => 'Automatic',
        InterfaceMode.tv => 'TV',
        InterfaceMode.phone => 'Phone',
      };

  static String _quality(StreamQuality value) => switch (value) {
        StreamQuality.auto => 'Automatic',
        StreamQuality.high => 'High',
        StreamQuality.dataSaver => 'Data saver',
      };

  /// A choice in a side panel; the current value is listed first.
  void _choose<T>(BuildContext context, String title, List<T> values, T current,
          String Function(T) label, ValueChanged<T> onChosen) =>
      unawaited(showTvPanel<void>(context,
          title: title,
          builder: (_) => TvActionList(actions: [
                for (final value in values)
                  (
                    label:
                        value == current ? '${label(value)}  ✓' : label(value),
                    run: () => onChosen(value),
                  ),
              ])));

  List<TvSettingRow> _items(BuildContext context) {
    final features = Features.current;
    switch (_group) {
      case _TvSettingsGroup.appearance:
        return [
          TvSettingRow(
              title: 'Theme',
              value: _theme(s.theme),
              onSelect: () => _choose(context, 'Theme', ThemeMode.values,
                  s.theme, _theme, s.setTheme)),
          TvSettingRow(
              title: 'Artwork ambience',
              subtitle: 'Colour from the artwork behind Now Playing',
              toggle: s.dynamicTheme,
              onSelect: () => s.setDynamicTheme(!s.dynamicTheme)),
          if (features.has(Feature.tvInterface))
            TvSettingRow(
                key: const ValueKey('tv-setting-interface'),
                title: 'Interface',
                subtitle: 'Phone shows the touch layout on this screen',
                value: _interface(s.interfaceMode),
                onSelect: () => _choose(
                    context,
                    'Interface',
                    InterfaceMode.values,
                    s.interfaceMode,
                    _interface,
                    s.setInterfaceMode)),
        ];
      case _TvSettingsGroup.playback:
        return [
          if (features.has(Feature.audioQuality))
            TvSettingRow(
                title: 'Streaming quality',
                value: _quality(s.streamQuality),
                onSelect: () => _choose(
                    context,
                    'Streaming quality',
                    StreamQuality.values,
                    s.streamQuality,
                    _quality,
                    s.setStreamQuality))
          else
            TvSettingRow(
                title: 'High quality audio',
                toggle: s.quality,
                onSelect: () => s.setQuality(!s.quality)),
          TvSettingRow(
              title: 'Autoplay similar music',
              subtitle: 'Keep playing similar songs when the queue ends',
              toggle: s.playback.state.autoplay,
              onSelect: () => s.setAutoplay(!s.playback.state.autoplay)),
          TvSettingRow(
              title: 'Autoplay mix',
              value: s.autoplay.state.mix.label,
              onSelect: () => _choose(
                  context,
                  'Autoplay mix',
                  QueueMix.values,
                  s.autoplay.state.mix,
                  (mix) => mix.label,
                  s.autoplay.setMix)),
          TvSettingRow(
              title: 'Your taste',
              subtitle: 'What ARIA learned, and how to steer it',
              onSelect: () => openScreen(context, TastePage(s: s))),
          TvSettingRow(
              title: 'Sleep timer',
              value: sleepTimerLabel(s.sleepTimer.state) ?? 'Off',
              onSelect: () => showSleepTimerSheet(context, s)),
          if (s.providers.providers.isNotEmpty)
            TvSettingRow(
                title: 'Music sources',
                subtitle: 'Where songs play from, and backups when one fails',
                onSelect: () => openScreen(context, SourcesPage(s: s))),
        ];
      case _TvSettingsGroup.sound:
        return [
          TvSettingRow(
              title: 'Equalizer',
              value: s.eq ? s.preset : 'Off',
              onSelect: () => openScreen(context, EqualizerPage(s: s))),
          TvSettingRow(
              title: 'Audio output',
              value: s.device,
              onSelect: () => openScreen(context, DevicesPage(s: s))),
        ];
      case _TvSettingsGroup.library:
        final hidden = s.library.state.hiddenTracks.length +
            s.library.state.hiddenArtists.length;
        return [
          TvSettingRow(
              title: 'Offline mode',
              subtitle: 'Browse saved music only',
              toggle: s.offline,
              onSelect: () => s.setOffline(!s.offline)),
          TvSettingRow(
              key: const ValueKey('tv-setting-send'),
              title: 'Send from phone',
              subtitle: 'Searches, playlist links and backups',
              onSelect: () => unawaited(showTvSendFromPhone(context, s))),
          TvSettingRow(
              title: 'Hidden music',
              value: hidden == 0 ? 'None' : '$hidden hidden',
              onSelect: () =>
                  openScreen(context, HiddenRecommendationsPage(s: s))),
          TvSettingRow(
              title: 'Replay introduction',
              subtitle: 'Pick artists you love again',
              onSelect: () {
                s.replayIntro();
                Navigator.of(context).popUntil((route) => route.isFirst);
              }),
        ];
      case _TvSettingsGroup.about:
        return [
          TvSettingRow(
              title: 'System status',
              subtitle: 'Connection and audio support',
              onSelect: () => openScreen(context, StatusPage(s: s))),
          if (s.updates != null)
            TvSettingRow(
                title: 'About & updates',
                onSelect: () => openScreen(context, UpdatesPage(s: s))),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final pane = SessionView(
        session: s,
        aspects: const [
          SessionAspect.preferences,
          SessionAspect.track,
          SessionAspect.library,
          SessionAspect.equalizer,
          SessionAspect.queue,
        ],
        builder: (context) {
          final items = _items(context);
          return TvPage(
              title: 'Settings',
              child: Padding(
                  padding: const EdgeInsets.only(left: TvShell.gutter),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                            width: 220,
                            child: TvRegion(
                                debugLabel: 'settings-groups',
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      for (final group
                                          in _TvSettingsGroup.values)
                                        Padding(
                                            padding: const EdgeInsets.only(
                                                bottom: Space.s8),
                                            child: TvButton(
                                                key: ValueKey(
                                                    'tv-settings-${group.name}'),
                                                label: group.label,
                                                icon: group.icon,
                                                selected: _group == group,
                                                onSelect: () => setState(
                                                    () => _group = group),
                                                onFocusChange: (focused) {
                                                  if (focused &&
                                                      _group != group) {
                                                    setState(
                                                        () => _group = group);
                                                  }
                                                })),
                                    ]))),
                        const SizedBox(width: Space.s24),
                        Expanded(
                            child: TvGrid(
                                key: ValueKey(_group),
                                debugLabel: 'settings-${_group.name}',
                                itemCount: items.length,
                                mainExtent: TvSettingRow.height,
                                spacing: Space.s8,
                                padding: const EdgeInsets.only(
                                    right: TvTokens.safeHorizontal),
                                itemBuilder: (context, index, node) =>
                                    items[index].withFocusNode(node))),
                      ])));
        });
    if (!widget.standalone) return pane;
    return Scaffold(
        backgroundColor: context.studio.canvas,
        body: Padding(
            padding: const EdgeInsets.only(
                left: TvTokens.safeHorizontal - TvShell.gutter),
            child: TvInitialFocus(child: pane)));
  }
}

/// A settings row: title, an optional line under it, and its value or
/// switch state at the right.
class TvSettingRow extends StatelessWidget {
  const TvSettingRow({
    super.key,
    required this.title,
    this.subtitle = '',
    this.value,
    this.toggle,
    required this.onSelect,
    this.focusNode,
  });

  final String title, subtitle;
  final String? value;

  /// A switch's state; null for rows that open something.
  final bool? toggle;
  final VoidCallback onSelect;
  final FocusNode? focusNode;

  static const height = 72.0;

  TvSettingRow withFocusNode(FocusNode node) => TvSettingRow(
      key: key,
      title: title,
      subtitle: subtitle,
      value: value,
      toggle: toggle,
      onSelect: onSelect,
      focusNode: node);

  @override
  Widget build(BuildContext context) {
    final studio = context.studio;
    return TvFocusable(
        focusNode: focusNode,
        scale: TvRow.focusScale,
        radius: Radii.control,
        label: [
          title,
          if (value != null) value!,
          if (toggle != null) toggle! ? 'on' : 'off',
        ].join(', '),
        onSelect: onSelect,
        builder: (context, focused) => Container(
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: Space.s16),
            decoration: BoxDecoration(
                color: focused ? studio.surfaceInteractive : studio.surface,
                borderRadius: BorderRadius.circular(Radii.control)),
            child: Row(children: [
              Expanded(
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TvType.body(context)),
                    if (subtitle.isNotEmpty)
                      Text(subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TvType.meta(context)),
                  ])),
              if (value != null)
                ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: Text(value!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TvType.meta(context))),
              if (toggle != null)
                ExcludeFocus(
                    child: IgnorePointer(
                        child: Switch(value: toggle!, onChanged: (_) {}))),
              if (toggle == null) ...[
                const SizedBox(width: Space.s8),
                const PhosphorAssetIcon(name: 'caret-right', size: 20),
              ],
            ])));
  }
}
