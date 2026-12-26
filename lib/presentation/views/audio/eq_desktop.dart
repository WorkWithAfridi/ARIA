part of '../../../app/app.dart';

// The compact desktop Equalizer (docs/DESKTOP_COMPACT.md §5.9): one toolbar,
// an editable response graph, a bank of vertical faders or a parametric
// table, and an inspector column for level, tone and outputs. The phone
// layout stays in audio_view.dart.

/// A short label for a band centre: 62, 1k, 16k.
String _shortHz(double hz) => hz >= 1000
    ? '${(hz / 1000).toStringAsFixed(hz % 1000 == 0 ? 0 : 1)}k'
    : hz.toStringAsFixed(0);

String _signedDb(double v) => '${v > 0.04 ? '+' : ''}${v.toStringAsFixed(1)}';

class EqualizerDesktop extends StatelessWidget {
  const EqualizerDesktop(
      {super.key,
      required this.s,
      required this.state,
      required this.spectrum,
      required this.status,
      required this.detailed,
      required this.rich,
      required this.onMode});
  final MusicSession s;
  final EqualizerState state;
  final EqSpectrumFeed spectrum;
  final String status;
  final bool detailed;

  /// Parametric EQ, tone and correction are available (Feature.parametricEq).
  final bool rich;
  final void Function(EqMode mode, bool detailed) onMode;

  EqualizerViewModel get vm => s.equalizer;

  String get _modeId => switch (state.activeMode) {
        EqMode.graphic => detailed ? 'ten' : 'simple',
        EqMode.graphic15 => 'fifteen',
        EqMode.graphic31 => 'thirtyone',
        EqMode.parametric => 'parametric',
      };

  void _pickMode(String id) => switch (id) {
        'simple' => onMode(EqMode.graphic, false),
        'ten' => onMode(EqMode.graphic, true),
        'fifteen' => onMode(EqMode.graphic15, detailed),
        'thirtyone' => onMode(EqMode.graphic31, detailed),
        _ => onMode(EqMode.parametric, detailed),
      };

