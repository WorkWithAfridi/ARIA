part of '../../../app/app.dart';

class EqualizerPage extends StatefulWidget {
  const EqualizerPage({super.key, required this.s});
  final MusicSession s;

  @override
  State<EqualizerPage> createState() => _EqualizerPageState();
}

/// Ten bands shown as five pairs in the simple view.
const _bandPairs = <(int, String)>[
  (0, '31–62 Hz'),
  (2, '125–250 Hz'),
  (4, '500 Hz–1 kHz'),
  (6, '2–4 kHz'),
  (8, '8–16 kHz'),
];

String _frequencyLabel(double hz) => hz >= 1000
    ? '${(hz / 1000).toStringAsFixed(hz % 1000 == 0 ? 0 : 1)} kHz'
    : '${hz.toStringAsFixed(0)} Hz';

class _EqualizerPageState extends State<EqualizerPage> {
  bool _detailed = false;
  late final EqSpectrumFeed _spectrum = EqSpectrumFeed(s);

  MusicSession get s => widget.s;

  /// The parametric editor, tone and stereo controls (docs/AUDIO.md).
  bool get _rich => Features.current.has(Feature.parametricEq);

  @override
  void dispose() {
    // Never leave the sound bypassed if the page closes mid-compare.
    s.equalizer.setComparing(false);
    _spectrum.dispose();
    super.dispose();
  }

