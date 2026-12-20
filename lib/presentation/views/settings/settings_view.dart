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
      builder: (context) => Page(
          title: 'Settings',
          child: LayoutBuilder(builder: (context, box) {
            final experience =
                _FlatSettingsSection(title: 'Your experience', children: [
              ListTile(
                  leading: PhosphorAssetIcon.fromMaterialIcon(Icons.palette_outlined),
                  title: const Text('Appearance'),
                  subtitle: Text(
                      '${s.dynamicTheme ? 'Track colors · ' : ''}${s.theme.name[0].toUpperCase()}${s.theme.name.substring(1)} theme'),
                  trailing: PhosphorAssetIcon.fromMaterialIcon(Icons.chevron_right),
                  onTap: () => openScreen(context, AppearancePage(s: s))),
              ListTile(
                  leading: PhosphorAssetIcon.fromMaterialIcon(Icons.play_circle_outline),
                  title: const Text('Playback preferences'),
                  subtitle: const Text('Quality, shuffle and repeat'),
                  trailing: PhosphorAssetIcon.fromMaterialIcon(Icons.chevron_right),
                  onTap: () => openScreen(context, PlaybackPreferences(s: s))),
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
                  onTap: () => openScreen(context, DevicesPage(s: s))),
            ]);
            final connection = _FlatSettingsSection(
                title: 'Downloads & connection',
                children: [
                  SwitchListTile(
                      secondary: PhosphorAssetIcon.fromMaterialIcon(Icons.cloud_off_outlined),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Offline mode'),
                      subtitle: const Text('Browse downloaded music only'),
                      value: s.offline,
                      onChanged: s.setOffline),
                  SwitchListTile(
                      secondary: PhosphorAssetIcon.fromMaterialIcon(Icons.wifi_outlined),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Wi-Fi downloads only'),
                      value: s.wifiOnly,
                      onChanged: s.setWifiOnly),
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
                  ListTile(
                      leading: PhosphorAssetIcon.fromMaterialIcon(Icons.info_outline),
                      title: const Text('System status'),
                      subtitle: const Text('Connection and audio support'),
                      trailing: PhosphorAssetIcon.fromMaterialIcon(Icons.chevron_right),
                      onTap: () => openScreen(context, StatusPage(s: s))),
                ]);
            return ListTileTheme(
                data: ListTileThemeData(
                    contentPadding: const EdgeInsets.symmetric(vertical: 4),
                    iconColor: Theme.of(context).colorScheme.onSurfaceVariant,
                    tileColor: Colors.transparent),
                child: ListView(
                    key: const PageStorageKey('settings-scroll'),
                    padding: pagePadding,
                    children: [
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
                      const SizedBox(height: 28),
                      _FlatSettingsSection(title: 'Make it yours', children: [
                        ListTile(
                            leading: PhosphorAssetIcon.fromMaterialIcon(Icons.auto_awesome_outlined),
                            title: const Text('Replay introduction'),
                            subtitle: const Text(
                                'Revisit the introduction and choose a starting song'),
                            trailing: PhosphorAssetIcon.fromMaterialIcon(Icons.chevron_right),
                            onTap: () {
                              s.intro.replay();
                              Navigator.of(context)
                                  .popUntil((route) => route.isFirst);
                            }),
                        ListTile(
                            leading: PhosphorAssetIcon.fromMaterialIcon(
                                Icons.visibility_off_outlined),
                            title: const Text('Hidden from Home'),
                            subtitle: Text(() {
                              final count = s.library.state.hiddenTracks.length +
                                  s.library.state.hiddenArtists.length;
                              return count == 0
                                  ? 'Songs and artists you asked not to see'
                                  : '$count hidden';
                            }()),
                            trailing: PhosphorAssetIcon.fromMaterialIcon(
                                Icons.chevron_right),
                            onTap: () => openScreen(
                                context, HiddenRecommendationsPage(s: s))),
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
                                  openScreen(context, WidgetsPage(s: s))),
                        ListTile(
                            leading: PhosphorAssetIcon.fromMaterialIcon(
                                Icons.backup_outlined),
                            title: const Text('Back up your library'),
                            subtitle: const Text(
                                'Copy likes, playlists and saved items, or restore them'),
                            trailing: PhosphorAssetIcon.fromMaterialIcon(
                                Icons.chevron_right),
                            onTap: () => openScreen(
                                context, LibraryBackupPage(s: s))),
                      ]),
                      const SizedBox(height: 16),
                    ]));
          })));
}

/// Adds the home screen widgets: Android asks the launcher to pin each one.
class WidgetsPage extends StatelessWidget {
  const WidgetsPage({super.key, required this.s});
  final MusicSession s;

  Future<void> _add(BuildContext context, String widget) async {
    final messenger = ScaffoldMessenger.of(context);
    final added = await s.pinWidget(widget);
    if (added) return;
    messenger.showSnackBar(const SnackBar(
        content: Text(
            'Your launcher can not add it here. Long press the home screen and choose Widgets.')));
  }