  /// Compare while C is held, unless the user is typing.
  KeyEventResult _compareKey(FocusNode node, KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.keyC || !state.enabled) {
      return KeyEventResult.ignored;
    }
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused != null &&
        (focused.widget is EditableText ||
            focused.findAncestorWidgetOfExactType<EditableText>() != null)) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) {
      vm.setComparing(true);
    } else if (event is KeyUpEvent) {
      vm.setComparing(false);
    }
    return KeyEventResult.handled;
  }

  Widget _toolbar(BuildContext context, double width) {
    final theme = Theme.of(context);
    final names = [
      ...EqualizerViewModel.presets.keys,
      ...state.savedPresets.keys,
      if (rich) ...state.savedCurves.keys,
      if (state.preset == 'Custom') 'Custom',
    ];
    final items = <Widget>[
      CompactSwitch(
          label: 'Equalizer', value: state.enabled, onChanged: s.setEq),
      SelectButton(
          label: state.preset,
          tooltip: 'Preset',
          icon: 'sliders-horizontal',
          items: (_) => [
                for (final name in names)
                  selectItem(name,
                      selected: state.preset == name,
                      onTap: () => s.selectPreset(name)),
              ]),
      _HoldToCompare(s: s, state: state),
      IconButton(
          tooltip: 'Save preset',
          onPressed: () {
            s.saveCustom();
            ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Custom preset saved')));
          },
          icon: const PhosphorAssetIcon(name: 'bookmark-simple', size: 20)),
      MenuAnchor(
          menuChildren: [
            MenuItemButton(
                onPressed: () => showAppDialog<void>(
                    context: context,
                    builder: (_) => _SaveEqualizerPresetDialog(s: s)),
                child: const Text('Save as…')),
            MenuItemButton(
                onPressed: () => showPresetsDialog(context, s),
                child: const Text('Manage presets…')),
            const Divider(height: 1),
            MenuItemButton(
                onPressed: vm.reset, child: const Text('Reset to flat')),
          ],
          builder: (context, controller, _) => IconButton(
              tooltip: 'More',
              onPressed: () =>
                  controller.isOpen ? controller.close() : controller.open(),
              icon: const PhosphorAssetIcon(name: 'dots-three', size: 20))),
    ];
    final title = Text('Equalizer', style: theme.textTheme.headlineLarge);
    final statusText = Text(status,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall
            ?.copyWith(color: theme.colorScheme.onSurfaceVariant));
    if (width < 820) {
      return Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            title,
            ...items,
            SizedBox(width: width, child: statusText),
          ]);
    }
    return Row(children: [
      title,
      const SizedBox(width: 16),
      Expanded(child: statusText),
      const SizedBox(width: 12),
      for (final (i, item) in items.indexed) ...[
        if (i > 0) const SizedBox(width: 8),
        item,
      ],
    ]);
  }

  Widget _modes() {
    final options = <(String, String)>[
      ('simple', 'Simple'),
      ('ten', '10 bands'),
      if (rich) ...[
        ('fifteen', '15 bands'),
        ('thirtyone', '31 bands'),
        ('parametric', 'Parametric'),
      ],
    ];
    return Row(children: [
      SegmentedTabs<String>(
          options: options, selected: _modeId, onChanged: _pickMode),
      const SizedBox(width: 16),
      Expanded(child: _NowStreaming(s: s)),
    ]);
  }

  Widget _editor(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    if (rich && state.activeMode == EqMode.parametric) {
      return EqParametricTable(s: s, state: state);
    }
    final List<
        ({
          String label,
          String name,
          double gain,
          ValueChanged<double> onChanged
        })> faders;
    if (rich && state.activeMode == EqMode.graphic15 ||
        rich && state.activeMode == EqMode.graphic31) {
      final fifteen = state.activeMode == EqMode.graphic15;
      final layout = fifteen ? GraphicLayout.fifteen : GraphicLayout.thirtyOne;
      final gains = fifteen ? state.dense15 : state.dense31;
      faders = [
        for (var i = 0; i < layout.centres.length; i++)
          (
            label: _shortHz(layout.centres[i]),
            name: _frequencyLabel(layout.centres[i]),
            gain: gains[i],
            onChanged: (double v) => vm.adjustDense(i, v),
          ),
      ];
    } else if (detailed) {
      faders = [
        for (var i = 0; i < state.bands.length; i++)
          (
            label: _shortHz(AudioEqualizerSettings.frequencies[i]),
            name: _frequencyLabel(AudioEqualizerSettings.frequencies[i]),
            gain: state.bands[i],
            onChanged: (double v) => s.adjustBand(i, v),
          ),
      ];
    } else {
      faders = [
        for (final (start, label) in _bandPairs)
          (
            label: label.replaceAll(' Hz', '').replaceAll(' kHz', 'k'),
            name: label,
            gain: (state.bands[start] + state.bands[start + 1]) / 2,
            onChanged: (double v) => vm.shiftBands(start, 2,
                v - (state.bands[start] + state.bands[start + 1]) / 2),
          ),
      ];
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      EqFaderBank(faders: faders, enabled: state.enabled),
      const SizedBox(height: 8),
      Text(
          'Drag a fader, scroll over it or use ↑ ↓ for 0.5 dB steps; Page Up and Down move 3 dB. Double-click resets a band.',
          style: muted),
    ]);
  }

  Widget _inspector(BuildContext context) {
    final divider = Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Divider(
            height: 1, color: Theme.of(context).colorScheme.outlineVariant));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      EqOutputSection(s: s, state: state),
      if (rich) ...[divider, EqToneSection(s: s, state: state)],
      if (rich && Features.current.has(Feature.headphoneCorrection)) ...[
        divider,
        EqCorrectionSection(s: s, state: state),
      ],
      divider,
      EqOutputsSection(s: s, state: state),
    ]);
  }

  @override
  Widget build(BuildContext context) => Focus(
      autofocus: true,
      skipTraversal: true,
      onKeyEvent: _compareKey,
      child: LayoutBuilder(builder: (context, box) {
        final width = box.maxWidth - 32;
        final wide = width >= 1100;
        final graph = rich
            ? EqCurveView(s: s, state: state, spectrum: spectrum, height: 200)
            : _ResponseCurve(state: state);
        final main = [
          graph,
          const SizedBox(height: 16),
          _editor(context),
        ];
        return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _toolbar(context, width),
                  const SizedBox(height: 12),
                  _modes(),
                  const SizedBox(height: 16),
                  Expanded(
                      child: wide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                  Expanded(child: ListView(children: main)),
                                  const SizedBox(width: 24),
                                  SizedBox(
                                      width: 288,
                                      child: ListView(
                                          children: [_inspector(context)])),
                                ])
                          : ListView(children: [
                              ...main,
                              const SizedBox(height: 24),
                              _inspector(context),
                            ])),
                ]));
      }));
}

