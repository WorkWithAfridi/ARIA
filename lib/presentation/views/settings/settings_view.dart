part of '../../../app/app.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [
        SessionAspect.preferences,
        SessionAspect.downloads,
        SessionAspect.track,
        SessionAspect.library,
        SessionAspect.equalizer
      ],
      builder: (context) => DetailFrame(
          s: s,
          title: 'Settings',
          transport: false,
          railMark: 'settings',
          child: LayoutBuilder(builder: (context, box) {
            final experience =
                _FlatSettingsSection(title: 'Your experience', children: [
              if (s.install case final install?)
                ListTile(
                    leading: const PhosphorAssetIcon(name: 'download-simple'),
                    title: const Text('Install app'),
                    subtitle: const Text(
                        'Downloads and the equalizer, on your phone or computer'),
                    trailing: PhosphorAssetIcon.fromMaterialIcon(Icons.chevron_right),
                    onTap: install.install),
              ListTile(
                  leading: PhosphorAssetIcon.fromMaterialIcon(Icons.palette_outlined),
                  title: const Text('Appearance'),
                  subtitle: Text(
                      '${s.dynamicTheme ? 'Artwork ambience · ' : ''}${s.theme.name[0].toUpperCase()}${s.theme.name.substring(1)} theme'),
                  trailing: PhosphorAssetIcon.fromMaterialIcon(Icons.chevron_right),
                  onTap: () => openSetting(context, AppearancePage(s: s), 'Appearance')),
              ListTile(
                  leading: PhosphorAssetIcon.fromMaterialIcon(Icons.play_circle_outline),
                  title: const Text('Playback preferences'),
                  subtitle: const Text('Quality, shuffle and repeat'),
                  trailing: PhosphorAssetIcon.fromMaterialIcon(Icons.chevron_right),
                  onTap: () => openSetting(context, PlaybackPreferences(s: s), 'Playback preferences')),
              if (s.providers.providers.isNotEmpty)
                ListTile(
                    leading: const PhosphorAssetIcon(name: 'cloud-check'),
                    title: const Text('Music sources'),
                    subtitle: const Text('Where songs play from, and backups when one fails'),
                    trailing: PhosphorAssetIcon.fromMaterialIcon(Icons.chevron_right),
                    onTap: () => openSetting(context, SourcesPage(s: s), 'Music sources')),
              if (Features.current.showsEqualizer)
                ListTile(
                  leading: PhosphorAssetIcon.fromMaterialIcon(Icons.tune),
                  title: const Text('Equalizer'),
                  subtitle: Text(s.eq ? s.preset : 'Off'),
                  trailing: PhosphorAssetIcon.fromMaterialIcon(Icons.chevron_right),
                  onTap: () => openScreen(context, EqualizerPage(s: s))),
              ListTile(
                  leading: PhosphorAssetIcon.fromMaterialIcon(Icons.speaker_outlined),
                  title: const Text('Audio output'),
                  subtitle: Text(s.device),
                  trailing: PhosphorAssetIcon.fromMaterialIcon(Icons.chevron_right),
                  onTap: () => openSetting(context, DevicesPage(s: s), 'Audio output')),
            ]);
            final showsDownloads = Features.current.showsDownloads;
            final connectionTitle =
                showsDownloads ? 'Downloads & connection' : 'Connection';
            final connection = _FlatSettingsSection(
                title: connectionTitle,
                children: [
                  if (showsDownloads) ...[
                  _SettingSwitch(
                      secondary: PhosphorAssetIcon.fromMaterialIcon(Icons.cloud_off_outlined),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Offline mode'),
                      subtitle: const Text('Browse downloaded music only'),
                      value: s.offline,
                      onChanged: s.setOffline),
                  _SettingSwitch(
                      secondary: PhosphorAssetIcon.fromMaterialIcon(Icons.wifi_outlined),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Wi-Fi downloads only'),
                      value: s.wifiOnly,
                      onChanged: s.setWifiOnly),
                  if (Features.current.has(Feature.originalDownloads))
                    _SettingSwitch(
                        secondary: PhosphorAssetIcon.fromMaterialIcon(
                            Icons.audio_file_outlined),
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Convert downloads to MP3'),
                        subtitle: Text(s.downloads.state.format ==
                                DownloadFormat.mp3
                            ? 'MP3 at 320 kbps, plays everywhere'
                            : 'Off: keep the original Opus or AAC stream, no quality loss'),
                        value: s.downloads.state.format == DownloadFormat.mp3,
                        onChanged: (value) => s.downloads.setFormat(value
                            ? DownloadFormat.mp3
                            : DownloadFormat.original)),
                  if (Features.current.has(Feature.downloadFolder))
                    ListTile(
                        leading: const PhosphorAssetIcon(name: 'folder-simple'),
                        title: const Text('Download folder'),
                        subtitle: Text(
                            s.downloads.state.saveFolder ?? 'Default folder',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis),
                        trailing: s.downloads.state.folder == null
                            ? PhosphorAssetIcon.fromMaterialIcon(
                                Icons.chevron_right)
                            : TextButton(
                                onPressed: s.downloads.resetFolder,
                                child: const Text('Use default')),
                        onTap: s.downloads.chooseFolder),
                  ListTile(
                      leading: PhosphorAssetIcon.fromMaterialIcon(Icons.download_outlined),
                      title: const Text('Downloads'),
                      subtitle: Text(
                          '${s.downloaded.length} saved · ${s.downloading.length} in progress'),
                      trailing: PhosphorAssetIcon.fromMaterialIcon(Icons.chevron_right),
                      onTap: () => openScreen(
                          context,
                          CollectionPage(
                              s: s,
                              title: 'Downloads',
                              items: const [],
                              kind: 'Downloads'))),
                  ListTile(
                      leading: PhosphorAssetIcon.fromMaterialIcon(Icons.offline_pin_outlined),
                      title: const Text('Offline library'),
                      trailing: PhosphorAssetIcon.fromMaterialIcon(Icons.chevron_right),
                      onTap: () => openScreen(
                          context,
                          CollectionPage(
                              s: s,
                              title: 'Offline library',
                              items: const [],
                              kind: 'Offline library'))),
                  ],
                  ListTile(
                      leading: PhosphorAssetIcon.fromMaterialIcon(Icons.info_outline),
                      title: const Text('System status'),
                      subtitle: const Text('Connection and audio support'),
                      trailing: PhosphorAssetIcon.fromMaterialIcon(Icons.chevron_right),
                      onTap: () => openSetting(context, StatusPage(s: s), 'System status')),
                ]);
            final makeItYours = _FlatSettingsSection(title: 'Make it yours', children: [
                        ListTile(
                            leading: PhosphorAssetIcon.fromMaterialIcon(Icons.auto_awesome_outlined),
                            title: const Text('Replay introduction'),
                            subtitle: const Text(
                                'See what ARIA can do and pick artists you love'),
                            trailing: PhosphorAssetIcon.fromMaterialIcon(Icons.chevron_right),
                            onTap: () {
                              s.replayIntro();
                              Navigator.of(context)
                                  .popUntil((route) => route.isFirst);
                            }),
                        ListTile(
                            leading: const PhosphorAssetIcon(name: 'sparkle'),
                            title: const Text('Your taste'),
                            subtitle: const Text(
                                'What ARIA learned, and how to steer it'),
                            trailing: PhosphorAssetIcon.fromMaterialIcon(
                                Icons.chevron_right),
                            onTap: () => openSetting(
                                context, TastePage(s: s), 'Your taste')),
                        ListTile(
                            leading: const PhosphorAssetIcon(name: 'eye-slash'),
                            title: const Text('Hidden music'),
                            subtitle: Text(() {
                              final count = s.library.state.hiddenTracks.length +
                                  s.library.state.hiddenArtists.length;
                              return count == 0
                                  ? 'Songs and artists you asked not to see'
                                  : '$count hidden';
                            }()),
                            trailing: PhosphorAssetIcon.fromMaterialIcon(
                                Icons.chevron_right),
                            onTap: () => openSetting(
                                context,
                                HiddenRecommendationsPage(s: s),
                                'Hidden music')),
                        if (s.hasWidgets)
                          ListTile(
                              leading: PhosphorAssetIcon.fromMaterialIcon(
                                  Icons.widgets_outlined),
                              title: const Text('Home screen widgets'),
                              subtitle: const Text(
                                  'Control playback and start music from your home screen'),
                              trailing: PhosphorAssetIcon.fromMaterialIcon(
                                  Icons.chevron_right),
                              onTap: () =>
                                  openSetting(context, WidgetsPage(s: s), 'Home screen widgets')),
                        if (s.updates != null)
                          ListTile(
                              leading: const PhosphorAssetIcon(name: 'download-simple'),
                              title: const Text('About & updates'),
                              subtitle: const Text(
                                  'Version, check for updates and install them'),
                              trailing: PhosphorAssetIcon.fromMaterialIcon(
                                  Icons.chevron_right),
                              onTap: () => openSetting(
                                  context, UpdatesPage(s: s), 'About & updates')),
                        ListTile(
                            leading: PhosphorAssetIcon.fromMaterialIcon(
                                Icons.backup_outlined),
                            title: const Text('Back up your library'),
                            subtitle: const Text(
                                'Copy likes, playlists and saved items, or restore them'),
                            trailing: PhosphorAssetIcon.fromMaterialIcon(
                                Icons.chevron_right),
                            onTap: () => openSetting(
                                context,
                                LibraryBackupPage(s: s),
                                'Library backup')),
                      ]);
            final desktopSection = Features.current.has(Feature.trayPlayback) ||
                    Features.current.has(Feature.desktopShell) ||
                    s.discordPresence != null
                ? DesktopSettingsSection(s: s)
                : null;
            final tileTheme = ListTileThemeData(
                contentPadding: EdgeInsets.symmetric(
                    vertical: _compact ? 0 : 4, horizontal: _compact ? 8 : 0),
                dense: _compact,
                minTileHeight: _compact ? 48 : null,
                horizontalTitleGap: _compact ? 12 : null,
                shape: _compact
                    ? RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6))
                    : null,
                iconColor: Theme.of(context).colorScheme.onSurfaceVariant,
                tileColor: Colors.transparent);
            // A wide window lists the groups on the left and shows one at a
            // time on the right.
            if (Features.current.has(Feature.desktopLayouts) &&
                box.maxWidth >= 900) {
              return ListTileTheme(
                  data: tileTheme,
                  child: _SettingsSplit(sections: [
                    (
                      title: 'Your experience',
                      icon: 'sliders-horizontal',
                      body: experience
                    ),
                    (
                      title: connectionTitle,
                      icon: showsDownloads ? 'download-simple' : 'cloud-check',
                      body: connection
                    ),
                    if (desktopSection != null)
                      (title: 'Desktop', icon: 'desktop', body: desktopSection),
                    (title: 'Make it yours', icon: 'sparkle', body: makeItYours),
                  ]));
            }
            return ListTileTheme(
                data: tileTheme,
                child: RevealScope(
                    child: ListView(
                    key: const PageStorageKey('settings-scroll'),
                    padding: pagePadding,
                    children: revealed([
                      if (box.maxWidth >= 900)
                        Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: experience),
                              const SizedBox(width: 40),
                              Expanded(child: connection),
                            ])
                      else ...[
                        experience,
                        const SizedBox(height: 28),
                        connection
                      ],
                      if (desktopSection != null) ...[
                        const SizedBox(height: 28),
                        desktopSection,
                      ],
                      const SizedBox(height: 28),
                      makeItYours,
                      const SizedBox(height: 16),
                    ]))));
          })));
}

