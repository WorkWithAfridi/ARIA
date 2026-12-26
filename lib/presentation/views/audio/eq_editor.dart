part of '../../../app/app.dart';

// The parametric equalizer UI (docs/AUDIO.md A4/A5/A6), shown when
// Feature.parametricEq is on. Everything reads the shared pipeline, so the
// curve on screen is the response the engines play.

const _curveRangeDb = 15.0;

double _xForHz(double hz, double width) =>
    log(hz.clamp(20.0, 20000.0) / 20) / log(1000) * width;

double _hzForX(double x, double width) =>
    (20 * pow(1000, (x / width).clamp(0.0, 1.0))).toDouble();

double _yForDb(double db, double height) =>
    (_curveRangeDb - db.clamp(-_curveRangeDb, _curveRangeDb)) /
    (2 * _curveRangeDb) *
    height;

double _dbForY(double y, double height) =>
    _curveRangeDb - (y / height).clamp(0.0, 1.0) * 2 * _curveRangeDb;

String _eqTypeLabel(EqFilterType type) => switch (type) {
      EqFilterType.peak => 'Peak',
      EqFilterType.lowShelf => 'Low shelf',
      EqFilterType.highShelf => 'High shelf',
      EqFilterType.lowPass => 'Low pass',
      EqFilterType.highPass => 'High pass',
    };

bool _hasGain(EqFilterType type) =>
    type != EqFilterType.lowPass && type != EqFilterType.highPass;

/// Polls the engine's spectrum while the EQ screen is open and audio plays
/// (Feature.audioAnalyzer). Only the curve painter listens.
class EqSpectrumFeed extends ValueNotifier<List<double>?> {
  EqSpectrumFeed(this.s) : super(null) {
    final engine = s._engine;
    if (!Features.current.has(Feature.audioAnalyzer) ||
        engine is! SpectrumAudioEngine) {
      return;
    }
    _engine = engine;
    _timer = Timer.periodic(const Duration(milliseconds: 33), (_) => _poll());
  }

  final MusicSession s;
  SpectrumAudioEngine? _engine;
  Timer? _timer;
  bool _busy = false;

  Future<void> _poll() async {
    final engine = _engine;
    if (engine == null || _busy) return;
    if (!s.playing) {
      if (value != null) value = null;
      return;
    }
    _busy = true;
    try {
      final next = await engine.spectrum();
      if (_timer != null) value = next;
    } finally {
      _busy = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    final engine = _engine;
    if (engine != null) unawaited(engine.stopSpectrum());
    super.dispose();
  }
}

/// The true response of the pipeline, the headphone correction dimmed, an
/// optional live spectrum, and draggable nodes in parametric mode.
class EqCurveView extends StatefulWidget {
  const EqCurveView(
      {super.key,
      required this.s,
      required this.state,
      this.spectrum,
      this.height = 168});
  final MusicSession s;
  final EqualizerState state;
  final ValueListenable<List<double>?>? spectrum;

  /// The graph's height; the compact desktop draws it taller.
  final double height;

  @override
  State<EqCurveView> createState() => _EqCurveViewState();
}

class _EqCurveViewState extends State<EqCurveView> {
  int? _selected;
  int? _dragging;
  double _startQ = 1;
  final _focus = FocusNode(debugLabel: 'eq-curve');

  EqualizerState get state => widget.state;
  EqualizerViewModel get vm => widget.s.equalizer;
  bool get _editable =>
      state.enabled && state.activeMode == EqMode.parametric;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  int? _nearest(Offset p, Size size) {
    int? best;
    var bestDistance = 28.0;
    for (final (i, f) in state.parametric.indexed) {
      final node = Offset(_xForHz(f.hz, size.width),
          _yForDb(_hasGain(f.type) ? f.gainDb : 0, size.height));
      final d = (node - p).distance;
      if (d < bestDistance) {
        bestDistance = d;
        best = i;
      }
    }
    return best;
  }

  void _moveTo(int index, Offset p, Size size) {
    final f = state.parametric[index];
    vm.updateFilter(
        index,
        f.copyWith(
            hz: _hzForX(p.dx, size.width),
            gainDb: _hasGain(f.type)
                ? (_dbForY(p.dy, size.height) * 2).roundToDouble() / 2
                : f.gainDb));
  }

