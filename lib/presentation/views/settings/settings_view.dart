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
        SessionAspect.equalizer
      ],
      builder: (context) => Page(
          s: s,
          title: 'Settings',
          child: LayoutBuilder(builder: (context, box) {
            final experience =
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SectionTitle('Your experience'),
              Surface(
                  child: Column(children: [
                ListTile(
                    title: const Text('Appearance'),
                    subtitle: Text(
                        '${s.dynamicTheme ? 'Track colors · ' : ''}${s.theme.name[0].toUpperCase()}${s.theme.name.substring(1)} theme'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => openScreen(context, AppearancePage(s: s))),
                ListTile(
                    title: const Text('Playback preferences'),
                    subtitle: const Text('Quality, shuffle and repeat'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () =>
                        openScreen(context, PlaybackPreferences(s: s))),
                ListTile(
                    title: const Text('Equalizer'),
                    subtitle: Text(s.eq ? s.preset : 'Off'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => openScreen(context, EqualizerPage(s: s))),
                ListTile(
                    title: const Text('Audio output'),
                    subtitle: Text(s.device),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => openScreen(context, DevicesPage(s: s)))
              ]))
            ]);
            final connection =
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SectionTitle('Downloads & connection'),
              Surface(
                  child: Column(children: [
                SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    title: const Text('Offline mode'),
                    subtitle: const Text('Browse downloaded music only'),
                    value: s.offline,
                    onChanged: s.setOffline),
                SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    title: const Text('Wi-Fi downloads only'),
                    value: s.wifiOnly,
                    onChanged: s.setWifiOnly),
                ListTile(
                    title: const Text('Downloads'),
                    subtitle: Text(
                        '${s.downloaded.length} saved · ${s.downloading.length} in progress'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => openScreen(
                        context,
                        CollectionPage(
                            s: s,
                            title: 'Downloads',
                            items: const [],
                            kind: 'Downloads'))),
                ListTile(
                    title: const Text('Offline library'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => openScreen(
                        context,
                        CollectionPage(
                            s: s,
                            title: 'Offline library',
                            items: const [],
                            kind: 'Offline library'))),
                ListTile(
                    title: const Text('System status'),
                    subtitle: const Text('Connection and audio support'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => openScreen(context, StatusPage(s: s)))
              ]))
            ]);
            return ListView(
                key: const PageStorageKey('settings-scroll'),
                padding: pagePadding,
                children: [
                  if (box.maxWidth >= 780)
                    Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: experience),
                          const SizedBox(width: 16),
                          Expanded(child: connection)
                        ])
                  else ...[experience, const SizedBox(height: 16), connection],
                  const SizedBox(height: 8),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                          onPressed: () {
                            s.intro.replay();
                            Navigator.of(context).popUntil((r) => r.isFirst);
                          },
                          icon:
                              const Icon(Icons.auto_awesome_outlined, size: 18),
                          label: const Text('Replay introduction')))
                ]);
          })));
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
                  trailing: s.theme == mode ? const Icon(Icons.check) : null,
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
            leading: const Icon(Icons.wifi_off),
            title: const Text('No internet'),
            subtitle: const Text('View connection recovery'),
            onTap: () => openScreen(
                context, SystemStatePage(s: s, type: 'No internet'))),
        ListTile(
            leading: const Icon(Icons.error_outline),
            title: const Text('Playback failed'),
            subtitle: const Text('View playback recovery'),
            onTap: () {
              s.failPlayback();
              openPlayer(context, s);
            }),
        ListTile(
            leading: const Icon(Icons.tune),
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
      required this.onPressed});
  final String title, message, button;
  final IconData icon;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => Surface(
      child: Padding(
          padding: const EdgeInsets.all(8),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: Theme.of(context).colorScheme.onSurfaceVariant),
            const SizedBox(height: 20),
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(message),
            const SizedBox(height: 16),
            FilledButton(onPressed: onPressed, child: Text(button))
          ])));
}
