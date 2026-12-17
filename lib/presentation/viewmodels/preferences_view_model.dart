part of '../../app/app.dart';

@immutable
class PreferencesState {
  final ThemeMode theme;
  final bool quality;
  final bool wifiOnly;
  final bool offline;
  final bool dynamicTheme;
  PreferencesState(
      {ThemeMode? theme,
      bool? quality,
      bool? wifiOnly,
      bool? offline,
      bool? dynamicTheme})
      : theme = theme ?? ThemeMode.dark,
        quality = quality ?? true,
        wifiOnly = wifiOnly ?? true,
        offline = offline ?? false,
        dynamicTheme = dynamicTheme ?? true;
  PreferencesState copyWith(
          {ThemeMode? theme,
          bool? quality,
          bool? wifiOnly,
          bool? offline,
          bool? dynamicTheme}) =>
      PreferencesState(
          theme: theme ?? this.theme,
          quality: quality ?? this.quality,
          wifiOnly: wifiOnly ?? this.wifiOnly,
          offline: offline ?? this.offline,
          dynamicTheme: dynamicTheme ?? this.dynamicTheme);
}

class PreferencesViewModel extends Cubit<PreferencesState> {
  PreferencesViewModel() : super(PreferencesState());
  void setTheme(ThemeMode value) => emit(state.copyWith(theme: value));
  void setDynamicTheme(bool value) => emit(state.copyWith(dynamicTheme: value));
  void setOffline(bool value) => emit(state.copyWith(offline: value));
  void setQuality(bool value) => emit(state.copyWith(quality: value));
  void setWifiOnly(bool value) => emit(state.copyWith(wifiOnly: value));
  void restore(Map<String, dynamic> data) => emit(state.copyWith(
      // Pre-dynamic-theme installs persisted the old light default. Start those
      // installs in the new dark Expressive design once, while preserving a
      // user's selection after the appearance version has been written.
      theme: data['appearanceVersion'] == 1 && data['theme'] != null
          ? ThemeMode.values[(data['theme'] as int).clamp(0, 2)]
          : ThemeMode.dark,
      offline: data['offline'] as bool?,
      quality: data['quality'] as bool?,
      wifiOnly: data['wifiOnly'] as bool?,
      dynamicTheme: data['dynamicTheme'] as bool?));
}

typedef PreferencesCubit = PreferencesViewModel;
