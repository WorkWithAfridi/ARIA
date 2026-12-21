part of '../../app/app.dart';

const _flatBands = <double>[0, 0, 0, 0, 0, 0, 0, 0, 0, 0];

/// How the curve is edited. [graphic] is the ten-band layout every version
/// had; the others need Feature.parametricEq.
enum EqMode { graphic, graphic15, graphic31, parametric }

/// A headphone correction curve (AutoEQ), remembered per output.
@immutable
class HeadphoneProfile {
  const HeadphoneProfile({required this.name, required this.filters});
  final String name;
  final List<EqFilter> filters;

  Map<String, Object> toMap() =>
      {'name': name, 'filters': [for (final f in filters) f.toMap()]};

  static HeadphoneProfile? fromMap(Object? raw) {
    if (raw is! Map || raw['name'] is! String) return null;
    final filters = _readFilters(raw['filters']);
    if (filters == null || filters.isEmpty) return null;
    return HeadphoneProfile(name: raw['name'] as String, filters: filters);
  }

  @override
  bool operator ==(Object other) =>
      other is HeadphoneProfile &&
      other.name == name &&
      listEquals(other.filters, filters);
  @override
  int get hashCode => Object.hash(name, Object.hashAll(filters));
}

List<EqFilter>? _readFilters(Object? raw, {int max = 32}) {
  if (raw is! List) return null;
  return [
    for (final item in raw.take(max))
      if (EqFilter.fromMap(item) case final EqFilter f) f
  ];
}

List<double>? _readGains(Object? raw, int length) {
  if (raw is! List || raw.length != length) return null;
  if (raw.any((n) => n is! num || !n.isFinite)) return null;
  return raw.cast<num>().map((n) => n.toDouble().clamp(-12.0, 12.0)).toList();
}

bool get _richEq => Features.current.has(Feature.parametricEq);

@immutable
class EqualizerState {
  final bool enabled;
  final String preset;

  /// Ten gains, one per [AudioEqualizerSettings.frequencies] band.
  final List<double> bands;
  final List<double> customBands;
  final double preampDb;
  final bool autoHeadroom;

  /// Level every track to the same loudness (on by default).
  final bool normalize;

  /// Mix both channels into each ear (accessibility).
  final bool mono;

  /// Held down on the EQ screen to hear the original sound; never saved.
  final bool comparing;

  /// Remember a preset for each output and switch when it changes.
  final bool perOutput;

  /// Output key ([AudioOutputDevice.key]) to preset name.
  final Map<String, String> outputPresets;
  final AudioOutputDevice? output;
  final Map<String, List<double>> savedPresets;
  final EqualizerProcessingStatus processingStatus;

  /// Editing mode; anything but [EqMode.graphic] needs Feature.parametricEq.
  final EqMode mode;
  final List<double> dense15, dense31;

  /// The parametric curve (up to [EqualizerViewModel.maxFilters] filters).
  final List<EqFilter> parametric;
  final double bassDb, trebleDb;

  /// Balance, width and crossfeed (mono stays in [mono]).
  final StereoSettings stereo;

  /// Output key to headphone correction; `default` when the output is unknown.
  final Map<String, HeadphoneProfile> corrections;

  /// Saved parametric and dense curves, by name.
  final Map<String, List<EqFilter>> savedCurves;

  /// The mode in effect: release builds without the flag stay on ten bands.
  EqMode get activeMode => _richEq ? mode : EqMode.graphic;

  HeadphoneProfile? get correction => _richEq &&
          Features.current.has(Feature.headphoneCorrection)
      ? corrections[output?.key ?? 'default'] ?? corrections['default']
      : null;

  /// The user's curve as filters, or null for the ten-band layout.
  List<EqFilter>? get curve => switch (activeMode) {
        EqMode.graphic => null,
        EqMode.graphic15 => GraphicLayout.fifteen.filters(dense15),
        EqMode.graphic31 => GraphicLayout.thirtyOne.filters(dense31),
        EqMode.parametric => parametric,
      };

  /// What the engine plays. Hold to compare is a level-matched A/B: the curve,
  /// tone, stereo and correction drop out, but normalization and the preamp
  /// (with its automatic headroom) stay, so the original is not simply
  /// louder. A louder version always sounds better, which hid what the EQ did.
  AudioEqualizerSettings get settings {
    final full = _settings;
    if (!comparing || !enabled) return full;
    return AudioEqualizerSettings(
        enabled: true,
        bands: List.filled(bands.length, 0.0),
        preampDb: full.effectivePreampDb,
        autoHeadroom: false,
        normalize: normalize,
        mono: mono,
        dsp: full.dsp);
  }