  void _scaleQ(int index, double factor) {
    final f = state.parametric[index];
    vm.updateFilter(index, f.copyWith(q: f.q * factor));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final i = _selected;
    if (!_editable || i == null || i >= state.parametric.length) {
      return KeyEventResult.ignored;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final f = state.parametric[i];
    final key = event.logicalKey;
    final semitone = pow(2, 1 / 12).toDouble();
    EqFilter? next;
    if (key == LogicalKeyboardKey.arrowLeft) next = f.copyWith(hz: f.hz / semitone);
    if (key == LogicalKeyboardKey.arrowRight) next = f.copyWith(hz: f.hz * semitone);
    if (key == LogicalKeyboardKey.arrowUp) next = f.copyWith(gainDb: f.gainDb + .5);
    if (key == LogicalKeyboardKey.arrowDown) next = f.copyWith(gainDb: f.gainDb - .5);
    if (key == LogicalKeyboardKey.bracketLeft) next = f.copyWith(q: f.q / 1.1);
    if (key == LogicalKeyboardKey.bracketRight) next = f.copyWith(q: f.q * 1.1);
    if (next != null) {
      vm.updateFilter(i, next);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.delete ||
        key == LogicalKeyboardKey.backspace) {
      vm.removeFilter(i);
      setState(() => _selected = null);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = state.settings;
    final active = state.enabled && !state.comparing;
    final semantics = [
      for (final hz in const [31.0, 125.0, 500.0, 2000.0, 8000.0, 16000.0])
        '${_frequencyLabel(hz)} ${EqResponse.magnitudeDb(settings.pipeline, hz).toStringAsFixed(1)} decibels'
    ].join(', ');
    final curve = LayoutBuilder(builder: (context, box) {
      final size = Size(box.maxWidth, widget.height);
      final painter = _EqResponsePainter(
          pipeline: state.enabled
              ? AudioEqualizerSettings(
                      enabled: true,
                      bands: state.bands,
                      curve: state.curve,
                      correction: state.correction?.filters ?? const [],
                      bassDb: state.bassDb,
                      trebleDb: state.trebleDb)
                  .pipeline
              : const [],
          correction: state.correction?.filters ?? const [],
          nodes: state.activeMode == EqMode.parametric ? state.parametric : const [],
          selected: _selected,
          scheme: theme.colorScheme,
          active: active,
          spectrum: widget.spectrum);
      Widget child = SizedBox.fromSize(
          size: size, child: CustomPaint(size: size, painter: painter));
      if (!_editable) return child;
      child = Listener(
          onPointerSignal: (event) {
            if (event is! PointerScrollEvent) return;
            final i = _nearest(event.localPosition, size) ?? _selected;
            if (i == null) return;
            GestureBinding.instance.pointerSignalResolver.register(event, (_) {
              _scaleQ(i, exp(-event.scrollDelta.dy / 400));
              setState(() => _selected = i);
            });
          },
          child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) {
                _focus.requestFocus();
                setState(() => _selected = _nearest(d.localPosition, size));
              },
              onDoubleTapDown: (d) {
                if (_nearest(d.localPosition, size) != null) return;
                if (state.parametric.length >= EqualizerViewModel.maxFilters) {
                  return;
                }
                vm.addFilter(EqFilter(
                        type: EqFilterType.peak,
                        hz: 1000,
                        q: 1.4142)
                    .copyWith(
                        hz: _hzForX(d.localPosition.dx, size.width),
                        gainDb: (_dbForY(d.localPosition.dy, size.height) * 2)
                                .roundToDouble() /
                            2));
                setState(() => _selected = state.parametric.length);
              },
              onScaleStart: (d) {
                _dragging = _nearest(d.localFocalPoint, size) ?? _selected;
                if (_dragging != null) {
                  _startQ = state.parametric[_dragging!].q;
                  setState(() => _selected = _dragging);
                }
              },
              onScaleUpdate: (d) {
                final i = _dragging;
                if (i == null || i >= state.parametric.length) return;
                if (d.pointerCount > 1) {
                  vm.updateFilter(
                      i, state.parametric[i].copyWith(q: _startQ * d.scale));
                } else {
                  _moveTo(i, d.localFocalPoint, size);
                }
              },
              onScaleEnd: (_) => _dragging = null,
              child: child));
      return Focus(focusNode: _focus, onKeyEvent: _onKey, child: child);
    });
    return Semantics(
        label: 'Equalizer response: $semantics',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ExcludeSemantics(child: curve),
          const SizedBox(height: 6),
          ExcludeSemantics(
              child: Row(children: [
            for (final (index, hz) in const [20.0, 100.0, 1000.0, 10000.0, 20000.0].indexed)
              Expanded(
                  child: Text(_frequencyLabel(hz),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.fade,
                      textAlign: index == 0
                          ? TextAlign.start
                          : index == 4
                              ? TextAlign.end
                              : TextAlign.center,
                      style: theme.textTheme.labelSmall))
          ])),
          if (_editable) ...[
            const SizedBox(height: 6),
            Text(
                touchOrDesktop(
                    'Drag a point to move it, pinch to change its width, double-tap to add one.',
                    'Drag a point to move it, scroll to change its width, double-click to add one. Arrow keys nudge, [ and ] set the width, Delete removes.'),
                style: theme.textTheme.bodySmall),
          ],
        ]));
  }
}