typedef _SettingsGroup = ({String title, String icon, Widget body});

/// Settings on a wide window: groups down the left, the chosen one on the
/// right. Pages the groups open still push on top as before.
class _SettingsSplit extends StatefulWidget {
  const _SettingsSplit({required this.sections});
  final List<_SettingsGroup> sections;
  @override
  State<_SettingsSplit> createState() => _SettingsSplitState();
}

class _SettingsSplitState extends State<_SettingsSplit> {
  int _selected = 0;
  Widget? _page;
  String _pageTitle = '';

  @override
  void initState() {
    super.initState();
    SettingsPaneController.open = (page, title) => setState(() {
          _page = page;
          _pageTitle = title;
        });
  }

  @override
  void dispose() {
    SettingsPaneController.open = null;
    super.dispose();
  }

  void _closePage() => setState(() => _page = null);

  Widget _groupList(BuildContext context, int index) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (!_compact) {
      return SizedBox(
          width: 260,
          child: ListView(
              key: const ValueKey('settings-groups'),
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
              children: [
                for (var i = 0; i < widget.sections.length; i++)
                  Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: ListTile(
                          key: ValueKey(
                              'settings-group-${widget.sections[i].title}'),
                          selected: i == index,
                          selectedTileColor:
                              scheme.primary.withValues(alpha: .12),
                          selectedColor: scheme.primary,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)),
                          leading:
                              PhosphorAssetIcon(name: widget.sections[i].icon),
                          title: Text(widget.sections[i].title),
                          onTap: () => setState(() => _selected = i))),
              ]));
    }
    return SizedBox(
        width: 220,
        child: ListView(
            key: const ValueKey('settings-groups'),
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 16),
            children: [
              for (var i = 0; i < widget.sections.length; i++)
                Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Material(
                        color: i == index
                            ? scheme.onSurface.withValues(alpha: .1)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(6),
                        child: InkWell(
                            key: ValueKey(
                                'settings-group-${widget.sections[i].title}'),
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => setState(() {
                                  _selected = i;
                                  _page = null;
                                }),
                            child: SizedBox(
                                height: 36,
                                child: Row(children: [
                                  const SizedBox(width: 10),
                                  PhosphorAssetIcon(
                                      name: widget.sections[i].icon,
                                      size: 20,
                                      color: i == index
                                          ? scheme.onSurface
                                          : scheme.onSurfaceVariant),
                                  const SizedBox(width: 10),
                                  Expanded(
                                      child: Text(widget.sections[i].title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                  fontWeight: i == index
                                                      ? FontWeight.w600
                                                      : FontWeight.w500))),
                                ]))))),
            ]));
  }

  @override
  Widget build(BuildContext context) {
    final index = min(_selected, widget.sections.length - 1);
    final page = _page;
    return PopScope(
        canPop: page == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _closePage();
        },
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _groupList(context, index),
          Expanded(
              child: page != null
                  ? SettingsPaneScope(
                      close: _closePage,
                      child: KeyedSubtree(key: ValueKey(_pageTitle), child: page))
                  : ListView(
                      key: PageStorageKey('settings-pane-$index'),
                      padding: const EdgeInsets.fromLTRB(16, 8, 24, 24),
                      children: [
                          ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 640),
                              child: widget.sections[index].body),
                        ])),
        ]));
  }
}