  AudioEqualizerSettings get _settings => AudioEqualizerSettings(
      enabled: enabled,
      bands: bands,
      preampDb: preampDb,
      autoHeadroom: autoHeadroom,
      normalize: normalize,
      mono: mono,
      curve: curve,
      correction: correction?.filters ?? const [],
      bassDb: _richEq ? bassDb : 0,
      trebleDb: _richEq ? trebleDb : 0,
      stereo: _richEq ? stereo : const StereoSettings(),
      dsp: Features.current.has(Feature.dspEngine));

  EqualizerState(
      {bool? enabled,
      String? preset,
      List<double>? bands,
      List<double>? customBands,
      this.preampDb = 0,
      this.autoHeadroom = true,
      this.normalize = true,
      this.mono = false,
      this.comparing = false,
      this.perOutput = true,
      Map<String, String> outputPresets = const {},
      this.output,
      Map<String, List<double>> savedPresets = const {},
      this.processingStatus = EqualizerProcessingStatus.idle,
      this.mode = EqMode.graphic,
      List<double>? dense15,
      List<double>? dense31,
      List<EqFilter> parametric = const [],
      this.bassDb = 0,
      this.trebleDb = 0,
      this.stereo = const StereoSettings(),
      Map<String, HeadphoneProfile> corrections = const {},
      Map<String, List<EqFilter>> savedCurves = const {}})
      : enabled = enabled ?? true,
        dense15 = List.unmodifiable(
            dense15 ?? List.filled(GraphicLayout.fifteen.centres.length, 0.0)),
        dense31 = List.unmodifiable(
            dense31 ?? List.filled(GraphicLayout.thirtyOne.centres.length, 0.0)),
        parametric = List.unmodifiable(parametric),
        corrections = Map.unmodifiable(corrections),
        savedCurves = Map.unmodifiable(savedCurves.map(
            (key, value) => MapEntry(key, List<EqFilter>.unmodifiable(value)))),
        preset = preset ?? 'Flat',
        bands = List.unmodifiable(bands ?? _flatBands),
        customBands = List.unmodifiable(customBands ?? _flatBands),
        outputPresets = Map.unmodifiable(outputPresets),
        savedPresets = Map.unmodifiable(savedPresets.map(
            (key, value) => MapEntry(key, List<double>.unmodifiable(value))));

  EqualizerState copyWith(
          {bool? enabled,
          String? preset,
          List<double>? bands,
          List<double>? customBands,
          double? preampDb,
          bool? autoHeadroom,
          bool? normalize,
          bool? mono,
          bool? comparing,
          bool? perOutput,
          Map<String, String>? outputPresets,
          AudioOutputDevice? output,
          Map<String, List<double>>? savedPresets,
          EqualizerProcessingStatus? processingStatus,
          EqMode? mode,
          List<double>? dense15,
          List<double>? dense31,
          List<EqFilter>? parametric,
          double? bassDb,
          double? trebleDb,
          StereoSettings? stereo,
          Map<String, HeadphoneProfile>? corrections,
          Map<String, List<EqFilter>>? savedCurves}) =>
      EqualizerState(
          enabled: enabled ?? this.enabled,
          preset: preset ?? this.preset,
          bands: bands ?? this.bands,
          customBands: customBands ?? this.customBands,
          preampDb: preampDb ?? this.preampDb,
          autoHeadroom: autoHeadroom ?? this.autoHeadroom,
          normalize: normalize ?? this.normalize,
          mono: mono ?? this.mono,
          comparing: comparing ?? this.comparing,
          perOutput: perOutput ?? this.perOutput,
          outputPresets: outputPresets ?? this.outputPresets,
          output: output ?? this.output,
          savedPresets: savedPresets ?? this.savedPresets,
          processingStatus: processingStatus ?? this.processingStatus,
          mode: mode ?? this.mode,
          dense15: dense15 ?? this.dense15,
          dense31: dense31 ?? this.dense31,
          parametric: parametric ?? this.parametric,
          bassDb: bassDb ?? this.bassDb,
          trebleDb: trebleDb ?? this.trebleDb,
          stereo: stereo ?? this.stereo,
          corrections: corrections ?? this.corrections,
          savedCurves: savedCurves ?? this.savedCurves);
}