  String _status(EqualizerState state) => !s.repository.isOnline
      ? 'Local preview · settings are saved'
      : !s.supportsEqualizer
          ? 'Live EQ is unavailable on this platform. Your settings are saved.'
          : state.processingStatus == EqualizerProcessingStatus.unavailable
              ? 'This audio output cannot apply EQ. Your settings are saved.'
              : !state.enabled
                  ? 'Bypassed · original sound'
                  : state.processingStatus == EqualizerProcessingStatus.active
                      ? Features.current.has(Feature.dspEngine)
                          ? 'EQ is active · ARIA DSP with limiter'
                          : 'EQ is active on your audio output'
                      : 'Ready when playback starts';

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.equalizer],
      builder: (context) {
        final state = s.equalizer.state;
        final theme = Theme.of(context);
        final names = [
          ...EqualizerViewModel.presets.keys,
          ...state.savedPresets.keys,
          if (_rich) ...state.savedCurves.keys,
          if (state.preset == 'Custom') 'Custom',
        ];
        if (_compact) {
          return DetailFrame(
              s: s,
              title: 'Equalizer',
              transport: false,
              railMark: 'equalizer',
              showTitle: false,
              child: EqualizerDesktop(
                  s: s,
                  state: state,
                  spectrum: _spectrum,
                  status: _status(state),
                  detailed: _detailed,
                  rich: _rich,
                  onMode: (mode, detailed) {
                    setState(() => _detailed = detailed);
                    s.equalizer.setMode(mode);
                  }));
        }
        return DetailFrame(
            s: s,
            title: 'Equalizer',
            edgeToEdge: true,
            railMark: 'equalizer',
            transport: false,
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: GutterScope(child: ListView(padding: pageListPadding, children: guttered([
                      SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Equalizer'),
                          subtitle: Text(_status(state)),
                          value: state.enabled,
                          onChanged: s.setEq),
                      if (Features.current.has(Feature.audioQuality))
                        SessionView(
                            session: s,
                            aspects: const [SessionAspect.track],
                            builder: (context) {
                              final source = s.playback.activeSource;
                              final info = source == null
                                  ? ''
                                  : describeStream(source);
                              if (info.isEmpty) return const SizedBox.shrink();
                              return Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text('Now streaming: $info',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant)));
                            }),
                      const SizedBox(height: 12),
                      if (_rich)
                        EqCurveView(s: s, state: state, spectrum: _spectrum)
                      else
                        _ResponseCurve(state: state),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(
                            child: Text(
                                state.comparing
                                    ? 'Playing the original sound'
                                    : 'Hold to hear the original and compare',
                                style: theme.textTheme.bodySmall)),
                        Listener(
                            onPointerDown: (_) =>
                                s.equalizer.setComparing(true),
                            onPointerUp: (_) =>
                                s.equalizer.setComparing(false),
                            onPointerCancel: (_) =>
                                s.equalizer.setComparing(false),
                            child: Focus(
                                // Holding Space or Enter compares, like a
                                // held click or touch.
                                canRequestFocus: false,
                                skipTraversal: true,
                                onKeyEvent: (node, event) {
                                  if (!Features.current
                                          .has(Feature.desktopInput) ||
                                      !state.enabled ||
                                      (event.logicalKey !=
                                              LogicalKeyboardKey.space &&
                                          event.logicalKey !=
                                              LogicalKeyboardKey.enter)) {
                                    return KeyEventResult.ignored;
                                  }
                                  if (event is KeyDownEvent) {
                                    s.equalizer.setComparing(true);
                                  } else if (event is KeyUpEvent) {
                                    s.equalizer.setComparing(false);
                                  }
                                  return KeyEventResult.handled;
                                },
                                child: FilledButton.tonalIcon(
                                    onPressed: state.enabled ? () {} : null,
                                    icon: PhosphorAssetIcon.fromMaterialIcon(
                                        Icons.graphic_eq),
                                    label: const Text('Compare')))),
                      ]),
                      const SizedBox(height: 20),
                      Row(children: [
                        const Expanded(child: SectionTitle('Preset')),
                        TextButton(
                            onPressed: () =>
                                openScreen(context, PresetsPage(s: s)),
                            child: const Text('Manage')),
                      ]),
                      ChipWrap(children: [
                        for (final name in names)
                          ChoiceChip(
                              label: Text(name),
                              selected: state.preset == name,
                              onSelected: state.enabled
                                  ? (_) => s.selectPreset(name)
                                  : null),
                      ]),
                      const SizedBox(height: 20),
                      const SectionTitle('Frequency bands'),
                      if (!_rich)
                        Wrap(spacing: 8, children: [
                        ChoiceChip(
                            label: const Text('Simple'),
                            selected: !_detailed,
                            onSelected: (_) =>
                                setState(() => _detailed = false)),
                        ChoiceChip(
                            label: const Text('Detailed'),
                            selected: _detailed,
                            onSelected: (_) =>
                                setState(() => _detailed = true)),
                      ])
                      else
                        EqModePicker(
                            state: state,
                            detailed: _detailed,
                            onChanged: (mode, detailed) {
                              setState(() => _detailed = detailed);
                              s.equalizer.setMode(mode);
                            }),
                      if (_rich && state.activeMode == EqMode.parametric) ...[
                        const SizedBox(height: 12),
                        EqParametricList(s: s, state: state),
                      ] else if (_rich &&
                          state.activeMode != EqMode.graphic) ...[
                        const SizedBox(height: 12),
                        EqDenseBands(s: s, state: state),
                      ] else ...[
                      const SizedBox(height: 8),
                      Text(
                          _detailed
                              ? 'Ten bands in 0.5 dB steps.'
                              : 'Five ranges; each moves two bands together.',
                          style: theme.textTheme.bodySmall),
                      const SizedBox(height: 12),
                      if (_detailed)
                        for (var i = 0; i < state.bands.length; i++)
                          _EqualizerBandControl(
                              label: _frequencyLabel(
                                  AudioEqualizerSettings.frequencies[i]),
                              gain: state.bands[i],
                              enabled: state.enabled,
                              onChanged: (value) => s.adjustBand(i, value))
                      else
                        for (final (start, label) in _bandPairs)
                          _EqualizerBandControl(
                              label: label,
                              gain: (state.bands[start] +
                                      state.bands[start + 1]) /
                                  2,
                              enabled: state.enabled,
                              onChanged: (value) => s.equalizer.shiftBands(
                                  start,
                                  2,
                                  value -
                                      (state.bands[start] +
                                              state.bands[start + 1]) /
                                          2)),
                      ],
                      if (_rich) ...[
                        const SizedBox(height: 24),
                        const Divider(height: 1),
                        const SizedBox(height: 20),
                        EqToneSection(s: s, state: state),
                      ],
                      if (_rich &&
                          Features.current.has(Feature.headphoneCorrection)) ...[
                        const SizedBox(height: 24),
                        const Divider(height: 1),
                        const SizedBox(height: 20),
                        EqCorrectionSection(s: s, state: state),
                      ],
                      const SizedBox(height: 24),
                      const Divider(height: 1),
                      const SizedBox(height: 20),
                      const SectionTitle('Output level'),
                      Text('Preamp · ${state.preampDb.toStringAsFixed(1)} dB',
                          style: theme.textTheme.bodyMedium),
                      Slider(
                          value: state.preampDb,
                          min: -12,
                          max: AudioEqualizerSettings.maxPreampDb,
                          divisions: 36,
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
                          'Calculated output trim: ${state.settings.effectivePreampDb.toStringAsFixed(1)} dB. A limiter keeps boosts from clipping.',
                          style: theme.textTheme.bodySmall),
                      SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Mono audio'),
                          subtitle: const Text(
                              'Play the same sound in both ears'),
                          value: state.mono,
                          onChanged: s.equalizer.setMono),
                      const SizedBox(height: 12),
                      const Divider(height: 1),
                      const SizedBox(height: 20),
                      const SectionTitle('Outputs'),
                      SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Remember a preset per output'),
                          subtitle: Text(state.output == null
                              ? 'Switches when you change speakers or headphones'
                              : 'Now playing through ${state.output!.label}'),
                          value: state.perOutput,
                          onChanged: s.equalizer.setPerOutput),
                      const SizedBox(height: 24),
                      Wrap(spacing: 12, runSpacing: 8, children: [
                        FilledButton.tonalIcon(
                            onPressed: s.equalizer.reset,
                            icon: PhosphorAssetIcon.fromMaterialIcon(
                                Icons.restart_alt),
                            label: const Text('Reset')),
                        TextButton.icon(
                            onPressed: () {
                              s.saveCustom();
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text('Custom preset saved')));
                            },
                            icon: PhosphorAssetIcon.fromMaterialIcon(
                                Icons.bookmark_border),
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
                    ]))))));
      });
}