/// Adds the home screen widgets: Android asks the launcher to pin each one.
/// The page shows what each widget looks like, confirms when the launcher has
/// really placed one, and explains what to do when nothing happens.
class WidgetsPage extends StatefulWidget {
  const WidgetsPage({super.key, required this.s});
  final MusicSession s;
  @override
  State<WidgetsPage> createState() => _WidgetsPageState();
}

class _WidgetsPageState extends State<WidgetsPage> {
  static const _kinds = [
    (
      'nowPlaying',
      'Now playing',
      'Artwork, title and controls. Resizes from a small bar to a queue.'
    ),
    (
      'start',
      'Start listening',
      'One-tap starts from your Quick picks, mixes and playlists.'
    ),
  ];

  MusicSession get s => widget.s;
  WidgetPinning? get _pinning => s.widgetPinning;
  Map<String, int> _placed = const {};
  bool _supported = true;
  String _manufacturer = '';

  /// The widget a pin request is out for, until the launcher confirms it.
  String? _waiting;

  /// Set when a request got no answer: the launcher probably blocked it.
  bool _stuck = false;
  Timer? _timeout;
  StreamSubscription<String>? _pinned;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _pinned = _pinning?.pinned.listen(_onPinned);
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    _refresh();
    _pinning?.info().then((info) {
      if (mounted) {
        setState(() {
          _supported = info.supported;
          _manufacturer = info.manufacturer;
        });
      }
    });
  }

  @override
  void dispose() {
    _timeout?.cancel();
    _pinned?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final pinning = _pinning;
    if (pinning == null) return;
    final before = _placed;
    final placed = await pinning.placed();
    if (!mounted) return;
    setState(() => _placed = placed);
    // Some launchers place the widget but never fire the callback.
    final waiting = _waiting;
    if (waiting != null && (placed[waiting] ?? 0) > (before[waiting] ?? 0)) {
      _onPinned(waiting);
    }
  }

  void _onPinned(String kind) {
    if (!mounted) return;
    _timeout?.cancel();
    final title = _kinds.where((k) => k.$1 == kind).firstOrNull?.$2;
    setState(() {
      _waiting = null;
      _stuck = false;
    });
    unawaited(_refresh());
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text(title == null
              ? 'Widget added to your home screen'
              : '$title widget added to your home screen')));
  }

  Future<void> _add(String kind) async {
    final asked = await s.pinWidget(kind);
    if (!mounted) return;
    if (!asked) {
      setState(() {
        _waiting = null;
        _stuck = true;
      });
      return;
    }
    _timeout?.cancel();
    setState(() {
      _waiting = kind;
      _stuck = false;
    });
    // The launcher shows its own dialog; no answer after a while usually
    // means it dropped the request without a word.
    _timeout = Timer(const Duration(seconds: 8), () {
      if (mounted && _waiting == kind) setState(() => _stuck = true);
    });
  }

  bool get _xiaomi => const ['xiaomi', 'redmi', 'poco']
      .any((maker) => _manufacturer.contains(maker));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return DetailFrame(
        s: s,
        title: 'Home screen widgets',
        transport: false,
        narrow: true,
        railMark: 'settings',
        child: ListView(padding: pagePadding, children: [
          Text(
              'Add a widget and ARIA asks your launcher to place it. '
              'Confirm in the dialog that appears; you can move and resize '
              'it afterwards.',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 16),
          for (final (kind, title, detail) in _kinds) ...[
            _WidgetOption(
                key: ValueKey('widget-$kind'),
                s: s,
                kind: kind,
                title: title,
                detail: detail,
                placed: _placed[kind] ?? 0,
                waiting: _waiting == kind,
                onAdd: () => _add(kind),
                onConfigure: (_placed[kind] ?? 0) > 0 && _pinning != null
                    ? () => _pinning!.configure(kind)
                    : null),
            const SizedBox(height: 16),
          ],
          if (_stuck || !_supported)
            _WidgetHelp(
                supported: _supported,
                xiaomi: _xiaomi,
                onOpenPermissions:
                    _pinning == null ? null : _pinning!.openPermissions),
          if (!_stuck && _supported)
            Theme(
                data: theme.copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(bottom: 8),
                    title: const Text('Add a widget yourself'),
                    children: const [_ManualWidgetSteps()])),
        ]));
  }
}

