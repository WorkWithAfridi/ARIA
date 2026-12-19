part of '../../../app/app.dart';

class EqualizerPage extends StatelessWidget {
  const EqualizerPage({super.key, required this.s});
  final MusicSession s;
  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.equalizer],
      builder: (context) {
        final state = s.equalizer.state;
        final status = !s.repository.isOnline
            ? 'Local preview · settings are saved'
            : !s.supportsEqualizer
                ? 'Live EQ is unavailable on this platform. Your settings are saved.'
                : state.processingStatus ==
                        EqualizerProcessingStatus.unavailable
                    ? 'This audio output cannot apply EQ. Your settings are saved.'
                    : !state.enabled
                        ? 'Bypassed · original sound'
                        : state.processingStatus ==
                                EqualizerProcessingStatus.active
                            ? 'EQ is active on your audio output'
                            : 'Ready when playback starts';
        return DetailFrame(
            s: s,
            title: 'Equalizer',
            transport: false,
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: ListView(padding: pagePadding, children: [
                      SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Equalizer'),
                          subtitle: Text(status),
                          value: state.enabled,
                          onChanged: s.setEq),
                      const SizedBox(height: 20),
                      const SectionTitle('Preset'),
                      ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(s.preset),
                          subtitle: const Text(
                              'Choose a sound or save your own curve'),
                          trailing: PhosphorAssetIcon.fromMaterialIcon(Icons.expand_more),
                          onTap: () => openScreen(context, PresetsPage(s: s))),
                      const SizedBox(height: 16),
                      Semantics(
                          label:
                              'Saved band gains: ${state.bands.map((gain) => '${gain.toStringAsFixed(1)} decibels').join(', ')}',
                          child: ExcludeSemantics(
                              child: SizedBox(
                                  height: 88,
                                  child: CustomPaint(
                                      painter: _EqualizerCurvePainter(
                                          state.bands,
                                          Theme.of(context).colorScheme,
                                          state.enabled))))),
                      const SizedBox(height: 20),
                      const SectionTitle('Frequency bands'),
                      Text('Fine-tune your sound in 0.5 dB steps.',
                          style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 12),
                      for (var i = 0; i < 5; i++)
                        _EqualizerBandControl(s: s, index: i),
                      const SizedBox(height: 24),
                      const Divider(height: 1),
                      const SizedBox(height: 20),
                      const SectionTitle('Output level'),
                      Text('Preamp · ${state.preampDb.toStringAsFixed(1)} dB',
                          style: Theme.of(context).textTheme.bodyMedium),
                      Slider(
                          value: state.preampDb,
                          min: -12,
                          max: 0,
                          divisions: 24,
                          label: '${state.preampDb.toStringAsFixed(1)} dB',
                          semanticFormatterCallback: (value) =>
                              '${value.toStringAsFixed(1)} decibels preamp',
                          onChanged:
                              state.enabled ? s.equalizer.setPreamp : null),
                      SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Automatic headroom'),
                          subtitle: const Text(
                              'Lower the output level to leave room for frequency boosts'),
                          value: state.autoHeadroom,
                          onChanged: state.enabled
                              ? s.equalizer.setAutoHeadroom
                              : null),
                      Text(
                          'Calculated output trim: ${state.settings.effectivePreampDb.toStringAsFixed(1)} dB',
                          style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 24),
                      Wrap(spacing: 12, runSpacing: 8, children: [
                        FilledButton.tonalIcon(
                            onPressed: s.equalizer.reset,
                            icon: PhosphorAssetIcon.fromMaterialIcon(Icons.restart_alt),
                            label: const Text('Reset')),
                        TextButton.icon(
                            onPressed: () {
                              s.saveCustom();
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text('Custom preset saved')));
                            },
                            icon: PhosphorAssetIcon.fromMaterialIcon(Icons.bookmark_border),
                            label: const Text('Save preset')),
                        TextButton.icon(
                            onPressed: () => showDialog<void>(
                                context: context,
                                builder: (_) =>
                                    _SaveEqualizerPresetDialog(s: s)),
                            icon: PhosphorAssetIcon.fromMaterialIcon(Icons.add),
                            label: const Text('Save as…')),
                      ]),
                      const SizedBox(height: 24),
                    ]))));
      });
}

