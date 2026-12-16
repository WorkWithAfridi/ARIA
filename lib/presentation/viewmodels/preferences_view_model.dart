part of '../../app/app.dart';

@immutable
class PreferencesState {
  final ThemeMode theme;
  final bool quality;
  final bool wifiOnly;
  final bool offline;
  PreferencesState(
      {ThemeMode? theme, bool? quality, bool? wifiOnly, bool? offline})
      : theme = theme ?? ThemeMode.light,
        quality = quality ?? true,
        wifiOnly = wifiOnly ?? true,
        offline = offline ?? false;
  PreferencesState copyWith(
          {ThemeMode? theme, bool? quality, bool? wifiOnly, bool? offline}) =>
      PreferencesState(
          theme: theme ?? this.theme,
          quality: quality ?? this.quality,
          wifiOnly: wifiOnly ?? this.wifiOnly,
          offline: offline ?? this.offline);
}

class PreferencesViewModel extends Cubit<PreferencesState> {
  PreferencesViewModel() : super(PreferencesState());
  void setTheme(ThemeMode value) => emit(state.copyWith(theme: value));
  void setOffline(bool value) => emit(state.copyWith(offline: value));
  void setQuality(bool value) => emit(state.copyWith(quality: value));
  void setWifiOnly(bool value) => emit(state.copyWith(wifiOnly: value));
  void restore(Map<String, dynamic> data) => emit(state.copyWith(
      theme: data['theme'] == null
          ? null
          : ThemeMode.values[(data['theme'] as int).clamp(0, 2)],
      offline: data['offline'] as bool?,
      quality: data['quality'] as bool?,
      wifiOnly: data['wifiOnly'] as bool?));
}

typedef PreferencesCubit = PreferencesViewModel;