/// "Hold to compare": the button, Space or Enter on it, or the C key plays
/// the original sound while held.
class _HoldToCompare extends StatelessWidget {
  const _HoldToCompare({required this.s, required this.state});
  final MusicSession s;
  final EqualizerState state;

  @override
  Widget build(BuildContext context) => Tooltip(
      message: 'Hold to hear the original sound  C',
      child: Listener(
          onPointerDown: (_) => s.equalizer.setComparing(true),
          onPointerUp: (_) => s.equalizer.setComparing(false),
          onPointerCancel: (_) => s.equalizer.setComparing(false),
          child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onKeyEvent: (node, event) {
                if (!state.enabled ||
                    (event.logicalKey != LogicalKeyboardKey.space &&
                        event.logicalKey != LogicalKeyboardKey.enter)) {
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
                  style: state.comparing
                      ? FilledButton.styleFrom(
                          backgroundColor:
                              Theme.of(context).colorScheme.onSurface,
                          foregroundColor:
                              Theme.of(context).colorScheme.surface)
                      : null,
                  onPressed: state.enabled ? () {} : null,
                  icon: const PhosphorAssetIcon(name: 'waveform', size: 20),
                  label: Text(
                      state.comparing ? 'Original' : 'Hold to compare')))));
}

/// The stream's codec and bitrate, when audio quality info is available.
class _NowStreaming extends StatelessWidget {
  const _NowStreaming({required this.s});
  final MusicSession s;

  @override
  Widget build(BuildContext context) {
    if (!Features.current.has(Feature.audioQuality))
      return const SizedBox.shrink();
    final theme = Theme.of(context);
    return SessionView(
        session: s,
        aspects: const [SessionAspect.track],
        builder: (context) {
          final source = s.playback.activeSource;
          final info = source == null ? '' : describeStream(source);
          if (info.isEmpty) return const SizedBox.shrink();
          return Text('Now streaming: $info',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant));
        });
  }
}

// ---------------------------------------------------------------- faders

const _faderTrack = 168.0;
const _faderLabel = 18.0;
const _faderPad = 8.0;

/// A row of vertical faders with a dB scale on the left.
class EqFaderBank extends StatelessWidget {
  const EqFaderBank({super.key, required this.faders, required this.enabled});
  final List<
      ({
        String label,
        String name,
        double gain,
        ValueChanged<double> onChanged
      })> faders;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context)
        .textTheme
        .labelSmall
        ?.copyWith(fontFeatures: const [ui.FontFeature.tabularFigures()]);
    Widget axisLabel(String text, double top) =>
        Positioned(top: top - 7, right: 8, child: Text(text, style: style));
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
          width: 40,
          child: Column(children: [
            const SizedBox(height: _faderLabel),
            SizedBox(
                height: _faderTrack,
                child: Stack(children: [
                  axisLabel('+12', _faderPad),
                  axisLabel('0', _faderTrack / 2),
                  axisLabel('−12', _faderTrack - _faderPad),
                ])),
          ])),
      for (final fader in faders)
        Expanded(
            child: EqFader(
                label: fader.label,
                name: fader.name,
                gain: fader.gain,
                enabled: enabled,
                onChanged: fader.onChanged)),
    ]);
  }
}