class _EqResponsePainter extends CustomPainter {
  _EqResponsePainter(
      {required this.pipeline,
      required this.correction,
      required this.nodes,
      required this.selected,
      required this.scheme,
      required this.active,
      this.spectrum})
      : super(repaint: spectrum);
  final List<EqFilter> pipeline, correction, nodes;
  final int? selected;
  final ColorScheme scheme;
  final bool active;
  final ValueListenable<List<double>?>? spectrum;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = scheme.outlineVariant.withValues(alpha: .5)
      ..strokeWidth = 1;
    for (final db in const [-12.0, -6.0, 0.0, 6.0, 12.0]) {
      final y = _yForDb(db, size.height);
      canvas.drawLine(Offset(0, y), Offset(size.width, y),
          grid..strokeWidth = db == 0 ? 1.4 : .8);
    }
    for (final hz in const [100.0, 1000.0, 10000.0]) {
      final x = _xForHz(hz, size.width);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid..strokeWidth = .8);
    }
    final bands = spectrum?.value;
    if (bands != null && bands.isNotEmpty && active) {
      final w = size.width / bands.length;
      final paint = Paint()..color = scheme.tertiary.withValues(alpha: .22);
      for (final (i, db) in bands.indexed) {
        // -80..0 dBFS fills the lower half up to the top.
        final h = ((db + 80) / 80).clamp(0.0, 1.0) * size.height;
        canvas.drawRect(Rect.fromLTWH(i * w + .5, size.height - h, w - 1, h), paint);
      }
    }
    Path curveOf(List<EqFilter> filters) {
      final path = Path();
      const steps = 180;
      for (var i = 0; i <= steps; i++) {
        final x = i / steps * size.width;
        final y = _yForDb(
            EqResponse.magnitudeDb(filters, _hzForX(x, size.width)), size.height);
        i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      return path;
    }

    if (correction.isNotEmpty) {
      canvas.drawPath(
          curveOf(correction),
          Paint()
            ..color = scheme.secondary.withValues(alpha: active ? .55 : .25)
            ..strokeWidth = 1.5
            ..style = PaintingStyle.stroke);
    }
    final color = active ? scheme.primary : scheme.outline;
    final path = curveOf(pipeline);
    final zero = _yForDb(0, size.height);
    final fill = Path.from(path)
      ..lineTo(size.width, zero)
      ..lineTo(0, zero)
      ..close();
    canvas.drawPath(fill, Paint()..color = color.withValues(alpha: .12));
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round);
    for (final (i, f) in nodes.indexed) {
      final centre = Offset(_xForHz(f.hz, size.width),
          _yForDb(_hasGain(f.type) ? f.gainDb : 0, size.height));
      final isSelected = i == selected;
      canvas.drawCircle(centre, isSelected ? 9 : 7,
          Paint()..color = f.enabled ? color : scheme.outline);
      canvas.drawCircle(
          centre,
          isSelected ? 9 : 7,
          Paint()
            ..color = scheme.surface
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
    }
  }

  @override
  bool shouldRepaint(covariant _EqResponsePainter old) =>
      !listEquals(pipeline, old.pipeline) ||
      !listEquals(correction, old.correction) ||
      !listEquals(nodes, old.nodes) ||
      selected != old.selected ||
      scheme != old.scheme ||
      active != old.active ||
      spectrum != old.spectrum;
}

/// The editing mode chips: Simple and Detailed (ten bands), 15, 31 and
/// Parametric.
class EqModePicker extends StatelessWidget implements EdgeToEdge {
  const EqModePicker(
      {super.key,
      required this.state,
      required this.detailed,
      required this.onChanged});
  final EqualizerState state;
  final bool detailed;

