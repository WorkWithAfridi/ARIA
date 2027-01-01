import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../app/contracts/settings_store.dart';

class SharedPreferencesSettingsStore implements SettingsStore {
  const SharedPreferencesSettingsStore(this.key);

  final String key;

  @override
  Future<String?> read() async =>
      (await SharedPreferences.getInstance()).getString(key);

  @override
  Future<void> write(String value) async {
    await (await SharedPreferences.getInstance()).setString(key, value);
  }
}

class SharedPreferencesIntroStore implements IntroStore {
  const SharedPreferencesIntroStore();

  static const _chart = SharedPreferencesSettingsStore('aria.chartArtists');

  @override
  Future<({bool complete, int lastWhatsNewVersion})> readProgress() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      complete: (prefs.getInt('intro_version') ?? 0) >= 2 ||
          prefs.getBool('welcomed') == true,
      lastWhatsNewVersion: prefs.getInt('whats_new_version') ?? 0,
    );
  }

  @override
  Future<void> complete(int version, int whatsNewVersion) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('intro_version', version);
    await prefs.setBool('welcomed', true);
    await prefs.setInt('whats_new_version', whatsNewVersion);
  }

  @override
  Future<void> dismissWhatsNew(int version) async {
    await (await SharedPreferences.getInstance())
        .setInt('whats_new_version', version);
  }

  @override
  Future<String?> readChartCache() => _chart.read();

  @override
  Future<void> writeChartCache(String value) => _chart.write(value);
}

/// Inside another page's frame there is no onboarding and no "What's new": a
/// visitor came for a song (docs/WEB_EMBED.md). Nothing is marked as seen.
class EmbedIntroStore extends SharedPreferencesIntroStore {
  const EmbedIntroStore();

  @override
  Future<({bool complete, int lastWhatsNewVersion})> readProgress() async =>
      (complete: true, lastWhatsNewVersion: 1 << 30);
}

class SharedPreferencesProviderSecretStore implements ProviderSecretStore {
  const SharedPreferencesProviderSecretStore();

  static const _store = SharedPreferencesSettingsStore('aria.providerSecrets');

  @override
  Future<Map<String, String>> read() async {
    try {
      final raw = await _store.read();
      if (raw == null) return {};
      final data = jsonDecode(raw);
      return {
        if (data is Map)
          for (final entry in data.entries)
            if (entry.key is String && entry.value is String)
              entry.key as String: entry.value as String,
      };
    } catch (_) {
      return {};
    }
  }

  @override
  Future<void> write(Map<String, String> values) =>
      _store.write(jsonEncode(values));
}