class _WidgetOption extends StatelessWidget {
  const _WidgetOption(
      {super.key,
      required this.s,
      required this.kind,
      required this.title,
      required this.detail,
      required this.placed,
      required this.waiting,
      required this.onAdd,
      required this.onConfigure});
  final MusicSession s;
  final String kind, title, detail;
  final int placed;
  final bool waiting;
  final VoidCallback onAdd;
  final VoidCallback? onConfigure;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // Flat on the backdrop, like every other settings row (no card).
    return Material(
        type: MaterialType.transparency,
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                      child: kind == 'start'
                          ? const _StartWidgetPreview()
                          : _NowPlayingWidgetPreview(s: s)),
                  const SizedBox(height: 16),
                  Text(title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(detail,
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: scheme.onSurfaceVariant)),
                  if (placed > 0) ...[
                    const SizedBox(height: 8),
                    Row(children: [
                      PhosphorAssetIcon(
                          name: 'check-circle', size: 18, color: scheme.primary),
                      const SizedBox(width: 6),
                      Text(
                          placed == 1
                              ? 'On your home screen'
                              : 'On your home screen ($placed)',
                          key: ValueKey('widget-$kind-placed'),
                          style: theme.textTheme.labelLarge
                              ?.copyWith(color: scheme.primary)),
                    ]),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        FilledButton.tonalIcon(
                            onPressed: waiting ? null : onAdd,
                            icon: waiting
                                ? const SizedBox.square(
                                    dimension: 16,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2))
                                : PhosphorAssetIcon.fromMaterialIcon(Icons.add,
                                    size: 20),
                            label: Text(waiting
                                ? 'Confirm on your launcher'
                                : placed > 0
                                    ? 'Add another'
                                    : 'Add')),
                        if (onConfigure != null)
                          TextButton.icon(
                              onPressed: onConfigure,
                              icon: const PhosphorAssetIcon(
                                  name: 'sliders-horizontal', size: 20),
                              label: const Text('Widget settings')),
                      ]),
                ])));
  }
}

/// A drawing of the Now playing widget with the song that is playing.
class _NowPlayingWidgetPreview extends StatelessWidget {
  const _NowPlayingWidgetPreview({required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final song = s.hasCurrent ? s.current : null;
    Widget control(String name, {bool filled = false}) => Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: filled ? scheme.primary : Colors.transparent,
            shape: BoxShape.circle),
        child: PhosphorAssetIcon(
            name: name,
            size: 20,
            color: filled ? scheme.onPrimary : scheme.onSurface));
    return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
            color: scheme.surface, borderRadius: BorderRadius.circular(22)),
        child: Row(children: [
          ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox.square(
                  dimension: 52,
                  child: song == null
                      ? ColoredBox(
                          color: scheme.primaryContainer,
                          child: Center(
                              child: PhosphorAssetIcon(
                                  name: 'music-note',
                                  color: scheme.onPrimaryContainer)))
                      : Art(song: song, size: 52))),
          const SizedBox(width: 12),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                Text(song?.title ?? 'Nothing playing',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall),
                Text(song?.artist ?? 'ARIA',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant)),
              ])),
          control('skip-back'),
          control('play', filled: true),
          control('skip-forward'),
        ]));
  }
}

/// A drawing of the Start listening widget.
class _StartWidgetPreview extends StatelessWidget {
  const _StartWidgetPreview();
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tiles = [
      ('play', 'Resume', scheme.primaryContainer, scheme.onPrimaryContainer),
      ('shuffle', 'Your mix', scheme.secondaryContainer,
          scheme.onSecondaryContainer),
      ('heart', 'Liked', scheme.tertiaryContainer, scheme.onTertiaryContainer),
      ('music-notes', 'Playlists', scheme.surfaceContainerHighest,
          scheme.onSurface),
    ];
    return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
            color: scheme.surface, borderRadius: BorderRadius.circular(22)),
        child: Row(children: [
          for (final (icon, label, background, foreground) in tiles) ...[
            if (icon != 'play') const SizedBox(width: 8),
            Expanded(
                child: Container(
                    height: 64,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                        color: background,
                        borderRadius: BorderRadius.circular(14)),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          PhosphorAssetIcon(
                              name: icon, size: 18, color: foreground),
                          Text(label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(color: foreground)),
                        ]))),
          ],
        ]));
  }
}

class _WidgetHelp extends StatelessWidget {
  const _WidgetHelp(
      {required this.supported,
      required this.xiaomi,
      required this.onOpenPermissions});
  final bool supported, xiaomi;
  final Future<bool> Function()? onOpenPermissions;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
        key: const ValueKey('widget-help'),
        type: MaterialType.transparency,
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    PhosphorAssetIcon(name: 'info', color: scheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text(
                            supported
                                ? 'Nothing showed up?'
                                : 'Your launcher adds widgets itself',
                            style: theme.textTheme.titleMedium)),
                  ]),
                  const SizedBox(height: 8),
                  if (supported)
                    Text(
                        xiaomi
                            ? 'Xiaomi phones block apps from adding to the '
                                'home screen until you allow it. Open '
                                'permissions, turn on "Home screen shortcuts", '
                                'then try again.'
                            : 'Some launchers ignore requests from apps. '
                                'Check that ARIA may add home screen '
                                'shortcuts, or add the widget yourself.',
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: scheme.onSurfaceVariant)),
                  if (supported && onOpenPermissions != null) ...[
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
                        onPressed: onOpenPermissions,
                        icon: const PhosphorAssetIcon(
                            name: 'gear-six', size: 20),
                        label: const Text('Open permissions')),
                  ],
                  const SizedBox(height: 12),
                  const _ManualWidgetSteps(),
                ])));
  }
}

