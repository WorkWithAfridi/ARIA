part of '../../app/app.dart';

/// How much audio quality to ask for. [auto] streams high quality unless the
/// engine reports a metered connection.
enum StreamQuality { auto, high, dataSaver }

@immutable
class PreferencesState {
  final ThemeMode theme;
  final bool quality;
  final bool wifiOnly;
  final bool offline;
  final bool dynamicTheme;
  final StreamQuality streamQuality;

  /// Show the current song on the listener's Discord profile (desktop, off
  /// by default; docs/DISCORD_PRESENCE.md).
  final bool discordPresence;

  /// Discord shows only "Listening to ARIA", never the song.
  final bool discordHideTitles;

  /// Automatic, TV or Phone shell (docs/TV.md D1).
  final InterfaceMode interfaceMode;
  PreferencesState(
      {ThemeMode? theme,
      bool? quality,
      bool? wifiOnly,
      bool? offline,
      bool? dynamicTheme,
      StreamQuality? streamQuality,
      bool? discordPresence,
      bool? discordHideTitles,
      InterfaceMode? interfaceMode})
      : theme = theme ?? ThemeMode.dark,
        interfaceMode = interfaceMode ?? InterfaceMode.automatic,
        quality = quality ?? true,
        wifiOnly = wifiOnly ?? true,
        offline = offline ?? false,
        dynamicTheme = dynamicTheme ?? true,
        discordPresence = discordPresence ?? false,
        discordHideTitles = discordHideTitles ?? false,
        streamQuality = streamQuality ??
            (quality == false ? StreamQuality.dataSaver : StreamQuality.auto);
  PreferencesState copyWith(
          {ThemeMode? theme,
          bool? quality,
          bool? wifiOnly,
          bool? offline,
          bool? dynamicTheme,
          StreamQuality? streamQuality,
          bool? discordPresence,
          bool? discordHideTitles,
          InterfaceMode? interfaceMode}) =>
      PreferencesState(
          interfaceMode: interfaceMode ?? this.interfaceMode,
          theme: theme ?? this.theme,
          quality: quality ?? this.quality,
          wifiOnly: wifiOnly ?? this.wifiOnly,
          offline: offline ?? this.offline,
          dynamicTheme: dynamicTheme ?? this.dynamicTheme,
          discordPresence: discordPresence ?? this.discordPresence,
          discordHideTitles: discordHideTitles ?? this.discordHideTitles,
          streamQuality: streamQuality ??
              (quality == null
                  ? this.streamQuality
                  : quality
                      ? StreamQuality.high
                      : StreamQuality.dataSaver));
}

class PreferencesViewModel extends Cubit<PreferencesState> {
  PreferencesViewModel() : super(PreferencesState());
  void setTheme(ThemeMode value) => emit(state.copyWith(theme: value));
  void setDynamicTheme(bool value) => emit(state.copyWith(dynamicTheme: value));
  void setOffline(bool value) => emit(state.copyWith(offline: value));
  void setQuality(bool value) => emit(state.copyWith(quality: value));
  void setStreamQuality(StreamQuality value) => emit(state.copyWith(
      streamQuality: value, quality: value != StreamQuality.dataSaver));
  void setWifiOnly(bool value) => emit(state.copyWith(wifiOnly: value));
  void setDiscordPresence(bool value) =>
      emit(state.copyWith(discordPresence: value));
  void setDiscordHideTitles(bool value) =>
      emit(state.copyWith(discordHideTitles: value));
  void setInterfaceMode(InterfaceMode value) =>
      emit(state.copyWith(interfaceMode: value));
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
      dynamicTheme: data['dynamicTheme'] as bool?,
      discordPresence: data['discordPresence'] as bool?,
      discordHideTitles: data['discordHideTitles'] as bool?,
      interfaceMode: InterfaceMode.values
          .where((mode) => mode.name == data['interfaceMode'])
          .firstOrNull,
      streamQuality: _streamQuality(data)));

  static StreamQuality? _streamQuality(Map<String, dynamic> data) {
    final name = data['streamQuality'];
    for (final value in StreamQuality.values) {
      if (value.name == name) return value;
    }
    // Before the three-way setting, the switch meant high or standard.
    final quality = data['quality'];
    if (quality is bool) {
      return quality ? StreamQuality.auto : StreamQuality.dataSaver;
    }
    return null;
  }
}

typedef PreferencesCubit = PreferencesViewModel;