  @override
  Widget build(BuildContext context) => DetailFrame(
      s: s,
      title: 'Home screen widgets',
      transport: false,
      child: ListView(padding: pagePadding, children: [
        for (final (key, title, detail) in const [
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
        ])
          ListTile(
              key: ValueKey('widget-$key'),
              contentPadding: EdgeInsets.zero,
              title: Text(title),
              subtitle: Text(detail),
              trailing: FilledButton.tonalIcon(
                  onPressed: () => _add(context, key),
                  icon: PhosphorAssetIcon.fromMaterialIcon(Icons.add),
                  label: const Text('Add')))
      ]));
}

/// Lists songs and artists hidden from Home so each can be restored.
class HiddenRecommendationsPage extends StatelessWidget {
  const HiddenRecommendationsPage({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.library],
      builder: (context) {
        final library = s.library.state;
        final rows = <Widget>[
          for (final entry in library.hiddenArtists.entries)
            ListTile(
                key: ValueKey('hidden-artist-${entry.key}'),
                contentPadding: EdgeInsets.zero,
                title: Text(entry.value),
                subtitle: const Text('Artist'),
                trailing: TextButton(
                    onPressed: () => s.unhideArtist(entry.key),
                    child: const Text('Restore'))),
          for (final entry in library.hiddenTracks.entries)
            ListTile(
                key: ValueKey('hidden-track-${entry.key}'),
                contentPadding: EdgeInsets.zero,
                title: Text(entry.value),
                subtitle: const Text('Song'),
                trailing: TextButton(
                    onPressed: () => s.unhideTrack(entry.key),
                    child: const Text('Restore'))),
        ];
        return Page(
            title: 'Hidden from Home',
            child: rows.isEmpty
                ? const EmptyView(
                    title: 'Nothing hidden',
                    message:
                        'Songs and artists you mark "Not interested" appear here so you can bring them back.',
                    illustration:
                        PhosphorAssetIcon(name: 'headphones', size: 36))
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
          child: ListView(padding: pagePadding, children: [
            const SectionTitle('Theme'),
            SwitchListTile(
                title: const Text('Dynamic track colors'),
                subtitle: const Text(
                    'Adapt Material 3 colors to the current track artwork'),
                value: s.dynamicTheme,
                onChanged: s.setDynamicTheme),
            for (final mode in ThemeMode.values)
              ListTile(
                  title: Text(mode == ThemeMode.system
                      ? 'System'
                      : mode == ThemeMode.light
                          ? 'Light'
                          : 'Dark'),
                  subtitle: mode == ThemeMode.system
                      ? const Text('Follow your device appearance')
                      : null,
                  trailing: s.theme == mode ? PhosphorAssetIcon.fromMaterialIcon(Icons.check) : null,
                  onTap: () => s.setTheme(mode))
          ])));
}

class PlaybackPreferences extends StatelessWidget {
  const PlaybackPreferences({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      builder: (context) => DetailFrame(
          s: s,
          title: 'Playback preferences',
          transport: false,
          child: ListView(padding: pagePadding, children: [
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
            SessionView(
                session: s,
                aspects: const [SessionAspect.equalizer],
                builder: (context) => SwitchListTile(
                    title: const Text('Normalize volume'),
                    subtitle:
                        const Text('Play every song at a similar loudness'),
                    value: s.equalizer.state.normalize,
                    onChanged: s.equalizer.setNormalize))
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
        if (type == 'No internet')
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

/// Export the library as text on the clipboard and merge a backup back in.
/// Plain text needs no file or share plugin and works on every platform.
class LibraryBackupPage extends StatefulWidget {
  const LibraryBackupPage({super.key, required this.s});
  final MusicSession s;
  @override
  State<LibraryBackupPage> createState() => _LibraryBackupPageState();
}

class _LibraryBackupPageState extends State<LibraryBackupPage> {
  final _controller = TextEditingController();
  String _message = '';
  MusicSession get s => widget.s;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: s.exportLibrary()));
    if (mounted) setState(() => _message = 'Backup copied. Paste it into a note or message to keep it.');
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null) setState(() => _controller.text = data!.text!);
  }

  void _restore() {
    final result = s.importLibrary(_controller.text.trim());
    setState(() => _message = result == null
        ? 'That is not a Stillwave backup.'
        : result.isEmpty
            ? result.summary
            : 'Restored: ${result.summary}.');
    if (result != null && !result.isEmpty) _controller.clear();
  }

  @override
  Widget build(BuildContext context) => DetailFrame(
      s: s,
      title: 'Library backup',
      section: true,
      child: ListView(padding: pagePadding, children: [
        Text('Your likes, playlists, saved albums and hidden items live on this device. Copy a backup to keep them safe, and paste it here to restore them on a new install. Restoring adds to your library; it never removes anything.',
            style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 16),
        Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
                onPressed: _copy,
                icon: PhosphorAssetIcon.fromMaterialIcon(Icons.copy_all_outlined),
                label: const Text('Copy backup'))),
        const SizedBox(height: 24),
        TextField(
            controller: _controller,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(labelText: 'Paste a backup here', alignLabelWithHint: true)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          TextButton(onPressed: _paste, child: const Text('Paste from clipboard')),
          FilledButton.tonal(onPressed: _restore, child: const Text('Restore')),
        ]),
        if (_message.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(_message, key: const ValueKey('backup-message')),
        ],
      ]));
}