class _ManualWidgetSteps extends StatelessWidget {
  const _ManualWidgetSteps();
  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, step) in const [
        'Touch and hold an empty spot on your home screen.',
        'Tap Widgets.',
        'Find ARIA and drag a widget into place.',
      ].indexed)
        Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text('${i + 1}.  $step', style: style)),
    ]);
  }
}

/// Lists songs and artists hidden from recommendations so each can come back.
class HiddenRecommendationsPage extends StatelessWidget {
  const HiddenRecommendationsPage({super.key, required this.s});
  final MusicSession s;

  void _restoreArtist(BuildContext context, String key, String name) {
    s.unhideArtist(key);
    _showRestored(context, '$name can be recommended again',
        () => s.library.restoreHiddenArtist(key, name));
  }

  void _restoreTrack(BuildContext context, String id, String title) {
    s.unhideTrack(id);
    _showRestored(context, '$title can be recommended again',
        () => s.library.restoreHiddenTrack(id, title));
  }

  void _showRestored(BuildContext context, String message, VoidCallback undo) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text(message),
          action: SnackBarAction(label: 'Undo', onPressed: undo)));
  }

  Future<void> _restoreAll(BuildContext context) async {
    final library = s.library.state;
    final artists = Map<String, String>.from(library.hiddenArtists);
    final tracks = Map<String, String>.from(library.hiddenTracks);
    final ok = await showConfirmDialog(context,
        title: 'Restore everything?',
        message: '${_count(artists.length, 'artist')} and '
            '${_count(tracks.length, 'song')} can show up in Home, Explore '
            'and radio again.',
        icon: 'arrow-counter-clockwise',
        confirmLabel: 'Restore all');
    if (!ok || !context.mounted) return;
    for (final key in artists.keys) {
      s.unhideArtist(key);
    }
    for (final id in tracks.keys) {
      s.unhideTrack(id);
    }
    _showRestored(context, 'Everything can be recommended again', () {
      for (final entry in artists.entries) {
        s.library.restoreHiddenArtist(entry.key, entry.value);
      }
      for (final entry in tracks.entries) {
        s.library.restoreHiddenTrack(entry.key, entry.value);
      }
    });
  }

  static String _count(int n, String noun) => '$n $noun${n == 1 ? '' : 's'}';

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.library, SessionAspect.catalog],
      builder: (context) {
        final library = s.library.state;
        final artists = library.hiddenArtists.entries.toList()
          ..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));
        final tracks = library.hiddenTracks.entries.toList().reversed.toList();
        final scheme = Theme.of(context).colorScheme;
        Widget restore(VoidCallback onPressed, String name) => TextButton(
            onPressed: onPressed,
            child: Text('Restore', semanticsLabel: 'Restore $name'));
        final rows = <Widget>[
          Text(
              'You asked not to hear these. They stay out of Home, Explore '
              'and radio until you restore them.',
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 8),
          Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                  key: const ValueKey('hidden-restore-all'),
                  onPressed: () => _restoreAll(context),
                  icon: const PhosphorAssetIcon(
                      name: 'arrow-counter-clockwise', size: 20),
                  label: const Text('Restore all'))),
          if (artists.isNotEmpty) ...[
            const SizedBox(height: 8),
            SectionTitle('Artists (${artists.length})'),
            for (final entry in artists)
              ListTile(
                  key: ValueKey('hidden-artist-${entry.key}'),
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                      backgroundColor: scheme.secondaryContainer,
                      child: PhosphorAssetIcon(
                          name: 'user', color: scheme.onSecondaryContainer)),
                  title: Text(entry.value,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: const Text('Artist'),
                  trailing: restore(
                      () => _restoreArtist(context, entry.key, entry.value),
                      entry.value)),
          ],
          if (tracks.isNotEmpty) ...[
            const SizedBox(height: 16),
            SectionTitle('Songs (${tracks.length})'),
            for (final entry in tracks)
              Builder(builder: (context) {
                final song = s.catalog.lookup(entry.key);
                return ListTile(
                    key: ValueKey('hidden-track-${entry.key}'),
                    contentPadding: EdgeInsets.zero,
                    leading: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox.square(
                            dimension: 44,
                            child: song == null
                                ? ColoredBox(
                                    color: scheme.surfaceContainerHighest,
                                    child: Center(
                                        child: PhosphorAssetIcon(
                                            name: 'music-note',
                                            size: 20,
                                            color: scheme.onSurfaceVariant)))
                                : Art(song: song, size: 44))),
                    title: Text(entry.value,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(song?.artist ?? 'Song',
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: restore(
                        () => _restoreTrack(context, entry.key, entry.value),
                        entry.value));
              }),
          ],
        ];
        return DetailFrame(
            s: s,
            title: 'Hidden music',
            transport: false,
            narrow: true,
            railMark: 'settings',
            child: artists.isEmpty && tracks.isEmpty
                ? const Center(
                    child: EmptyView(
                        title: 'Nothing hidden',
                        message:
                            'Songs and artists you mark "Not interested" appear here so you can bring them back.',
                        illustration:
                            PhosphorAssetIcon(name: 'eye-slash', size: 36)))
                : ListView(padding: pagePadding, children: rows));
      });
}

class _FlatSettingsSection extends StatelessWidget {
  const _FlatSettingsSection({required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(
            header: true,
            child: Text(title,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700))),
        const SizedBox(height: 12),
        const Divider(height: 1),
        ...children,
      ]);
}