class EqualizerViewModel extends Cubit<EqualizerState> {
  EqualizerViewModel() : super(EqualizerState());

  /// The built-in curves, first tuned for five bands and spread over ten.
  static final presets = <String, List<double>>{
    for (final entry in const <String, List<double>>{
      'Flat': [0, 0, 0, 0, 0],
      'Bass': [8, 5, 0, -2, -3],
      'Treble': [-3, -2, 0, 5, 8],
      'Vocal': [-2, 2, 6, 3, -1],
      'Jazz': [3, 1, -1, 2, 4],
      'Pop': [-1, 3, 4, 2, -1],
      'Rock': [5, 2, -1, 3, 5],
      'Electronic': [6, 3, -2, 2, 4],
      'Warm': [3, 2, 0, -1, -2],
      'Acoustic': [2, 1, 2, 3, 2],
    }.entries)
      entry.key: List<double>.unmodifiable(
          AudioEqualizerSettings.expandBands(entry.value))
  };

  static const maxSavedPresets = 20;
  static int get bandCount => AudioEqualizerSettings.frequencies.length;

  bool _known(String name) =>
      name == 'Custom' ||
      presets.containsKey(name) ||
      state.savedPresets.containsKey(name) ||
      state.savedCurves.containsKey(name);

  List<double>? _bandsFor(String name) => name == 'Custom'
      ? state.customBands
      : presets[name] ??
          state.savedPresets[name] ??
          (state.savedCurves[name] == null
              ? null
              : GraphicLayout.ten.sample(state.savedCurves[name]!));

  /// Remembers [name] for the current output when per-output presets are on.
  Map<String, String>? _rememberFor(String name) {
    final key = state.output?.key;
    if (!state.perOutput || key == null || state.outputPresets[key] == name) {
      return null;
    }
    return {...state.outputPresets, key: name};
  }

  void setEnabled(bool value) => emit(state.copyWith(enabled: value));

  void selectPreset(String name) {
    final saved = state.savedCurves[name];
    if (saved != null) {
      emit(state.copyWith(
          preset: name,
          mode: EqMode.parametric,
          parametric: saved,
          outputPresets: _rememberFor(name)));
      return;
    }
    if (!_known(name)) return;
    if (state.activeMode != EqMode.graphic) {
      // A ten-band preset carries over into the dense or parametric editor.
      final source = GraphicLayout.ten.filters(_bandsFor(name)!);
      emit(state.copyWith(
          preset: name,
          bands: _bandsFor(name),
          dense15: GraphicLayout.fifteen.sample(source),
          dense31: GraphicLayout.thirtyOne.sample(source),
          parametric: [for (final f in source) if (f.audible) f],
          outputPresets: _rememberFor(name)));
      return;
    }
    emit(state.copyWith(
        preset: name,
        bands: _bandsFor(name),
        outputPresets: _rememberFor(name)));
  }

  void adjustBand(int index, double value) {
    if (index < 0 || index >= state.bands.length || !value.isFinite) return;
    final bands = [...state.bands];
    bands[index] = value.clamp(-12, 12);
    emit(state.copyWith(
        bands: bands, preset: 'Custom', outputPresets: _rememberFor('Custom')));
  }

  /// Moves a group of adjacent bands by the same amount (the simple view
  /// shows ten bands as five pairs).
  void shiftBands(int start, int count, double delta) {
    if (!delta.isFinite || start < 0 || start + count > state.bands.length) {
      return;
    }
    final bands = [...state.bands];
    for (var i = start; i < start + count; i++) {
      bands[i] = (bands[i] + delta).clamp(-12.0, 12.0);
    }
    emit(state.copyWith(
        bands: bands, preset: 'Custom', outputPresets: _rememberFor('Custom')));
  }

  void saveCustom() =>
      emit(state.copyWith(customBands: state.bands, preset: 'Custom'));

  void setPreamp(double value) {
    if (value.isFinite) {
      emit(state.copyWith(
          preampDb:
              value.clamp(-12.0, AudioEqualizerSettings.maxPreampDb)));
    }
  }