/// One vertical fader. Drag or click to set; the wheel and ↑ ↓ move 0.5 dB,
/// Page Up and Down 3 dB; ← → move to the neighbour; double-click or
/// Backspace resets.
class EqFader extends StatefulWidget {
  const EqFader(
      {super.key,
      required this.label,
      required this.name,
      required this.gain,
      required this.enabled,
      required this.onChanged});
  final String label, name;
  final double gain;
  final bool enabled;
  final ValueChanged<double> onChanged;

  @override
  State<EqFader> createState() => _EqFaderState();
}

class _EqFaderState extends State<EqFader> {
  final _focus = FocusNode(debugLabel: 'eq-fader');

  double get _value => widget.gain.clamp(-12.0, 12.0).toDouble();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _set(double db) {
    if (!widget.enabled) return;
    widget.onChanged((db.clamp(-12.0, 12.0) * 2).roundToDouble() / 2);
  }

  void _fromY(double y) {
    final span = _faderTrack - 2 * _faderPad;
    _set(12 - ((y - _faderPad) / span).clamp(0.0, 1.0) * 24);
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (!widget.enabled ||
        (event is! KeyDownEvent && event is! KeyRepeatEvent)) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp) {
      _set(_value + .5);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _set(_value - .5);
    } else if (key == LogicalKeyboardKey.pageUp) {
      _set(_value + 3);
    } else if (key == LogicalKeyboardKey.pageDown) {
      _set(_value - 3);
    } else if (key == LogicalKeyboardKey.backspace ||
        key == LogicalKeyboardKey.delete) {
      _set(0);
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      node.focusInDirection(TraversalDirection.left);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      node.focusInDirection(TraversalDirection.right);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final value = _value;
    final tabular = theme.textTheme.labelSmall
        ?.copyWith(fontFeatures: const [ui.FontFeature.tabularFigures()]);
    return Semantics(
        slider: true,
        enabled: widget.enabled,
        label: widget.name,
        value: '${value.toStringAsFixed(1)} decibels',
        increasedValue:
            '${(value + .5).clamp(-12.0, 12.0).toStringAsFixed(1)} decibels',
        decreasedValue:
            '${(value - .5).clamp(-12.0, 12.0).toStringAsFixed(1)} decibels',
        onIncrease: widget.enabled ? () => _set(value + .5) : null,
        onDecrease: widget.enabled ? () => _set(value - .5) : null,
        child: ExcludeSemantics(
            child: Focus(
                focusNode: _focus,
                canRequestFocus: widget.enabled,
                onKeyEvent: _key,
                child: Listener(
                    onPointerSignal: (event) {
                      if (event is! PointerScrollEvent || !widget.enabled)
                        return;
                      GestureBinding.instance.pointerSignalResolver
                          .register(event, (_) {
                        _set(_value + (event.scrollDelta.dy < 0 ? .5 : -.5));
                      });
                    },
                    child: Column(children: [
                      SizedBox(
                          height: _faderLabel,
                          child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(_signedDb(value),
                                  style: tabular?.copyWith(
                                      color: value.abs() < .05
                                          ? scheme.onSurfaceVariant
                                          : scheme.onSurface)))),
                      MouseRegion(
                          cursor: widget.enabled
                              ? SystemMouseCursors.resizeUpDown
                              : MouseCursor.defer,
                          child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTapDown: (d) {
                                _focus.requestFocus();
                                _fromY(d.localPosition.dy);
                              },
                              onVerticalDragUpdate: (d) =>
                                  _fromY(d.localPosition.dy),
                              onDoubleTap: () => _set(0),
                              child: SizedBox(
                                  height: _faderTrack,
                                  width: double.infinity,
                                  child: CustomPaint(
                                      painter: _FaderPainter(
                                          value: value,
                                          enabled: widget.enabled,
                                          focused: _focus.hasFocus,
                                          scheme: scheme))))),
                      SizedBox(
                          height: 22,
                          child: Center(
                              child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(widget.label,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                              color:
                                                  scheme.onSurfaceVariant))))),
                    ])))));
  }
}

