part of 'main.dart';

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
          title: 'Settings',
          child: ListView(padding: pagePadding, children: [
            const SectionTitle('Your experience'),
            ListTile(
                title: const Text('Appearance'),
                subtitle: Text(
                    '${s.theme.name[0].toUpperCase()}${s.theme.name.substring(1)} theme'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openScreen(context, AppearancePage(s: s))),
            ListTile(
                title: const Text('Playback preferences'),
                subtitle: const Text('Quality, shuffle and repeat'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openScreen(context, PlaybackPreferences(s: s))),
            ListTile(
                title: const Text('Equalizer'),
                subtitle: Text(s.eq ? s.preset : 'Off'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openScreen(context, EqualizerPage(s: s))),
            ListTile(
                title: const Text('Audio output'),
                subtitle: Text(s.device),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openScreen(context, DevicesPage(s: s))),
            const SizedBox(height: 24),
            const SectionTitle('Downloads & connection'),
            SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                title: const Text('Offline mode'),
                subtitle:
                    const Text('Only show downloaded music in Home and Search'),
                value: s.offline,
                onChanged: (v) {
                  s.setOffline(v);
                }),
            SwitchListTile(
                title: const Text('Download on Wi-Fi only'),
                value: s.wifiOnly,
                onChanged: (v) {
                  s.setWifiOnly(v);
                }),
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
            const SizedBox(height: 24),
            ListTile(
                title: const Text('System status'),
                subtitle: const Text(
                    'Connection, playback recovery and audio support'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openScreen(context, StatusPage(s: s)))
          ])));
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

class EntryPage extends StatefulWidget {
  const EntryPage({super.key, required this.s});
  final MusicSession s;
  @override
  State<EntryPage> createState() => _EntryPageState();
}

class _EntryPageState extends State<EntryPage> {
  @override
  void initState() {
    super.initState();
    widget.s.intro.initialize(widget.s.ready);
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<IntroCubit, IntroState>(
      bloc: widget.s.intro,
      builder: (context, state) {
        if (state.complete) return Shell(state: widget.s);
        return Scaffold(
            body: SafeArea(
                child: Center(
                    child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          const Brand(),
                          const SizedBox(height: 24),
                          if (state.loading)
                            const CircularProgressIndicator()
                          else ...[
                            Text('Find your quiet rhythm.',
                                style: Theme.of(context).textTheme.titleLarge),
                            const SizedBox(height: 16),
                            const Text(
                                'A little space for the music you love.'),
                            const SizedBox(height: 24),
                            FilledButton(
                                onPressed: widget.s.intro.finish,
                                child: const Text('Start listening'))
                          ]
                        ])))));
      });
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
