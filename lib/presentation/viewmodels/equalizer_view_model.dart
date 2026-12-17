part of '../../app/app.dart';

@immutable
class EqualizerState {
  final bool enabled;
  final String preset;
  final List<double> bands;
  final List<double> customBands;
  final double preampDb;
  final bool autoHeadroom;
  final Map<String, List<double>> savedPresets;
  final EqualizerProcessingStatus processingStatus;
  AudioEqualizerSettings get settings => AudioEqualizerSettings(
      enabled: enabled,
      bands: bands,
      preampDb: preampDb,
      autoHeadroom: autoHeadroom);
  EqualizerState(
      {bool? enabled,
      String? preset,
      List<double>? bands,
      List<double>? customBands,
      this.preampDb = 0,
      this.autoHeadroom = true,
      Map<String, List<double>> savedPresets = const {},
      this.processingStatus = EqualizerProcessingStatus.idle})
      : enabled = enabled ?? true,
        preset = preset ?? 'Flat',
        bands = List.unmodifiable(bands ?? const <double>[0, 0, 0, 0, 0]),
        customBands =
            List.unmodifiable(customBands ?? const <double>[0, 0, 0, 0, 0]),
        savedPresets = Map.unmodifiable(savedPresets.map(
            (key, value) => MapEntry(key, List<double>.unmodifiable(value))));
  EqualizerState copyWith(
          {bool? enabled,
          String? preset,
          List<double>? bands,
          List<double>? customBands,
          double? preampDb,
          bool? autoHeadroom,
          Map<String, List<double>>? savedPresets,
          EqualizerProcessingStatus? processingStatus}) =>
      EqualizerState(
          enabled: enabled ?? this.enabled,
          preset: preset ?? this.preset,
          bands: bands ?? this.bands,
          customBands: customBands ?? this.customBands,
          preampDb: preampDb ?? this.preampDb,
          autoHeadroom: autoHeadroom ?? this.autoHeadroom,
          savedPresets: savedPresets ?? this.savedPresets,
          processingStatus: processingStatus ?? this.processingStatus);
}

class EqualizerViewModel extends Cubit<EqualizerState> {
  EqualizerViewModel() : super(EqualizerState());
  static const presets = <String, List<double>>{
    'Flat': [0, 0, 0, 0, 0],
    'Bass': [8, 5, 0, -2, -3],
    'Treble': [-3, -2, 0, 5, 8],
    'Vocal': [-2, 2, 6, 3, -1],
    'Jazz': [3, 1, -1, 2, 4],
    'Pop': [-1, 3, 4, 2, -1],
    'Rock': [5, 2, -1, 3, 5],
    'Electronic': [6, 3, -2, 2, 4],
    'Warm': [3, 2, 0, -1, -2],
    'Acoustic': [2, 1, 2, 3, 2]
  };
  void setEnabled(bool value) => emit(state.copyWith(enabled: value));
  void selectPreset(String name) {
    if (name != 'Custom' &&
        !presets.containsKey(name) &&
        !state.savedPresets.containsKey(name)) return;
    emit(state.copyWith(
        preset: name,
        bands: name == 'Custom'
            ? state.customBands
            : presets[name] ?? state.savedPresets[name]));
  }

  void adjustBand(int index, double value) {
    if (index < 0 || index >= 5 || !value.isFinite) return;
    final bands = [...state.bands];
    bands[index] = value.clamp(-12, 12);
    emit(state.copyWith(bands: bands, preset: 'Custom'));
  }

  void saveCustom() =>
      emit(state.copyWith(customBands: state.bands, preset: 'Custom'));
  void setPreamp(double value) {
    if (value.isFinite) emit(state.copyWith(preampDb: value.clamp(-12.0, 0.0)));
  }

  void setAutoHeadroom(bool value) => emit(state.copyWith(autoHeadroom: value));
  void setProcessingStatus(EqualizerProcessingStatus value) {
    if (state.processingStatus != value)
      emit(state.copyWith(processingStatus: value));
  }

  void reset() => emit(state.copyWith(
      bands: presets['Flat'], preset: 'Flat', preampDb: 0, autoHeadroom: true));
  String? savePreset(String input) {
    final name = input.trim();
    if (name.isEmpty || name.length > 40)
      return 'Use a name between 1 and 40 characters';
    if (['Custom', ...presets.keys, ...state.savedPresets.keys]
        .any((key) => key.toLowerCase() == name.toLowerCase()))
      return 'That preset name is already in use';
    if (state.savedPresets.length >= 20) return 'You can save up to 20 presets';
    emit(state.copyWith(
        savedPresets: {...state.savedPresets, name: state.bands},
        preset: name));
    return null;
  }

  void deletePreset(String name) => emit(state.copyWith(
      savedPresets: {...state.savedPresets}..remove(name),
      preset: state.preset == name ? 'Custom' : state.preset));
  List<double>? _readBands(Object? raw) {
    if (raw is! List ||
        raw.length != 5 ||
        raw.any((n) => n is! num || !n.isFinite)) return null;
    return raw.cast<num>().map((n) => n.toDouble().clamp(-12.0, 12.0)).toList();
  }

  void restore(Map<String, dynamic> data) {
    final saved = <String, List<double>>{};
    final rows = data['equalizerPresets'];
    if (rows is Map) {
      for (final entry in rows.entries.take(20)) {
        final name = entry.key.toString().trim();
        final bands = _readBands(entry.value);
        if (name.isNotEmpty &&
            name.length <= 40 &&
            bands != null &&
            !['Custom', ...presets.keys]
                .any((key) => key.toLowerCase() == name.toLowerCase()))
          saved[name] = bands;
      }
    }
    final name = data['preset'];
    final preamp = data['preampDb'];
    emit(state.copyWith(
        enabled: data['eq'] is bool ? data['eq'] as bool : null,
        preset: name == 'Custom' ||
                presets.containsKey(name) ||
                saved.containsKey(name)
            ? name as String
            : 'Flat',
        bands: _readBands(data['bands']),
        customBands: _readBands(data['customBands']),
        preampDb: preamp is num && preamp.isFinite
            ? preamp.toDouble().clamp(-12.0, 0.0)
            : 0,
        autoHeadroom:
            data['autoHeadroom'] is bool ? data['autoHeadroom'] as bool : true,
        savedPresets: saved));
  }
}

typedef EqualizerCubit = EqualizerViewModel;