class _EqualizerBandControl extends StatelessWidget {
  const _EqualizerBandControl({required this.s, required this.index});
  final MusicSession s;
  final int index;
  @override
  Widget build(BuildContext context) {
    final gain = s.bands[index];
    final frequency = ['60 Hz', '230 Hz', '1 kHz', '4 kHz', '16 kHz'][index];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
            child:
                Text(frequency, style: Theme.of(context).textTheme.labelLarge)),
        Text('${gain > 0 ? '+' : ''}${gain.toStringAsFixed(1)} dB'),
      ]),
      Row(children: [
        IconButton(
            tooltip: 'Decrease $frequency',
            onPressed: s.eq && gain > -12
                ? () => s.adjustBand(index, gain - .5)
                : null,
            icon: PhosphorAssetIcon.fromMaterialIcon(Icons.remove)),
        Expanded(
            child: Slider(
                value: gain,
                min: -12,
                max: 12,
                divisions: 48,
                label: '${gain.toStringAsFixed(1)} dB',
                semanticFormatterCallback: (value) =>
                    '$frequency, ${value.toStringAsFixed(1)} decibels',
                onChanged:
                    s.eq ? (value) => s.adjustBand(index, value) : null)),
        IconButton(
            tooltip: 'Increase $frequency',
            onPressed:
                s.eq && gain < 12 ? () => s.adjustBand(index, gain + .5) : null,
            icon: PhosphorAssetIcon.fromMaterialIcon(Icons.add)),
      ]),
    ]);
  }
}

class _EqualizerCurvePainter extends CustomPainter {
  const _EqualizerCurvePainter(this.bands, this.scheme, this.enabled);
  final List<double> bands;
  final ColorScheme scheme;
  final bool enabled;
  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = scheme.outlineVariant.withValues(alpha: .55)
      ..strokeWidth = 1;
    for (final y in [0.0, size.height / 2, size.height]) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final points = [
      for (var i = 0; i < bands.length; i++)
        Offset(i * size.width / (bands.length - 1),
            (12 - bands[i]) / 24 * size.height)
    ];
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) path.lineTo(point.dx, point.dy);
    final color = enabled ? scheme.primary : scheme.outline;
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke);
    for (final point in points)
      canvas.drawCircle(point, 3, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _EqualizerCurvePainter old) =>
      !listEquals(bands, old.bands) ||
      scheme != old.scheme ||
      enabled != old.enabled;
}

class _SaveEqualizerPresetDialog extends StatefulWidget {
  const _SaveEqualizerPresetDialog({required this.s});
  final MusicSession s;
  @override
  State<_SaveEqualizerPresetDialog> createState() =>
      _SaveEqualizerPresetDialogState();
}

class _SaveEqualizerPresetDialogState
    extends State<_SaveEqualizerPresetDialog> {
  final _name = TextEditingController();
  String? _error;
  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: const Text('Save band preset'),
          content: TextField(
              controller: _name,
              autofocus: true,
              maxLength: 40,
              decoration:
                  InputDecoration(labelText: 'Preset name', errorText: _error),
              onChanged: (_) => setState(() => _error = null)),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () {
                  final error = widget.s.equalizer.savePreset(_name.text);
                  if (error != null) {
                    setState(() => _error = error);
                    return;
                  }
                  Navigator.pop(context);
                },
                child: const Text('Save'))
          ]);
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
          child: ListView(padding: pagePadding, children: [
            const SectionTitle('Built-in sounds'),
            for (final name in [...EqualizerViewModel.presets.keys, 'Custom'])
              ListTile(
                  title: Text(name),
                  trailing: s.preset == name ? PhosphorAssetIcon.fromMaterialIcon(Icons.check) : null,
                  onTap: () {
                    s.selectPreset(name);
                    Navigator.pop(context);
                  }),
            if (s.equalizer.state.savedPresets.isNotEmpty) ...[
              const SizedBox(height: 20),
              const SectionTitle('Your presets'),
              for (final name in s.equalizer.state.savedPresets.keys)
                ListTile(
                    title: Text(name,
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    onTap: () {
                      s.selectPreset(name);
                      Navigator.pop(context);
                    },
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (s.preset == name) PhosphorAssetIcon.fromMaterialIcon(Icons.check),
                      IconButton(
                          tooltip: 'Delete preset $name',
                          icon: PhosphorAssetIcon.fromMaterialIcon(Icons.delete_outline),
                          onPressed: () async {
                            final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (dialog) => AlertDialog(
                                        title: Text('Delete "$name"?'),
                                        actions: [
                                          TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(dialog, false),
                                              child: const Text('Cancel')),
                                          FilledButton(
                                              onPressed: () =>
                                                  Navigator.pop(dialog, true),
                                              child: const Text('Delete'))
                                        ]));
                            if (confirmed == true)
                              s.equalizer.deletePreset(name);
                          }),
                    ])),
            ],
          ])));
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
                  leading: PhosphorAssetIcon.fromMaterialIcon(d == 'This device'
                      ? Icons.phone_android
                      : d == 'Bluetooth headphones'
                          ? Icons.headphones
                          : Icons.speaker_outlined),
                  title: Text(d),
                  trailing: s.device == d ? PhosphorAssetIcon.fromMaterialIcon(Icons.check) : null,
                  onTap: () => s.selectDevice(d)),
            const SizedBox(height: 20),
            Text(
                'Audio output is simulated for this local listening experience.',
                style: Theme.of(context).textTheme.bodySmall)
          ])));
}