class _FaderPainter extends CustomPainter {
  const _FaderPainter(
      {required this.value,
      required this.enabled,
      required this.focused,
      required this.scheme});
  final double value;
  final bool enabled, focused;
  final ColorScheme scheme;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    final top = _faderPad, bottom = size.height - _faderPad;
    double yFor(double db) => top + (12 - db) / 24 * (bottom - top);
    final rail = Paint()
      ..color = scheme.onSurface.withValues(alpha: .16)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(x, top), Offset(x, bottom), rail);
    final zero = yFor(0), y = yFor(value);
    canvas.drawLine(
        Offset(x - 7, zero),
        Offset(x + 7, zero),
        Paint()
          ..color = scheme.onSurface.withValues(alpha: .35)
          ..strokeWidth = 1);
    final color = enabled ? scheme.primary : scheme.outline;
    canvas.drawLine(
        Offset(x, zero),
        Offset(x, y),
        Paint()
          ..color = color
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round);
    if (focused) {
      canvas.drawCircle(
          Offset(x, y),
          10,
          Paint()
            ..color = scheme.primary
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5);
    }
    canvas.drawCircle(Offset(x, y), 6,
        Paint()..color = enabled ? scheme.onSurface : scheme.outline);
  }

  @override
  bool shouldRepaint(covariant _FaderPainter old) =>
      value != old.value ||
      enabled != old.enabled ||
      focused != old.focused ||
      scheme != old.scheme;
}

// ------------------------------------------------------------ parametric

double? _parseNumber(String text) {
  final match =
      RegExp(r'[-+−]?\d*\.?\d+').firstMatch(text.replaceAll(',', '.'));
  return match == null
      ? null
      : double.tryParse(match.group(0)!.replaceAll('−', '-'));
}

double? _parseHz(String text) {
  final value = _parseNumber(text);
  if (value == null) return null;
  return text.toLowerCase().contains('k') ? value * 1000 : value;
}

/// The parametric filters as a table: type, frequency, gain and Q in rows.
class EqParametricTable extends StatelessWidget {
  const EqParametricTable({super.key, required this.s, required this.state});
  final MusicSession s;
  final EqualizerState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final vm = s.equalizer;
    final head = theme.textTheme.labelSmall?.copyWith(color: muted);
    Widget cell(double width, Widget child) =>
        SizedBox(width: width, child: child);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
          height: 28,
          decoration: BoxDecoration(
              border: Border(
                  bottom: BorderSide(color: theme.colorScheme.outlineVariant))),
          child: Row(children: [
            cell(32, Text('#', style: head)),
            cell(40, Text('On', style: head)),
            cell(136, Text('Type', style: head)),
            cell(104, Text('Frequency', style: head)),
            cell(92, Text('Gain', style: head)),
            cell(80, Text('Q', style: head)),
          ])),
      if (state.parametric.isEmpty)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
                'No filters yet. Add one, double-click the graph, or import a profile.',
                style: theme.textTheme.bodySmall?.copyWith(color: muted))),
      for (final (i, f) in state.parametric.indexed)
        _ParametricRow(
            key: ValueKey('eq-filter-$i'),
            index: i,
            filter: f,
            enabled: state.enabled,
            onChanged: (next) => vm.updateFilter(i, next),
            onRemove: () => vm.removeFilter(i)),
      const SizedBox(height: 12),
      Row(children: [
        FilledButton.tonalIcon(
            onPressed: state.enabled &&
                    state.parametric.length < EqualizerViewModel.maxFilters
                ? () => vm.addFilter()
                : null,
            icon: const PhosphorAssetIcon(name: 'plus', size: 20),
            label: const Text('Add filter')),
        const SizedBox(width: 8),
        TextButton(
            onPressed: () => _showImport(context, s),
            child: const Text('Import')),
        TextButton(
            onPressed: () => _showExport(context, s),
            child: const Text('Export')),
        const Spacer(),
        Text(
            '${state.parametric.length} of ${EqualizerViewModel.maxFilters} filters',
            style: theme.textTheme.bodySmall?.copyWith(color: muted)),
      ]),
    ]);
  }
}