  /// Called with the new mode and whether the ten-band view is detailed.
  final void Function(EqMode mode, bool detailed) onChanged;

  @override
  Widget build(BuildContext context) {
    final mode = state.activeMode;
    Widget chip(String label, bool selected, VoidCallback onTap) => ChoiceChip(
        label: Text(label), selected: selected, onSelected: (_) => onTap());
    return ChipWrap(children: [
      chip('Simple', mode == EqMode.graphic && !detailed,
          () => onChanged(EqMode.graphic, false)),
      chip('10 bands', mode == EqMode.graphic && detailed,
          () => onChanged(EqMode.graphic, true)),
      chip('15 bands', mode == EqMode.graphic15,
          () => onChanged(EqMode.graphic15, detailed)),
      chip('31 bands', mode == EqMode.graphic31,
          () => onChanged(EqMode.graphic31, detailed)),
      chip('Parametric', mode == EqMode.parametric,
          () => onChanged(EqMode.parametric, detailed)),
    ]);
  }
}

/// Sliders for the 15- and 31-band layouts.
class EqDenseBands extends StatelessWidget {
  const EqDenseBands({super.key, required this.s, required this.state});
  final MusicSession s;
  final EqualizerState state;

  @override
  Widget build(BuildContext context) {
    final fifteen = state.activeMode == EqMode.graphic15;
    final layout = fifteen ? GraphicLayout.fifteen : GraphicLayout.thirtyOne;
    final gains = fifteen ? state.dense15 : state.dense31;
    return Column(children: [
      for (var i = 0; i < layout.centres.length; i++)
        _EqualizerBandControl(
            label: _frequencyLabel(layout.centres[i]),
            gain: gains[i],
            enabled: state.enabled,
            onChanged: (value) => s.equalizer.adjustDense(i, value)),
    ]);
  }
}

/// One editable card per parametric filter, plus add, import and export.
class EqParametricList extends StatelessWidget {
  const EqParametricList({super.key, required this.s, required this.state});
  final MusicSession s;
  final EqualizerState state;

  @override
  Widget build(BuildContext context) {
    final vm = s.equalizer;
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (state.parametric.isEmpty)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
                'No filters yet. Add one, double-tap the curve, or import a profile.',
                style: theme.textTheme.bodySmall)),
      for (final (i, f) in state.parametric.indexed)
        _ParametricFilterCard(
            key: ValueKey('eq-filter-$i'),
            index: i,
            filter: f,
            enabled: state.enabled,
            onChanged: (next) => vm.updateFilter(i, next),
            onRemove: () => vm.removeFilter(i)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.tonalIcon(
            onPressed: state.enabled &&
                    state.parametric.length < EqualizerViewModel.maxFilters
                ? () => vm.addFilter()
                : null,
            icon: PhosphorAssetIcon.fromMaterialIcon(Icons.add),
            label: const Text('Add filter')),
        TextButton(
            onPressed: () => _showImport(context, s),
            child: const Text('Import')),
        TextButton(
            onPressed: () => _showExport(context, s),
            child: const Text('Export')),
      ]),
    ]);
  }
}

class _ParametricFilterCard extends StatelessWidget {
  const _ParametricFilterCard(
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
    // Frequency slider works on a log scale: 0..1 maps to 20 Hz..20 kHz.
    final position = log(f.hz / 20) / log(1000);
    return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 4, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text('${index + 1}', style: theme.textTheme.labelLarge),
                    const SizedBox(width: 12),
                    DropdownButton<EqFilterType>(
                        value: f.type,
                        underline: const SizedBox.shrink(),
                        onChanged: enabled
                            ? (type) => onChanged(f.copyWith(
                                type: type,
                                q: type == EqFilterType.peak ? f.q : .7071))
                            : null,
                        items: [
                          for (final type in EqFilterType.values)
                            DropdownMenuItem(
                                value: type, child: Text(_eqTypeLabel(type)))
                        ]),
                    const Spacer(),
                    Switch(
                        value: f.enabled,
                        onChanged: enabled
                            ? (value) => onChanged(f.copyWith(enabled: value))
                            : null),
                    IconButton(
                        tooltip: 'Remove filter ${index + 1}',
                        onPressed: enabled ? onRemove : null,
                        icon: const PhosphorAssetIcon(name: 'trash')),
                  ]),
                  _labelledSlider(
                      context,
                      'Frequency',
                      _frequencyLabel(f.hz),
                      position,
                      0,
                      1,
                      on ? (v) => onChanged(f.copyWith(hz: 20 * pow(1000, v).toDouble())) : null),
                  if (_hasGain(f.type))
                    _labelledSlider(
                        context,
                        'Gain',
                        '${f.gainDb > 0 ? '+' : ''}${f.gainDb.toStringAsFixed(1)} dB',
                        f.gainDb,
                        -EqFilter.maxGainDb,
                        EqFilter.maxGainDb,
                        on
                            ? (v) => onChanged(
                                f.copyWith(gainDb: (v * 2).roundToDouble() / 2))
                            : null),
                  _labelledSlider(
                      context,
                      'Q',
                      f.q.toStringAsFixed(2),
                      log(f.q / EqFilter.minQ) / log(EqFilter.maxQ / EqFilter.minQ),
                      0,
                      1,
                      on
                          ? (v) => onChanged(f.copyWith(
                              q: EqFilter.minQ *
                                  pow(EqFilter.maxQ / EqFilter.minQ, v).toDouble()))
                          : null),
                ]))));
  }
}