class AppearancePage extends StatelessWidget {
  const AppearancePage({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      builder: (context) => DetailFrame(
          s: s,
          title: 'Appearance',
          transport: false,
          narrow: true,
          railMark: 'settings',
          child: _compact
              ? ListView(padding: pagePadding, children: [
                  const SectionTitle('Theme'),
                  SettingsRow(
                      title: 'Appearance',
                      subtitle: 'System follows your device',
                      control: SegmentedTabs<ThemeMode>(
                          options: const [
                            (ThemeMode.system, 'System'),
                            (ThemeMode.light, 'Light'),
                            (ThemeMode.dark, 'Dark'),
                          ],
                          selected: s.theme,
                          onChanged: s.setTheme)),
                  SettingsRow(
                      title: 'Artwork ambience',
                      subtitle:
                          'Tint the player and album headers with the artwork',
                      control: CompactSwitch(
                          label: 'Artwork ambience',
                          value: s.dynamicTheme,
                          onChanged: s.setDynamicTheme)),
                ])
              : ListView(padding: pagePadding, children: [
            const SectionTitle('Theme'),
            for (final mode in ThemeMode.values)
              ListTile(
                  selected: s.theme == mode,
                  selectedColor: context.studio.foreground,
                  title: Text(mode == ThemeMode.system
                      ? 'System'
                      : mode == ThemeMode.light
                          ? 'Light'
                          : 'Dark'),
                  subtitle: Text(mode == ThemeMode.system
                      ? 'Follow your device appearance'
                      : mode == ThemeMode.light
                          ? 'Studio Ivory'
                          : 'Studio Obsidian'),
                  trailing: s.theme == mode
                      ? const PhosphorAssetIcon(name: 'check-circle')
                      : null,
                  onTap: () => s.setTheme(mode)),
            const SizedBox(height: Space.s24),
            const SectionTitle('Artwork'),
            SwitchListTile(
                title: const Text('Artwork ambience'),
                subtitle: const Text(
                    'Tint the player and album headers with the current artwork. Off keeps every screen monochrome.'),
                value: s.dynamicTheme,
                onChanged: s.setDynamicTheme),
            if (Features.current.has(Feature.tvInterface)) ...[
              const SizedBox(height: Space.s24),
              const SectionTitle('Interface'),
              for (final mode in InterfaceMode.values)
                ListTile(
                    key: ValueKey('interface-${mode.name}'),
                    selected: s.interfaceMode == mode,
                    selectedColor: context.studio.foreground,
                    title: Text(switch (mode) {
                      InterfaceMode.automatic => 'Automatic',
                      InterfaceMode.tv => 'TV',
                      InterfaceMode.phone => 'Phone',
                    }),
                    subtitle: Text(switch (mode) {
                      InterfaceMode.automatic =>
                        'TV layout on a TV, phone layout everywhere else',
                      InterfaceMode.tv =>
                        'Large layout for a remote, in landscape',
                      InterfaceMode.phone => 'Touch layout, even on a TV',
                    }),
                    trailing: s.interfaceMode == mode
                        ? const PhosphorAssetIcon(name: 'check-circle')
                        : null,
                    onTap: () => s.setInterfaceMode(mode)),
            ],
          ])));
}

class PlaybackPreferences extends StatelessWidget {
  const PlaybackPreferences({super.key, required this.s});
  final MusicSession s;
  Widget _compactPlayback(BuildContext context) {
    String name(StreamQuality mode) => switch (mode) {
          StreamQuality.auto => 'Auto',
          StreamQuality.high => 'High',
          StreamQuality.dataSaver => 'Data saver',
        };
    return ListView(padding: pagePadding, children: [
      if (Features.current.has(Feature.audioQuality)) ...[
        const SectionTitle('Streaming quality'),
        SettingsRow(
            title: 'Quality',
            subtitle: switch (s.streamQuality) {
              StreamQuality.auto =>
                'High quality, data saver on metered connections',
              StreamQuality.high =>
                'Best available stream, Opus when the engine supports it',
              StreamQuality.dataSaver => 'Lowest bitrate stream',
            },
            control: SelectButton(
                label: name(s.streamQuality),
                items: (_) => [
                      for (final mode in StreamQuality.values)
                        selectItem(name(mode),
                            selected: s.streamQuality == mode,
                            onTap: () => s.setStreamQuality(mode)),
                    ])),
        const SizedBox(height: 16),
      ] else
        SettingsRow(
            title: 'High quality audio',
            subtitle: s.quality
                ? 'Preferred quality: high'
                : 'Preferred quality: standard',
            control: CompactSwitch(
                label: 'High quality audio',
                value: s.quality,
                onChanged: s.setQuality)),
      const SectionTitle('Playback'),
      SettingsRow(
          title: 'Shuffle',
          control: CompactSwitch(
              label: 'Shuffle', value: s.shuffle, onChanged: s.setShuffle)),
      SettingsRow(
          title: 'Repeat track',
          control: CompactSwitch(
              label: 'Repeat track', value: s.repeat, onChanged: s.setRepeat)),
      SessionView(
          session: s,
          aspects: const [SessionAspect.queue],
          builder: (context) => SettingsRow(
              title: 'Autoplay similar music',
              subtitle: 'Keep playing similar songs when your queue ends',
              control: CompactSwitch(
                  label: 'Autoplay similar music',
                  value: s.playback.state.autoplay,
                  onChanged: s.setAutoplay))),
    ]);
  }

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      builder: (context) => DetailFrame(
          s: s,
          title: 'Playback preferences',
          transport: false,
          narrow: true,
          railMark: 'settings',
          child: _compact
              ? _compactPlayback(context)
              : ListView(padding: pagePadding, children: [
            if (Features.current.has(Feature.audioQuality)) ...[
              const SectionTitle('Streaming quality'),
              for (final mode in StreamQuality.values)
                ListTile(
                    title: Text(switch (mode) {
                      StreamQuality.auto => 'Auto',
                      StreamQuality.high => 'High',
                      StreamQuality.dataSaver => 'Data saver',
                    }),
                    subtitle: Text(switch (mode) {
                      StreamQuality.auto =>
                        'High quality, data saver on metered connections',
                      StreamQuality.high =>
                        'Best available stream, Opus when the engine supports it',
                      StreamQuality.dataSaver => 'Lowest bitrate stream',
                    }),
                    trailing: s.streamQuality == mode
                        ? PhosphorAssetIcon.fromMaterialIcon(Icons.check)
                        : null,
                    onTap: () => s.setStreamQuality(mode)),
              const SectionTitle('Playback'),
            ] else
              SwitchListTile(
                  title: const Text('High quality audio'),
                  subtitle: Text(s.quality
                      ? 'Preferred quality: high'
                      : 'Preferred quality: standard'),
                  value: s.quality,
                  onChanged: (v) {
                    s.setQuality(v);
                  }),
            SwitchListTile(
                title: const Text('Shuffle'),
                value: s.shuffle,
                onChanged: (v) {
                  s.setShuffle(v);
                }),
            SwitchListTile(
                title: const Text('Repeat track'),
                value: s.repeat,
                onChanged: (v) {
                  s.setRepeat(v);
                }),
            SessionView(
                session: s,
                aspects: const [SessionAspect.queue],
                builder: (context) => SwitchListTile(
                    title: const Text('Autoplay similar music'),
                    subtitle: const Text('Keep playing similar songs when your queue ends'),
                    value: s.playback.state.autoplay,
                    onChanged: s.setAutoplay)),
          ])));
}