class _ParametricRow extends StatelessWidget {
  const _ParametricRow(
      {super.key,
      required this.index,
      required this.filter,
      required this.enabled,
      required this.onChanged,
      required this.onRemove});
  final int index;
  final EqFilter filter;
  final bool enabled;
  final ValueChanged<EqFilter> onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = filter;
    final on = enabled && f.enabled;
    final n = index + 1;
    return Container(
        height: 40,
        decoration: BoxDecoration(
            border: Border(
                bottom: BorderSide(
                    color: theme.colorScheme.outlineVariant
                        .withValues(alpha: .5)))),
        child: Row(children: [
          SizedBox(
              width: 32,
              child: Text('$n',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant))),
          SizedBox(
              width: 40,
              child: Align(
                  alignment: Alignment.centerLeft,
                  child: Checkbox(
                      semanticLabel: 'Filter $n on',
                      visualDensity: VisualDensity.compact,
                      value: f.enabled,
                      onChanged: enabled
                          ? (value) => onChanged(f.copyWith(enabled: value))
                          : null))),
          SizedBox(
              width: 136,
              child: Align(
                  alignment: Alignment.centerLeft,
                  child: SelectButton(
                      label: _eqTypeLabel(f.type),
                      tooltip: 'Filter $n type',
                      items: (_) => [
                            for (final type in EqFilterType.values)
                              selectItem(_eqTypeLabel(type),
                                  selected: type == f.type,
                                  onTap: enabled
                                      ? () => onChanged(f.copyWith(
                                          type: type,
                                          q: type == EqFilterType.peak
                                              ? f.q
                                              : .7071))
                                      : () {}),
                          ]))),
          _EqNumberField(
              width: 96,
              label: 'Filter $n frequency',
              value: f.hz,
              enabled: on,
              format: _frequencyLabel,
              parse: _parseHz,
              nudge: (v, dir) => v * pow(2, dir / 12).toDouble(),
              onChanged: (v) => onChanged(f.copyWith(hz: v))),
          const SizedBox(width: 8),
          _EqNumberField(
              width: 84,
              label: 'Filter $n gain',
              value: f.gainDb,
              enabled: on && _hasGain(f.type),
              format: (v) => _hasGain(f.type) ? '${_signedDb(v)} dB' : '—',
              parse: _parseNumber,
              nudge: (v, dir) => v + dir * .5,
              onChanged: (v) => onChanged(f.copyWith(gainDb: v))),
          const SizedBox(width: 8),
          _EqNumberField(
              width: 72,
              label: 'Filter $n Q',
              value: f.q,
              enabled: on,
              format: (v) => v.toStringAsFixed(2),
              parse: _parseNumber,
              nudge: (v, dir) => v * pow(1.1, dir).toDouble(),
              onChanged: (v) => onChanged(f.copyWith(q: v))),
          const Spacer(),
          IconButton(
              tooltip: 'Remove filter $n',
              onPressed: enabled ? onRemove : null,
              icon: const PhosphorAssetIcon(name: 'trash', size: 20)),
        ]));
  }
}

/// A 32 px numeric field: type a value and press Enter, or focus it and use
/// ↑ ↓ or the wheel.
class _EqNumberField extends StatefulWidget {
  const _EqNumberField(
      {required this.width,
      required this.label,
      required this.value,
      required this.enabled,
      required this.format,
      required this.parse,
      required this.nudge,
      required this.onChanged});
  final double width, value;
  final String label;
  final bool enabled;
  final String Function(double) format;
  final double? Function(String) parse;

  /// The value one step up (+1) or down (-1).
  final double Function(double value, int direction) nudge;
  final ValueChanged<double> onChanged;

  @override
  State<_EqNumberField> createState() => _EqNumberFieldState();
}