  void setAutoHeadroom(bool value) => emit(state.copyWith(autoHeadroom: value));
  void setNormalize(bool value) => emit(state.copyWith(normalize: value));
  void setMono(bool value) => emit(state.copyWith(mono: value));
  void setPerOutput(bool value) {
    final key = state.output?.key;
    emit(state.copyWith(
        perOutput: value,
        outputPresets: value && key != null
            ? {...state.outputPresets, key: state.preset}
            : null));
  }

  /// Hold-to-compare: bypasses EQ and normalization while [value] is true.
  void setComparing(bool value) {
    if (state.comparing != value) emit(state.copyWith(comparing: value));
  }

  /// The audio output changed. Switches to the preset remembered for it.
  void setOutput(AudioOutputDevice device) {
    if (state.output == device) return;
    final remembered = state.outputPresets[device.key];
    final switchTo = state.perOutput &&
            remembered != null &&
            remembered != state.preset &&
            _known(remembered)
        ? remembered
        : null;
    emit(state.copyWith(
        output: device,
        preset: switchTo,
        bands: switchTo == null ? null : _bandsFor(switchTo)));
  }

  void setProcessingStatus(EqualizerProcessingStatus value) {
    if (state.processingStatus != value) {
      emit(state.copyWith(processingStatus: value));
    }
  }

  static const maxFilters = 16;

  /// Switches the editor. The sound carries over: the current curve is
  /// sampled into the new layout, or seeds the parametric list.
  void setMode(EqMode mode) {
    if (mode == state.mode) return;
    final current = state.settings.curve ??
        GraphicLayout.ten.filters(state.bands);
    emit(state.copyWith(
        mode: mode,
        dense15: mode == EqMode.graphic15
            ? GraphicLayout.fifteen.sample(current)
            : null,
        dense31: mode == EqMode.graphic31
            ? GraphicLayout.thirtyOne.sample(current)
            : null,
        parametric: mode == EqMode.parametric && state.parametric.isEmpty
            ? [for (final f in current) if (f.audible) f]
            : null,
        bands: mode == EqMode.graphic && state.mode != EqMode.graphic
            ? GraphicLayout.ten.sample(current)
            : null));
  }

  void adjustDense(int index, double value) {
    if (!value.isFinite) return;
    final fifteen = state.activeMode == EqMode.graphic15;
    final gains = [...(fifteen ? state.dense15 : state.dense31)];
    if (index < 0 || index >= gains.length) return;
    gains[index] = value.clamp(-12.0, 12.0);
    emit(state.copyWith(
        dense15: fifteen ? gains : null,
        dense31: fifteen ? null : gains,
        preset: 'Custom',
        outputPresets: _rememberFor('Custom')));
  }

  void setParametric(List<EqFilter> filters) => emit(state.copyWith(
      parametric: filters.take(maxFilters).toList(),
      preset: 'Custom',
      outputPresets: _rememberFor('Custom')));

  /// Adds a filter at [hz] (a flat peak unless [filter] says otherwise).
  void addFilter([EqFilter? filter]) {
    if (state.parametric.length >= maxFilters) return;
    setParametric([
      ...state.parametric,
      filter ?? const EqFilter(type: EqFilterType.peak, hz: 1000, q: 1)
    ]);
  }

  void updateFilter(int index, EqFilter filter) {
    if (index < 0 || index >= state.parametric.length) return;
    setParametric([...state.parametric]..[index] = filter.copyWith());
  }

  void removeFilter(int index) {
    if (index < 0 || index >= state.parametric.length) return;
    setParametric([...state.parametric]..removeAt(index));
  }

  /// Loads Equalizer APO / AutoEQ text into the parametric editor. Returns
  /// an error message, or null on success.
  String? importText(String text) {
    final parsed = ParametricEqText.parse(text, maxFilters: maxFilters);
    if (parsed == null) return 'No filters found in that text';
    emit(state.copyWith(
        mode: EqMode.parametric,
        parametric: parsed.filters,
        preset: 'Custom',
        outputPresets: _rememberFor('Custom'),
        preampDb: autoHeadroomPreamp(parsed.preampDb)));
    return null;
  }

  double autoHeadroomPreamp(double value) =>
      state.autoHeadroom ? state.preampDb : value.clamp(-12.0, AudioEqualizerSettings.maxPreampDb);

  /// The current curve as Equalizer APO text.
  String exportText() {
    final settings = state.settings;
    return ParametricEqText.format(
        settings.curve ?? GraphicLayout.ten.filters(state.bands),
        preampDb: settings.effectivePreampDb);
  }

