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
                      ]),
                      const SizedBox(height: 16),
                    ]));
          })));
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
                })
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