class _EqNumberFieldState extends State<_EqNumberField> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.format(widget.value));
  final _focus = FocusNode(debugLabel: 'eq-number');

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus) {
        _controller.selection =
            TextSelection(baseOffset: 0, extentOffset: _controller.text.length);
      } else {
        _commit();
      }
    });
  }

  @override
  void didUpdateWidget(covariant _EqNumberField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus) _controller.text = widget.format(widget.value);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _commit() {
    final parsed = widget.parse(_controller.text);
    if (parsed != null && parsed.isFinite && parsed != widget.value) {
      widget.onChanged(parsed);
    }
    _controller.text = widget.format(parsed ?? widget.value);
  }

  void _step(int direction) {
    widget.onChanged(widget.nudge(widget.value, direction));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
        label: widget.label,
        textField: true,
        child: SizedBox(
            width: widget.width,
            height: 32,
            child: Listener(
                onPointerSignal: (event) {
                  if (event is! PointerScrollEvent ||
                      !_focus.hasFocus ||
                      !widget.enabled) {
                    return;
                  }
                  GestureBinding.instance.pointerSignalResolver.register(
                      event, (_) => _step(event.scrollDelta.dy < 0 ? 1 : -1));
                },
                child: Focus(
                    canRequestFocus: false,
                    onKeyEvent: (node, event) {
                      if (!widget.enabled ||
                          (event is! KeyDownEvent &&
                              event is! KeyRepeatEvent)) {
                        return KeyEventResult.ignored;
                      }
                      if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
                        _step(1);
                        return KeyEventResult.handled;
                      }
                      if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
                        _step(-1);
                        return KeyEventResult.handled;
                      }
                      return KeyEventResult.ignored;
                    },
                    child: TextField(
                        controller: _controller,
                        focusNode: _focus,
                        enabled: widget.enabled,
                        textAlign: TextAlign.end,
                        onSubmitted: (_) => _commit(),
                        style: theme.textTheme.bodyMedium?.copyWith(
                            fontFeatures: const [
                              ui.FontFeature.tabularFigures()
                            ]),
                        decoration: const InputDecoration(
                            contentPadding: EdgeInsets.symmetric(
                                horizontal: 8, vertical: 8)))))));
  }
}

// ------------------------------------------------------------- inspector

/// A label and optional note on the left, a switch on the right.
class _EqSwitchRow extends StatelessWidget {
  const _EqSwitchRow(
      {required this.title,
      this.note,
      required this.value,
      required this.onChanged});
  final String title;
  final String? note;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(title, style: theme.textTheme.bodyMedium),
                if (note != null)
                  Text(note!,
                      style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant)),
              ])),
          const SizedBox(width: 12),
          CompactSwitch(label: title, value: value, onChanged: onChanged),
        ]));
  }
}

/// Preamp, automatic headroom and mono.
class EqOutputSection extends StatelessWidget {
  const EqOutputSection({super.key, required this.s, required this.state});
  final MusicSession s;
  final EqualizerState state;

  @override
  Widget build(BuildContext context) {
    final vm = s.equalizer;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SectionTitle('Output level'),
      _labelledSlider(
          context,
          'Preamp',
          '${_signedDb(state.preampDb)} dB',
          state.preampDb,
          -12,
          AudioEqualizerSettings.maxPreampDb,
          state.enabled ? vm.setPreamp : null),
      _EqSwitchRow(
          title: 'Automatic headroom',
          note:
              'Trim ${state.settings.effectivePreampDb.toStringAsFixed(1)} dB; a limiter stops clipping',
          value: state.autoHeadroom,
          onChanged: state.enabled ? vm.setAutoHeadroom : null),
      _EqSwitchRow(
          title: 'Mono audio',
          note: 'The same sound in both ears',
          value: state.mono,
          onChanged: vm.setMono),
    ]);
  }
}

/// Remember a preset per output.
class EqOutputsSection extends StatelessWidget {
  const EqOutputsSection({super.key, required this.s, required this.state});
  final MusicSession s;
  final EqualizerState state;

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SectionTitle('Outputs'),
        _EqSwitchRow(
            title: 'Preset per output',
            note: state.output == null
                ? 'Switches when you change speakers or headphones'
                : 'Now on ${state.output!.label}',
            value: state.perOutput,
            onChanged: s.equalizer.setPerOutput),
      ]);
}