Widget _labelledSlider(BuildContext context, String label, String value,
    double current, double min, double max, ValueChanged<double>? onChanged) {
  final theme = Theme.of(context);
  return Row(children: [
    SizedBox(width: 82, child: Text(label, style: theme.textTheme.bodySmall)),
    Expanded(
        child: Slider(
            value: current.clamp(min, max),
            min: min,
            max: max,
            semanticFormatterCallback: (_) => '$label $value',
            onChanged: onChanged)),
    SizedBox(
        width: 72,
        child: Text(value,
            textAlign: TextAlign.end, style: theme.textTheme.bodySmall)),
  ]);
}

Future<void> _showImport(BuildContext context, MusicSession s) async {
  final controller = TextEditingController();
  String? error;
  await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
          builder: (context, setState) => AppDialog(
                  title: const Text('Import a profile'),
                  content: SizedBox(
                      width: 480,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text(
                            'Paste Equalizer APO or AutoEQ ParametricEQ.txt text.'),
                        const SizedBox(height: 12),
                        TextField(
                            controller: controller,
                            minLines: 6,
                            maxLines: 12,
                            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                            decoration: InputDecoration(
                                border: const OutlineInputBorder(),
                                hintText:
                                    'Preamp: -6 dB\nFilter 1: ON PK Fc 105 Hz Gain 3 dB Q 0.7',
                                errorText: error)),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: () {
                          final message = s.equalizer.importText(controller.text);
                          if (message == null) {
                            Navigator.pop(context);
                          } else {
                            setState(() => error = message);
                          }
                        },
                        child: const Text('Import')),
                  ])));
  controller.dispose();
}

Future<void> _showExport(BuildContext context, MusicSession s) {
  final text = s.equalizer.exportText();
  return showDialog<void>(
      context: context,
      builder: (context) => AppDialog(
              title: const Text('Export'),
              content: SizedBox(
                  width: 480,
                  child: SelectableText(text,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12))),
              actions: [
                TextButton(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: text));
                      if (context.mounted) Navigator.pop(context);
                    },
                    child: const Text('Copy')),
                FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Done')),
              ]));
}

/// Bass and treble shelves, balance, width and crossfeed.
class EqToneSection extends StatelessWidget {
  const EqToneSection({super.key, required this.s, required this.state});
  final MusicSession s;
  final EqualizerState state;

  @override
  Widget build(BuildContext context) {
    final vm = s.equalizer;
    final on = state.enabled;
    String db(double v) => '${v > 0 ? '+' : ''}${v.toStringAsFixed(1)} dB';
    final stereo = state.stereo;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SectionTitle('Tone and space'),
      _labelledSlider(context, 'Bass', db(state.bassDb), state.bassDb, -12, 12,
          on ? (v) => vm.setBass((v * 2).roundToDouble() / 2) : null),
      _labelledSlider(context, 'Treble', db(state.trebleDb), state.trebleDb,
          -12, 12, on ? (v) => vm.setTreble((v * 2).roundToDouble() / 2) : null),
      _labelledSlider(
          context,
          'Balance',
          stereo.balance.abs() < .005
              ? 'Centre'
              : '${(stereo.balance.abs() * 100).round()}% ${stereo.balance < 0 ? 'L' : 'R'}',
          stereo.balance,
          -1,
          1,
          on ? (v) => vm.setStereo(stereo.copyWith(balance: (v * 20).roundToDouble() / 20)) : null),
      _labelledSlider(
          context,
          'Width',
          '${(stereo.width * 100).round()}%',
          stereo.width,
          0,
          2,
          on ? (v) => vm.setStereo(stereo.copyWith(width: (v * 20).roundToDouble() / 20)) : null),
      _labelledSlider(
          context,
          'Crossfeed',
          stereo.crossfeed < .005 ? 'Off' : '${(stereo.crossfeed * 100).round()}%',
          stereo.crossfeed,
          0,
          1,
          on ? (v) => vm.setStereo(stereo.copyWith(crossfeed: (v * 20).roundToDouble() / 20)) : null),
      Text(
          'Crossfeed blends a little of each side into the other, which makes '
          'hard-panned mixes easier on headphones.',
          style: Theme.of(context).textTheme.bodySmall),
    ]);
  }
}

