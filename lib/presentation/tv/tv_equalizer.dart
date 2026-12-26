part of '../../app/app.dart';

/// The equalizer on TV (docs/TV.md T4): on/off and the preset as rows, then
/// the ten bands as a focusable row. Left and right move between bands, up
/// and down change the focused band by 0.5 dB. The parametric editor stays
/// on phones and desktop.
class TvEqualizer extends StatelessWidget {
  const TvEqualizer({super.key, required this.s});
  final MusicSession s;

  /// One press of up or down.
  static const step = .5;

  @override
  Widget build(BuildContext context) => SessionView(
      session: s,
      aspects: const [SessionAspect.equalizer],
      builder: (context) {
        final state = s.equalizer.state;
        final presets = [
          ...EqualizerViewModel.presets.keys,
          ...state.savedPresets.keys,
        ];
        return Scaffold(
            backgroundColor: context.studio.canvas,
            body: Padding(
                padding: TvTokens.safe,
                child: TvInitialFocus(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      Text('Equalizer', style: TvType.title(context)),
                      const SizedBox(height: Space.s16),
                      TvRegion(
                          debugLabel: 'eq-settings',
                          child: Row(children: [
                            Expanded(
                                child: TvSettingRow(
                                    key: const ValueKey('tv-eq-enabled'),
                                    title: 'Equalizer',
                                    toggle: state.enabled,
                                    onSelect: () => s.setEq(!state.enabled))),
                            const SizedBox(width: Space.s16),
                            Expanded(
                                child: TvSettingRow(
                                    title: 'Preset',
                                    value: state.preset,
                                    onSelect: () => unawaited(showTvPanel<void>(
                                        context,
                                        title: 'Preset',
                                        builder: (_) => TvActionList(actions: [
                                              for (final name in presets)
                                                (
                                                  label: name == state.preset
                                                      ? '$name  ✓'
                                                      : name,
                                                  run: () =>
                                                      s.selectPreset(name),
                                                ),
                                            ]))))),
                          ])),
                      const SizedBox(height: Space.s24),
                      Expanded(
                          child: TvRegion(
                              debugLabel: 'eq-bands',
                              child: Row(children: [
                                for (var i = 0; i < state.bands.length; i++)
                                  Expanded(
                                      child: _TvEqBand(
                                          index: i,
                                          gain: state.bands[i],
                                          enabled: state.enabled,
                                          onChange: (value) =>
                                              s.adjustBand(i, value))),
                              ]))),
                      const SizedBox(height: Space.s8),
                      Text('◀ ▶ choose a band   ▲ ▼ ±0.5 dB',
                          textAlign: TextAlign.center,
                          style: TvType.meta(context)),
                    ]))));
      });
}

class _TvEqBand extends StatelessWidget {
  const _TvEqBand({
    required this.index,
    required this.gain,
    required this.enabled,
    required this.onChange,
  });

  final int index;
  final double gain;
  final bool enabled;
  final ValueChanged<double> onChange;

  static const _range = 12.0;

  String get _frequency {
    final hz = AudioEqualizerSettings.frequencies[index];
    return hz >= 1000
        ? '${(hz / 1000).toStringAsFixed(hz % 1000 == 0 ? 0 : 1)}k'
        : hz.toStringAsFixed(0);
  }

  String get _gain => '${gain > 0 ? '+' : ''}${gain.toStringAsFixed(1)}';

  @override
  Widget build(BuildContext context) {
    final studio = context.studio;
    return Focus(
        skipTraversal: true,
        canRequestFocus: false,
        onKeyEvent: (node, event) {
          if (event is KeyUpEvent) return KeyEventResult.ignored;
          final delta = switch (event.logicalKey) {
            LogicalKeyboardKey.arrowUp => TvEqualizer.step,
            LogicalKeyboardKey.arrowDown => -TvEqualizer.step,
            _ => 0.0,
          };
          if (delta == 0) return KeyEventResult.ignored;
          onChange((gain + delta).clamp(-_range, _range));
          return KeyEventResult.handled;
        },
        child: TvFocusable(
            key: ValueKey('tv-eq-band-$index'),
            scale: 1.02,
            radius: Radii.control,
            label: '$_frequency hertz, $_gain decibels. Up and down change it.',
            onSelect: () => onChange(0),
            builder: (context, focused) => Container(
                margin: const EdgeInsets.symmetric(horizontal: Space.s4),
                padding: const EdgeInsets.symmetric(vertical: Space.s8),
                decoration: BoxDecoration(
                    color: focused ? studio.surfaceInteractive : null,
                    borderRadius: BorderRadius.circular(Radii.control)),
                child: Column(children: [
                  Text(_gain,
                      style: TvType.meta(context).copyWith(
                          color: focused ? studio.foreground : null,
                          fontFeatures: StudioFonts.tabular)),
                  const SizedBox(height: Space.s8),
                  Expanded(child: LayoutBuilder(builder: (context, box) {
                    final half = box.maxHeight / 2;
                    final length = (gain.abs() / _range) * half;
                    final ink =
                        enabled ? studio.foreground : studio.foregroundMuted;
                    return Stack(alignment: Alignment.center, children: [
                      Container(width: 2, color: studio.border),
                      Positioned(
                          top: gain >= 0 ? half - length : half,
                          height: max(2, length),
                          child: Container(
                              width: focused ? 10 : 6,
                              decoration: BoxDecoration(
                                  color: ink,
                                  borderRadius: BorderRadius.circular(3)))),
                    ]);
                  })),
                  const SizedBox(height: Space.s8),
                  Text(_frequency, style: TvType.meta(context)),
                ]))));
  }
}
