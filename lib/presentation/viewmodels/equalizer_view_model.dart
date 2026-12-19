part of '../../app/app.dart';

const _flatBands = <double>[0, 0, 0, 0, 0, 0, 0, 0, 0, 0];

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

  AudioEqualizerSettings get settings => AudioEqualizerSettings(
      enabled: enabled && !comparing,
      bands: bands,
      preampDb: preampDb,
      autoHeadroom: autoHeadroom,
      normalize: normalize && !comparing,
      mono: mono);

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
      this.processingStatus = EqualizerProcessingStatus.idle})
      : enabled = enabled ?? true,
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
          EqualizerProcessingStatus? processingStatus}) =>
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
          processingStatus: processingStatus ?? this.processingStatus);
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
      state.savedPresets.containsKey(name);

  List<double>? _bandsFor(String name) => name == 'Custom'
      ? state.customBands
      : presets[name] ?? state.savedPresets[name];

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
    if (!_known(name)) return;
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

  void reset() => emit(state.copyWith(
      bands: presets['Flat'],
      preset: 'Flat',
      preampDb: 0,
      autoHeadroom: true,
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
    final known = (String? name) =>
        name == 'Custom' || presets.containsKey(name) || saved.containsKey(name);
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
        savedPresets: saved));
  }
}

typedef EqualizerCubit = EqualizerViewModel;