class StatusPage extends StatelessWidget {
  const StatusPage({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) => DetailFrame(
      s: s,
      title: 'System status',
      transport: false,
      narrow: true,
      railMark: 'settings',
      child: ListView(padding: pagePadding, children: [
        ListTile(
            leading: PhosphorAssetIcon.fromMaterialIcon(Icons.wifi_off),
            title: const Text('No internet'),
            subtitle: const Text('View connection recovery'),
            onTap: () => openScreen(
                context, SystemStatePage(s: s, type: 'No internet'))),
        ListTile(
            leading: PhosphorAssetIcon.fromMaterialIcon(Icons.error_outline),
            title: const Text('Playback failed'),
            subtitle: const Text('View playback recovery'),
            onTap: () {
              s.failPlayback();
              openPlayer(context, s);
            }),
        if (Features.current.showsEqualizer)
          ListTile(
            leading: PhosphorAssetIcon.fromMaterialIcon(Icons.tune),
            title: const Text('Audio processing'),
            subtitle: const Text('View unsupported audio output'),
            onTap: () => openScreen(
                context, SystemStatePage(s: s, type: 'Feature unavailable')))
      ]));
}

class SystemStatePage extends StatelessWidget {
  const SystemStatePage({super.key, required this.s, required this.type});
  final MusicSession s;
  final String type;
  @override
  Widget build(BuildContext context) => DetailFrame(
      s: s,
      title: type == 'No internet' ? 'System status' : 'Audio processing',
      transport: false,
      narrow: true,
      railMark: 'settings',
      child: ListView(padding: pagePadding, children: [
        StatePanel(
            flat: true,
            title: type,
            message: type == 'No internet'
                ? 'Your saved library is still available. Connect to search and discover.'
                : 'This device cannot apply audio processing. Your equalizer preferences are saved for a supported output.',
            icon: type == 'No internet' ? Icons.wifi_off : Icons.tune,
            button: type == 'No internet' ? 'Retry' : 'Back',
            onPressed: () {
              if (type == 'No internet') {
                s.setOffline(false);
              }
              Navigator.pop(context);
            }),
        if (type == 'No internet' && Features.current.showsDownloads)
          TextButton(
              onPressed: () => openScreen(
                  context,
                  CollectionPage(
                      s: s,
                      title: 'Offline library',
                      items: const [],
                      kind: 'Offline library')),
              child: const Text('Open offline library'))
      ]));
}

class StatePanel extends StatelessWidget {
  const StatePanel(
      {super.key,
      required this.title,
      required this.message,
      required this.icon,
      required this.button,
      required this.onPressed,
      this.flat = false});
  final bool flat;
  final String title, message, button;
  final IconData icon;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final content = Padding(
        padding: const EdgeInsets.all(8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PhosphorAssetIcon.fromMaterialIcon(icon, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(height: 20),
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(message),
          const SizedBox(height: 16),
          FilledButton(onPressed: onPressed, child: Text(button))
        ]));
    return flat ? content : Surface(child: content);
  }
}

/// Saves the library to a file (or copies it as text) and merges a backup
/// back in after showing what it holds. Restoring never removes anything.
class LibraryBackupPage extends StatefulWidget {
  const LibraryBackupPage({super.key, required this.s});
  final MusicSession s;
  @override
  State<LibraryBackupPage> createState() => _LibraryBackupPageState();
}

class _LibraryBackupPageState extends State<LibraryBackupPage> {
  final _controller = TextEditingController();
  String _message = '';
  bool _busy = false;
  MusicSession get s => widget.s;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _say(String message) {
    if (mounted) setState(() => _message = message);
  }

