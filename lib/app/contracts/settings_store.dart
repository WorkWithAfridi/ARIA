/// Stores a feature's serialized settings under its own key.
abstract interface class SettingsStore {
  Future<String?> read();
  Future<void> write(String value);
}

abstract interface class IntroStore {
  Future<({bool complete, int lastWhatsNewVersion})> readProgress();
  Future<void> complete(int version, int whatsNewVersion);
  Future<void> dismissWhatsNew(int version);
  Future<String?> readChartCache();
  Future<void> writeChartCache(String value);
}

/// Provider credentials are stored separately from general settings snapshots.
abstract interface class ProviderSecretStore {
  Future<Map<String, String>> read();
  Future<void> write(Map<String, String> values);
}