/// Headphone correction for the current output (Feature.headphoneCorrection).
class EqCorrectionSection extends StatelessWidget {
  const EqCorrectionSection({super.key, required this.s, required this.state});
  final MusicSession s;
  final EqualizerState state;

  @override
  Widget build(BuildContext context) {
    final profile = state.correction;
    final output = state.output?.label ?? 'this output';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SectionTitle('Headphone correction'),
      Text(
          profile == null
              ? 'Flatten your headphones with a measured AutoEQ profile. '
                  'It applies to $output and sits under your own curve.'
              : '${profile.name} · ${profile.filters.length} filters on $output',
          style: Theme.of(context).textTheme.bodyMedium),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.tonal(
            onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => _AutoEqSearchDialog(s: s)),
            child: Text(profile == null ? 'Find your headphones' : 'Change')),
        if (profile != null)
          TextButton(
              onPressed: () => s.equalizer.setCorrection(null),
              child: const Text('Remove')),
      ]),
    ]);
  }
}

class _AutoEqSearchDialog extends StatefulWidget {
  const _AutoEqSearchDialog({required this.s});
  final MusicSession s;
  @override
  State<_AutoEqSearchDialog> createState() => _AutoEqSearchDialogState();
}

class _AutoEqSearchDialogState extends State<_AutoEqSearchDialog> {
  static final _repository = AutoEqRepository();
  final _query = TextEditingController();
  Timer? _debounce;
  List<AutoEqEntry> _results = const [];
  String? _error;
  bool _loading = false;
  String? _applying;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _search(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      setState(() {
        _loading = true;
        _error = null;
      });
      try {
        final results = await _repository.search(text);
        if (mounted) setState(() => _results = results);
      } catch (_) {
        if (mounted) {
          setState(() => _error = 'Could not reach AutoEQ. Check your connection.');
        }
      } finally {
        if (mounted) setState(() => _loading = false);
      }
    });
  }

  Future<void> _apply(AutoEqEntry entry) async {
    setState(() => _applying = entry.path);
    try {
      final profile = await _repository.profile(entry);
      widget.s.equalizer.setCorrection(profile);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          _applying = null;
          _error = 'That profile could not be loaded.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AppDialog(
          title: const Text('Headphone correction'),
          content: SizedBox(
              width: 480,
              height: 420,
              child: Column(children: [
                TextField(
                    controller: _query,
                    autofocus: true,
                    onChanged: _search,
                    decoration: const InputDecoration(
                        hintText: 'Model, e.g. HD 600 or AirPods Pro',
                        prefixIcon: Padding(
                            padding: EdgeInsets.all(12),
                            child: PhosphorAssetIcon(name: 'magnifying-glass', size: 20)))),
                const SizedBox(height: 8),
                if (_loading) const LinearProgressIndicator(),
                if (_error != null)
                  Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(_error!,
                          style: TextStyle(color: Theme.of(context).colorScheme.error))),
                Expanded(
                    child: ListView(children: [
                  for (final entry in _results)
                    ListTile(
                        title: Text(entry.name),
                        subtitle: Text('Measured by ${entry.source}'),
                        trailing: _applying == entry.path
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(strokeWidth: 2))
                            : null,
                        onTap: _applying == null ? () => _apply(entry) : null),
                ])),
                Text('Profiles: AutoEQ by Jaakko Pasanen (MIT), fetched from GitHub.',
                    style: Theme.of(context).textTheme.bodySmall),
              ])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close')),
          ]);
}