  void setBass(double value) {
    if (value.isFinite) emit(state.copyWith(bassDb: value.clamp(-12.0, 12.0)));
  }

  void setTreble(double value) {
    if (value.isFinite) emit(state.copyWith(trebleDb: value.clamp(-12.0, 12.0)));
  }

  void setStereo(StereoSettings value) =>
      emit(state.copyWith(stereo: value.copyWith(mono: false)));

  /// Headphone correction for the current output; null removes it.
  void setCorrection(HeadphoneProfile? profile) {
    final key = state.output?.key ?? 'default';
    final next = {...state.corrections};
    if (profile == null) {
      next.remove(key);
    } else {
      next[key] = profile;
    }
    emit(state.copyWith(corrections: next));
  }

  /// Saves a parametric or dense curve under [input]. Returns an error.
  String? saveCurve(String input) {
    final name = input.trim();
    if (name.isEmpty || name.length > 40) {
      return 'Use a name between 1 and 40 characters';
    }
    if ([
      'Custom',
      ...presets.keys,
      ...state.savedPresets.keys,
      ...state.savedCurves.keys
    ].any((key) => key.toLowerCase() == name.toLowerCase())) {
      return 'That preset name is already in use';
    }
    if (state.savedPresets.length + state.savedCurves.length >=
        maxSavedPresets) {
      return 'You can save up to $maxSavedPresets presets';
    }
    final curve = state.settings.curve;
    if (curve == null) return savePreset(name);
    emit(state.copyWith(
        savedCurves: {...state.savedCurves, name: curve},
        preset: name,
        outputPresets: _rememberFor(name)));
    return null;
  }

  void reset() => emit(state.copyWith(
      bands: presets['Flat'],
      preset: 'Flat',
      preampDb: 0,
      autoHeadroom: true,
      dense15: List.filled(GraphicLayout.fifteen.centres.length, 0.0),
      dense31: List.filled(GraphicLayout.thirtyOne.centres.length, 0.0),
      parametric: const [],
      bassDb: 0,
      trebleDb: 0,
      stereo: const StereoSettings(),
      outputPresets: _rememberFor('Flat')));

  String? savePreset(String input) {
    final name = input.trim();
    if (name.isEmpty || name.length > 40) {
      return 'Use a name between 1 and 40 characters';
    }
    if (['Custom', ...presets.keys, ...state.savedPresets.keys]
        .any((key) => key.toLowerCase() == name.toLowerCase())) {
      return 'That preset name is already in use';
    }
    if (state.savedPresets.length >= maxSavedPresets) {
      return 'You can save up to $maxSavedPresets presets';
    }
    emit(state.copyWith(
        savedPresets: {...state.savedPresets, name: state.bands},
        preset: name,
        outputPresets: _rememberFor(name)));
    return null;
  }

  void deletePreset(String name) => emit(state.copyWith(
      savedPresets: {...state.savedPresets}..remove(name),
      savedCurves: {...state.savedCurves}..remove(name),
      outputPresets: {
        for (final entry in state.outputPresets.entries)
          if (entry.value != name) entry.key: entry.value
      },
      preset: state.preset == name ? 'Custom' : state.preset));

  /// Reads ten bands, or five from snapshots saved before the 10-band EQ.
  List<double>? _readBands(Object? raw) {
    if (raw is! List ||
        (raw.length != 5 && raw.length != bandCount) ||
        raw.any((n) => n is! num || !n.isFinite)) {
      return null;
    }
    final bands =
        raw.cast<num>().map((n) => n.toDouble().clamp(-12.0, 12.0)).toList();
    return bands.length == 5
        ? AudioEqualizerSettings.expandBands(bands)
        : bands;
  }

  Map<String, Object> get persisted => {
        'eq': state.enabled,
        'preset': state.preset,
        'bands': state.bands,
        'customBands': state.customBands,
        'preampDb': state.preampDb,
        'autoHeadroom': state.autoHeadroom,
        'equalizerPresets': state.savedPresets,
        'normalizeVolume': state.normalize,
        'monoAudio': state.mono,
        'perOutputEq': state.perOutput,
        'outputPresets': state.outputPresets,
        // docs/AUDIO.md: optional keys, ignored by older versions.
        'eqMode': state.mode.name,
        'eqDense15': state.dense15,
        'eqDense31': state.dense31,
        'eqParametric': [for (final f in state.parametric) f.toMap()],
        'eqBass': state.bassDb,
        'eqTreble': state.trebleDb,
        'eqStereo': state.stereo.toMap(),
        'eqCorrections': {
          for (final e in state.corrections.entries) e.key: e.value.toMap()
        },
        'eqCurves': {
          for (final e in state.savedCurves.entries)
            e.key: [for (final f in e.value) f.toMap()]
        },
      };