  Future<void> _saveFile() async {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final name =
        'aria-backup-${now.year}-${two(now.month)}-${two(now.day)}.json';
    setState(() => _busy = true);
    try {
      if (await BackupFiles.save(name, s.exportLibrary())) {
        s.markBackedUp();
        _say('Backup saved as $name.');
      }
    } catch (_) {
      _say('Could not save the backup there. Try another place.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openFile() async {
    setState(() => _busy = true);
    String? text;
    try {
      text = await BackupFiles.open();
    } catch (_) {
      _say('Could not read that file.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (text != null && mounted) await _confirmRestore(text);
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: s.exportLibrary()));
    s.markBackedUp();
    _say('Backup copied. Paste it into a note or message to keep it.');
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null) setState(() => _controller.text = data!.text!);
  }

  Future<void> _confirmRestore(String text) async {
    final message = await confirmBackupRestore(context, s, text);
    if (message == null || !mounted) return;
    setState(() => _message = message);
    if (message.startsWith('Restored')) _controller.clear();
  }

  static String _formatDate(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final files = BackupFiles.available;
    final last = s.lastBackupAt;
    final hidden = s.library.state.hiddenTracks.length +
        s.library.state.hiddenArtists.length;
    Widget stat(String value, String label) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: theme.textTheme.titleLarge),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant)),
        ]));
    final pasteArea = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
                child: TextButton.icon(
                    onPressed: _copy,
                    icon: const PhosphorAssetIcon(name: 'copy', size: 20),
                    label: const Text('Copy backup'))),
          ]),
          const SizedBox(height: 8),
          TextField(
              controller: _controller,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                  labelText: 'Paste a backup here', alignLabelWithHint: true)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            TextButton(
                onPressed: _paste, child: const Text('Paste from clipboard')),
            FilledButton.tonal(
                onPressed: () => _confirmRestore(_controller.text),
                child: const Text('Restore')),
          ]),
        ]);
    return DetailFrame(
        s: s,
        title: 'Library backup',
        transport: false,
        narrow: true,
        railMark: 'settings',
        child: ListView(padding: pagePadding, children: [
          Text(
              'Your likes, playlists, saved albums and hidden items live on '
              'this device. Save a backup somewhere safe, like Google Drive, '
              'and restore it on a new install.',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 16),
          Material(
              type: MaterialType.transparency,
              child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          stat('${s.likes.length}', 'Liked'),
                          stat('${s.playlists.length}', 'Playlists'),
                          stat('${s.savedCollections.length}', 'Saved'),
                          stat('$hidden', 'Hidden'),
                        ]),
                        const SizedBox(height: 12),
                        Row(children: [
                          PhosphorAssetIcon(
                              name: last == null
                                  ? 'warning-circle'
                                  : 'check-circle',
                              size: 18,
                              color: last == null
                                  ? scheme.onSurfaceVariant
                                  : scheme.primary),
                          const SizedBox(width: 6),
                          Expanded(
                              child: Text(
                                  last == null
                                      ? 'Not backed up yet'
                                      : 'Last backed up ${_formatDate(last)}',
                                  key: const ValueKey('backup-last'),
                                  style: theme.textTheme.labelLarge)),
                        ]),
                      ]))),
          const SizedBox(height: 16),
          if (files) ...[
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(
                  key: const ValueKey('backup-save-file'),
                  onPressed: _busy ? null : _saveFile,
                  icon: const PhosphorAssetIcon(name: 'file-arrow-down', size: 20),
                  label: const Text('Save backup file')),
              FilledButton.tonalIcon(
                  key: const ValueKey('backup-open-file'),
                  onPressed: _busy ? null : _openFile,
                  icon: const PhosphorAssetIcon(name: 'file-arrow-up', size: 20),
                  label: const Text('Restore from file')),
            ]),
            const SizedBox(height: 8),
          ],
          // Always in the list, so the expander below keeps its state.
          Padding(
              padding: EdgeInsets.symmetric(vertical: _message.isEmpty ? 0 : 8),
              child: _message.isEmpty
                  ? const SizedBox.shrink()
                  : Text(_message, key: const ValueKey('backup-message'))),
          if (files)
            Theme(
                data: theme.copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                    key: const ValueKey('backup-text'),
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(bottom: 8),
                    title: const Text('Copy and paste instead'),
                    children: [pasteArea]))
          else
            pasteArea,
          const SizedBox(height: 8),
          if (s.hasWidgets)
          Text(
              'Android also backs up this library with your Google account '
              'when device backup is on.',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant)),
        ]));
  }
}

/// Shows what a backup holds, then merges it. Returns the message to show,
/// or null when the listener cancelled. Restoring never removes anything.
/// What a backup holds, for the restore confirmation: a quiet block of
/// counts with the date it was made.
class _BackupSummary extends StatelessWidget {
  const _BackupSummary({required this.made, required this.rows});
  final String? made;
  final List<(String, int)> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final studio = context.studio;
    final number = theme.textTheme.bodyMedium?.copyWith(
        color: studio.foreground,
        fontFeatures: StudioFonts.tabular);
    return DecoratedBox(
        decoration: BoxDecoration(
            color: studio.surface,
            borderRadius: BorderRadius.circular(Radii.control)),
        child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: Space.s16, vertical: Space.s12),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (made != null)
                    Padding(
                        padding: const EdgeInsets.only(bottom: Space.s8),
                        child: Text('Made $made',
                            style: theme.textTheme.bodySmall?.copyWith(
                                color: studio.foregroundSecondary))),
                  for (final (label, count) in rows)
                    Padding(
                        padding:
                            const EdgeInsets.symmetric(vertical: Space.s4),
                        child: Row(children: [
                          Expanded(
                              child: Text(label,
                                  style: theme.textTheme.bodyMedium
                                      ?.copyWith(color: studio.foreground))),
                          Text('$count', style: number),
                        ])),
                ])));
  }
}

Future<String?> confirmBackupRestore(
    BuildContext context, MusicSession s, String text) async {
  final preview = MusicSession.previewBackup(text.trim());
  if (preview == null) return 'That is not a ARIA backup.';
  final date = preview.exportedAt;
  final ok = await showConfirmDialog(context,
      title: 'Restore this backup?',
      icon: 'arrow-counter-clockwise',
      message: 'Anything new is added to your library. Nothing is removed or '
          'replaced.',
      content: _BackupSummary(
          made: date == null
              ? null
              : _LibraryBackupPageState._formatDate(date.toLocal()),
          rows: [
            ('Liked songs', preview.likes),
            ('Playlists', preview.playlists),
            ('Saved albums and artists', preview.saved),
            if (preview.hidden > 0) ('Hidden', preview.hidden),
          ]),
      confirmKey: const ValueKey('backup-confirm'),
      confirmLabel: 'Restore');
  if (!ok) return null;
  final result = s.importLibrary(text.trim());
  return result == null
      ? 'That is not a ARIA backup.'
      : result.isEmpty
          ? result.summary
          : 'Restored: ${result.summary}.';
}

/// [SwitchListTile] on the phone; a compact settings row with a small switch
/// on the desktop scale.
class _SettingSwitch extends StatelessWidget {
  const _SettingSwitch(
      {required this.title,
      this.subtitle,
      this.secondary,
      required this.value,
      required this.onChanged,
      this.contentPadding});
  final Text title;
  final Text? subtitle;
  final Widget? secondary;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context) {
    if (!_compact) {
      return SwitchListTile(
          secondary: secondary,
          contentPadding: contentPadding,
          title: title,
          subtitle: subtitle,
          value: value,
          onChanged: onChanged);
    }
    final label = title.data ?? '';
    return SettingsRow(
        title: label,
        subtitle: subtitle?.data,
        control:
            CompactSwitch(label: label, value: value, onChanged: onChanged));
  }
}
