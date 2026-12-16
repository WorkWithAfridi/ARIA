part of '../../app/app.dart';

@immutable
class EqualizerState {
  final bool enabled;
  final String preset;
  final List<double> bands;
  final List<double> customBands;
  EqualizerState(
      {bool? enabled,
      String? preset,
      List<double>? bands,
      List<double>? customBands})
      : enabled = enabled ?? true,
        preset = preset ?? 'Flat',
        bands = List.unmodifiable(bands ?? const <double>[0, 0, 0, 0, 0]),
        customBands =
            List.unmodifiable(customBands ?? const <double>[0, 0, 0, 0, 0]);
  EqualizerState copyWith(
          {bool? enabled,
          String? preset,
          List<double>? bands,
          List<double>? customBands}) =>
      EqualizerState(
          enabled: enabled ?? this.enabled,
          preset: preset ?? this.preset,
          bands: bands ?? this.bands,
          customBands: customBands ?? this.customBands);
}

class EqualizerViewModel extends Cubit<EqualizerState> {
  EqualizerViewModel() : super(EqualizerState());
  static const presets = <String, List<double>>{
    'Flat': [0, 0, 0, 0, 0],
    'Bass': [8, 5, 0, -2, -3],
    'Treble': [-3, -2, 0, 5, 8],
    'Vocal': [-2, 2, 6, 3, -1],
    'Jazz': [3, 1, -1, 2, 4],
    'Pop': [-1, 3, 4, 2, -1]
  };
  void setEnabled(bool value) => emit(state.copyWith(enabled: value));
  void selectPreset(String name) {
    if (name != 'Custom' && !presets.containsKey(name)) return;
    emit(state.copyWith(
        preset: name,
        bands: name == 'Custom' ? state.customBands : presets[name]));
  }

  void adjustBand(int index, double value) {
    final bands = [...state.bands];
    bands[index] = value.clamp(-12, 12);
    emit(state.copyWith(bands: bands, preset: 'Custom'));
  }

  void saveCustom() =>
      emit(state.copyWith(customBands: state.bands, preset: 'Custom'));
  void restore(Map<String, dynamic> data) {
    List<double>? bands(String key) =>
        data[key] is List && (data[key] as List).length == 5
            ? (data[key] as List)
                .map((n) => (n as num).toDouble().clamp(-12.0, 12.0))
                .toList()
            : null;
    final name = data['preset'] as String?;
    emit(state.copyWith(
        enabled: data['eq'] as bool?,
        preset: name == 'Custom' || presets.containsKey(name) ? name : 'Flat',
        bands: bands('bands'),
        customBands: bands('customBands')));
  }
}

typedef EqualizerCubit = EqualizerViewModel;
