part of '../../../app/app.dart';

class EqualizerPage extends StatelessWidget {
  const EqualizerPage({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.equalizer],
      builder: (context) => DetailFrame(
          s: s,
          title: 'Equalizer',
          transport: false,
          child: Center(
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: ListView(padding: pagePadding, children: [
                    if (!s.supportsEqualizer)
                      const Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: Text(
                              'Equalizer settings are saved for Android playback. This platform does not support live audio processing.')),
                    Surface(
                        child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Equalizer'),
                            value: s.eq,
                            onChanged: (v) {
                              s.setEq(v);
                            })),
                    const SizedBox(height: 16),
                    const SectionTitle('Preset'),
                    Surface(
                        child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(s.preset),
                            trailing: const Icon(Icons.keyboard_arrow_down),
                            onTap: () =>
                                openScreen(context, PresetsPage(s: s)))),
                    const SizedBox(height: 16),
                    const SectionTitle('Frequency bands'),
                    Surface(
                        child: SizedBox(
                            height: 184 +
                                max(
                                        0,
                                        MediaQuery.textScalerOf(context)
                                                    .scale(16) /
                                                16 -
                                            1) *
                                    180,
                            child: Row(
                                children: List.generate(
                                    5,
                                    (i) => Expanded(
                                            child: Column(children: [
                                          Text('+12',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall),
                                          Expanded(
                                              child: RotatedBox(
                                                  quarterTurns: 3,
                                                  child: SliderTheme(
                                                      data: SliderTheme.of(
                                                              context)
                                                          .copyWith(
                                                        activeTrackColor:
                                                            Theme.of(context)
                                                                .colorScheme
                                                                .outline,
                                                        inactiveTrackColor:
                                                            Theme.of(context)
                                                                .colorScheme
                                                                .outline,
                                                      ),
                                                      child: Slider(
                                                          semanticFormatterCallback:
                                                              (v) =>
                                                                  '${v.round()} decibels',
                                                          label:
                                                              '${s.bands[i].round()} dB',
                                                          value: s.bands[i],
                                                          min: -12,
                                                          max: 12,
                                                          divisions: 24,
                                                          onChanged: s.eq
                                                              ? (v) =>
                                                                  s.adjustBand(
                                                                      i, v)
                                                              : null)))),
                                          Text([
                                            '60',
                                            '230',
                                            '1k',
                                            '4k',
                                            '16k'
                                          ][i]),
                                          Text('${s.bands[i].round()} dB',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall)
                                        ])))))),
                    const SizedBox(height: 16),
                    Wrap(spacing: 12, runSpacing: 12, children: [
                      FilledButton.tonal(
                          onPressed: () => s.selectPreset('Flat'),
                          child: const Text('Reset')),
                      FilledButton(
                          onPressed: () {
                            s.saveCustom();
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('Custom preset saved')));
                          },
                          child: const Text('Save preset'))
                    ])
                  ])))));
}

class Surface extends StatelessWidget {
  const Surface({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: const EdgeInsets.all(8), child: child));
}

class PresetsPage extends StatelessWidget {
  const PresetsPage({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.equalizer],
      builder: (context) => DetailFrame(
          s: s,
          title: 'Equalizer presets',
          transport: false,
          child: ListView(
              padding: pagePadding,
              children: [...EqualizerViewModel.presets.keys, 'Custom']
                  .map((name) => ListTile(
                      title: Text(name),
                      trailing:
                          s.preset == name ? const Icon(Icons.check) : null,
                      onTap: () {
                        s.selectPreset(name);
                        Navigator.pop(context);
                      }))
                  .toList())));
}

class DevicesPage extends StatelessWidget {
  const DevicesPage({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.track],
      builder: (context) => DetailFrame(
          s: s,
          title: 'Audio output',
          transport: false,
          child: ListView(padding: pagePadding, children: [
            const SectionTitle('Available devices'),
            if (s.repository.isOnline)
              const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text(
                      'Audio follows your system output. Connect headphones or choose a speaker in the system media controls.')),
            for (final d in [
              'This device',
              if (!s.repository.isOnline) ...[
                'Bluetooth headphones',
                'Living room speaker'
              ]
            ])
              ListTile(
                  leading: Icon(d == 'This device'
                      ? Icons.phone_android
                      : d == 'Bluetooth headphones'
                          ? Icons.headphones
                          : Icons.speaker_outlined),
                  title: Text(d),
                  trailing: s.device == d ? const Icon(Icons.check) : null,
                  onTap: () => s.selectDevice(d)),
            const SizedBox(height: 20),
            Text(
                'Audio output is simulated for this local listening experience.',
                style: Theme.of(context).textTheme.bodySmall)
          ])));
}