  void restore(Map<String, dynamic> data) {
    final saved = <String, List<double>>{};
    final rows = data['equalizerPresets'];
    if (rows is Map) {
      for (final entry in rows.entries.take(maxSavedPresets)) {
        final name = entry.key.toString().trim();
        final bands = _readBands(entry.value);
        if (name.isNotEmpty &&
            name.length <= 40 &&
            bands != null &&
            !['Custom', ...presets.keys]
                .any((key) => key.toLowerCase() == name.toLowerCase())) {
          saved[name] = bands;
        }
      }
    }
    final curves = <String, List<EqFilter>>{};
    final rawCurves = data['eqCurves'];
    if (rawCurves is Map) {
      for (final entry in rawCurves.entries.take(maxSavedPresets)) {
        final name = entry.key.toString().trim();
        final filters = _readFilters(entry.value, max: maxFilters);
        if (name.isNotEmpty &&
            name.length <= 40 &&
            filters != null &&
            !saved.containsKey(name) &&
            !['Custom', ...presets.keys]
                .any((key) => key.toLowerCase() == name.toLowerCase())) {
          curves[name] = filters;
        }
      }
    }
    final known = (String? name) =>
        name == 'Custom' ||
        presets.containsKey(name) ||
        saved.containsKey(name) ||
        curves.containsKey(name);
    final outputs = <String, String>{};
    final rawOutputs = data['outputPresets'];
    if (rawOutputs is Map) {
      for (final entry in rawOutputs.entries.take(50)) {
        final value = entry.value;
        if (value is String && known(value)) {
          outputs[entry.key.toString()] = value;
        }
      }
    }
    final name = data['preset'];
    final preamp = data['preampDb'];
    bool? flag(String key) => data[key] is bool ? data[key] as bool : null;
    double number(String key) => data[key] is num && (data[key] as num).isFinite
        ? (data[key] as num).toDouble().clamp(-12.0, 12.0)
        : 0;
    emit(state.copyWith(
        enabled: flag('eq'),
        preset: name is String && known(name) ? name : 'Flat',
        bands: _readBands(data['bands']),
        customBands: _readBands(data['customBands']),
        preampDb: preamp is num && preamp.isFinite
            ? preamp
                .toDouble()
                .clamp(-12.0, AudioEqualizerSettings.maxPreampDb)
            : 0,
        autoHeadroom: flag('autoHeadroom') ?? true,
        normalize: flag('normalizeVolume') ?? true,
        mono: flag('monoAudio') ?? false,
        perOutput: flag('perOutputEq') ?? true,
        outputPresets: outputs,
        savedPresets: saved,
        savedCurves: curves,
        mode: EqMode.values
                .where((m) => m.name == data['eqMode'])
                .firstOrNull ??
            EqMode.graphic,
        dense15: _readGains(
            data['eqDense15'], GraphicLayout.fifteen.centres.length),
        dense31: _readGains(
            data['eqDense31'], GraphicLayout.thirtyOne.centres.length),
        parametric: _readFilters(data['eqParametric'], max: maxFilters),
        bassDb: number('eqBass'),
        trebleDb: number('eqTreble'),
        stereo: _readStereo(data['eqStereo']),
        corrections: {
          if (data['eqCorrections'] case final Map raw)
            for (final e in raw.entries.take(50))
              if (HeadphoneProfile.fromMap(e.value) case final HeadphoneProfile p)
                e.key.toString(): p
        }));
  }

  StereoSettings _readStereo(Object? raw) {
    if (raw is! Map) return const StereoSettings();
    double value(String key, double fallback) =>
        raw[key] is num && (raw[key] as num).isFinite
            ? (raw[key] as num).toDouble()
            : fallback;
    return const StereoSettings().copyWith(
        balance: value('balance', 0),
        width: value('width', 1),
        crossfeed: value('crossfeed', 0));
  }
}

typedef EqualizerCubit = EqualizerViewModel;