/// The EQ curve with frequency labels. It is greyed out while bypassed or
/// comparing.
class _ResponseCurve extends StatelessWidget {
  const _ResponseCurve({required this.state});
  final EqualizerState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = state.enabled && !state.comparing;
    return Semantics(
        label:
            'Equalizer curve: ${[
          for (var i = 0; i < state.bands.length; i++)
            '${_frequencyLabel(AudioEqualizerSettings.frequencies[i])} ${state.bands[i].toStringAsFixed(1)} decibels'
        ].join(', ')}',
        child: ExcludeSemantics(
            child: Column(children: [
          SizedBox(
              height: 132,
              child: CustomPaint(
                  size: Size.infinite,
                  painter: _EqualizerCurvePainter(
                      state.bands, theme.colorScheme, active))),
          const SizedBox(height: 6),
          Row(children: [
            for (final (index, hz) in const [31.0, 250.0, 2000.0, 16000.0]
                .indexed)
              Expanded(
                  child: Text(_frequencyLabel(hz),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.fade,
                      textAlign: index == 0
                          ? TextAlign.start
                          : index == 3
                              ? TextAlign.end
                              : TextAlign.center,
                      style: theme.textTheme.labelSmall))
          ]),
        ])));
  }
}

class _EqualizerBandControl extends StatelessWidget {
  const _EqualizerBandControl(
      {required this.label,
      required this.gain,
      required this.enabled,
      required this.onChanged});
  final String label;
  final double gain;
  final bool enabled;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final value = gain.clamp(-12.0, 12.0);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
            child: Text(label, style: Theme.of(context).textTheme.labelLarge)),
        Text('${value > 0 ? '+' : ''}${value.toStringAsFixed(1)} dB'),
      ]),
      Row(children: [
        IconButton(
            tooltip: 'Decrease $label',
            onPressed: enabled && value > -12 ? () => onChanged(value - .5) : null,
            icon: PhosphorAssetIcon.fromMaterialIcon(Icons.remove)),
        Expanded(
            child: Slider(
                value: value,
                min: -12,
                max: 12,
                divisions: 48,
                label: '${value.toStringAsFixed(1)} dB',
                semanticFormatterCallback: (v) =>
                    '$label, ${v.toStringAsFixed(1)} decibels',
                onChanged: enabled ? onChanged : null)),
        IconButton(
            tooltip: 'Increase $label',
            onPressed: enabled && value < 12 ? () => onChanged(value + .5) : null,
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
    if (bands.length < 2) return;
    final grid = Paint()
      ..color = scheme.outlineVariant.withValues(alpha: .55)
      ..strokeWidth = 1;
    for (final y in [0.0, size.height / 2, size.height]) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final points = [
      for (var i = 0; i < bands.length; i++)
        Offset(i * size.width / (bands.length - 1),
            (12 - bands[i].clamp(-12.0, 12.0)) / 24 * size.height)
    ];
    // A smooth curve through the band points (Catmull-Rom as cubics).
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 0; i < points.length - 1; i++) {
      final p0 = points[i == 0 ? 0 : i - 1];
      final p1 = points[i];
      final p2 = points[i + 1];
      final p3 = points[i + 2 < points.length ? i + 2 : i + 1];
      path.cubicTo(
          p1.dx + (p2.dx - p0.dx) / 6,
          p1.dy + (p2.dy - p0.dy) / 6,
          p2.dx - (p3.dx - p1.dx) / 6,
          p2.dy - (p3.dy - p1.dy) / 6,
          p2.dx,
          p2.dy);
    }
    final color = enabled ? scheme.primary : scheme.outline;
    final fill = Path.from(path)
      ..lineTo(size.width, size.height / 2)
      ..lineTo(0, size.height / 2)
      ..close();
    canvas.drawPath(fill, Paint()..color = color.withValues(alpha: .12));
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round);
    for (final point in points) {
      canvas.drawCircle(point, 3, Paint()..color = color);
    }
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
  Widget build(BuildContext context) => AppDialog(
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
                  final error = widget.s.equalizer.saveCurve(_name.text);
                  if (error != null) {
                    setState(() => _error = error);
                    return;
                  }
                  Navigator.pop(context);
                },
                child: const Text('Save'))
          ]);
}

/// An inline status strip (offline, catalog error, notices): a quiet
/// surface block, the only filled container allowed around content.
class Surface extends StatelessWidget {
  const Surface({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Material(
      color: context.studio.surface,
      shape: RoundedRectangleBorder(
          side: BorderSide(color: context.studio.border),
          borderRadius: BorderRadius.circular(Radii.control)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.s12, Space.s4, Space.s4, Space.s4),
          child: child));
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
          railMark: 'equalizer',
          narrow: true,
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
                                builder: (dialog) => AppDialog(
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
          railMark: 'settings',
          narrow: true,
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
