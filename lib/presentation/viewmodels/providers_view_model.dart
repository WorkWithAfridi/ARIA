part of '../../app/app.dart';

/// A setting a provider needs before it can play (a server address, a user
/// name, a password).
@immutable
class ProviderField {
  const ProviderField(this.key, this.label,
      {this.hint = '', this.secret = false, this.optional = false});
  final String key, label, hint;

  /// Kept out of the `aria` blob and backups (docs/PROVIDERS.md §6).
  final bool secret;
  final bool optional;
}

/// A provider that needs setting up: a self-hosted instance or a server.
abstract interface class ConfigurableStreamProvider implements StreamProvider {
  List<ProviderField> get fields;
  bool get configured;
  void configure(Map<String, String> values);

  /// Reaches the provider with the current settings. Throws a
  /// [ProviderFailure] with a readable message when it cannot.
  Future<void> check();
}

/// Where one provider stands, for the Sources page.
enum ProviderStatus { working, cooling, needsSetup, off, remoteOff }

@immutable
class ProviderEntry {
  const ProviderEntry(
      {required this.id,
      required this.label,
      required this.kind,
      required this.enabled,
      required this.status,
      this.coolingUntil,
      this.successRate,
      this.fields = const []});
  final String id, label;
  final ProviderKind kind;
  final bool enabled;
  final ProviderStatus status;
  final DateTime? coolingUntil;
  final double? successRate;
  final List<ProviderField> fields;
}

@immutable
class ProvidersState {
  const ProvidersState(
      {this.order = const [],
      this.userOrdered = false,
      this.enabled = const {},
      this.automatic = true,
      this.pinned = const {},
      this.config = const {},
      this.remoteDisabled = const {},
      this.remoteOrder = const [],
      this.revision = 0});

  /// The listener's order of provider ids.
  final List<String> order;

  /// The listener moved something, so the remote order no longer applies.
  final bool userOrdered;
  final Map<String, bool> enabled;

  /// Providers cooling down after errors move to the end.
  final bool automatic;

  /// Song id → provider id the listener chose with "Always use this".
  final Map<String, String> pinned;

  /// Non-secret settings per provider (addresses, user names).
  final Map<String, Map<String, String>> config;

  /// The release manifest's kill switch (docs/PROVIDERS.md §4.5).
  final Set<String> remoteDisabled;
  final List<String> remoteOrder;

  /// Bumped when health changes, so the Sources page rebuilds.
  final int revision;

  ProvidersState copyWith(
          {List<String>? order,
          bool? userOrdered,
          Map<String, bool>? enabled,
          bool? automatic,
          Map<String, String>? pinned,
          Map<String, Map<String, String>>? config,
          Set<String>? remoteDisabled,
          List<String>? remoteOrder,
          int? revision}) =>
      ProvidersState(
          order: order ?? this.order,
          userOrdered: userOrdered ?? this.userOrdered,
          enabled: enabled ?? this.enabled,
          automatic: automatic ?? this.automatic,
          pinned: pinned ?? this.pinned,
          config: config ?? this.config,
          remoteDisabled: remoteDisabled ?? this.remoteDisabled,
          remoteOrder: remoteOrder ?? this.remoteOrder,
          revision: revision ?? this.revision);
}

/// The listener's music sources: which are on, their order, their settings
/// and how each is doing (docs/PROVIDERS.md §4.6).
class ProvidersViewModel extends Cubit<ProvidersState> {
  ProvidersViewModel(List<StreamProvider> providers,
      {DateTime Function()? clock, this.secrets})
      : providers = List.unmodifiable(providers),
        _clock = clock ?? DateTime.now,
        super(ProvidersState(order: [for (final p in providers) p.id])) {
    health = ProviderHealth(clock: _clock, onChange: _healthChanged);
  }

  final List<StreamProvider> providers;
  final DateTime Function() _clock;
  late final ProviderHealth health;

  /// Reads and writes passwords outside the `aria` blob. Null in tests.
  final ProviderSecretStore? secrets;
  Map<String, String> _secretValues = {};
  VoidCallback? onChanged;
  static const _pinLimit = 300;

  void _healthChanged() {
    if (isClosed) return;
    emit(state.copyWith(revision: state.revision + 1));
    onChanged?.call();
  }

  StreamProvider? provider(String id) =>
      providers.where((provider) => provider.id == id).firstOrNull;

  /// Catalog providers may play another recording, and yt-dlp needs tools
  /// the listener installs, so they start off.
  static bool defaultEnabled(StreamProvider provider) =>
      provider.kind != ProviderKind.catalog && provider.id != 'ytdlp';

  bool isEnabled(StreamProvider provider) =>
      state.enabled[provider.id] ?? defaultEnabled(provider);

  /// Ids in the order they are tried before health and pins.
  List<String> get orderedIds {
    final known = {for (final provider in providers) provider.id};
    final base = !state.userOrdered && state.remoteOrder.isNotEmpty
        ? state.remoteOrder
        : state.order;
    return [
      for (final id in base)
        if (known.contains(id)) id,
      for (final provider in providers)
        if (!base.contains(provider.id)) provider.id,
    ];
  }

  /// The providers to try for [song], best first.
  List<StreamProvider> orderFor(Song song) {
    final ordered = [
      for (final id in orderedIds)
        if (provider(id) case final provider?)
          if (provider.available &&
              isEnabled(provider) &&
              !state.remoteDisabled.contains(id))
            provider,
    ];
    if (state.automatic) {
      final healthy = ordered.where((p) => !health.cooling(p.id)).toList();
      final cooling = ordered.where((p) => health.cooling(p.id)).toList()
        ..sort((a, b) =>
            health.coolingUntil(a.id)!.compareTo(health.coolingUntil(b.id)!));
      ordered
        ..clear()
        ..addAll([...healthy, ...cooling]);
    }
    final pinned = state.pinned[song.id];
    if (pinned != null) {
      final index = ordered.indexWhere((p) => p.id == pinned);
      if (index > 0) ordered.insert(0, ordered.removeAt(index));
    }
    return ordered;
  }

  /// Every provider for the Sources page, in order.
  List<ProviderEntry> get entries => [
        for (final id in orderedIds)
          if (provider(id) case final provider?) _entry(provider),
      ];

  ProviderEntry _entry(StreamProvider provider) {
    final enabled = isEnabled(provider);
    final until = health.coolingUntil(provider.id);
    final status = state.remoteDisabled.contains(provider.id)
        ? ProviderStatus.remoteOff
        : provider is ConfigurableStreamProvider && !provider.configured
            ? ProviderStatus.needsSetup
            : !enabled || !provider.available
                ? ProviderStatus.off
                : until != null
                    ? ProviderStatus.cooling
                    : ProviderStatus.working;
    return ProviderEntry(
        id: provider.id,
        label: provider.label,
        kind: provider.kind,
        enabled: enabled,
        status: status,
        coolingUntil: until,
        successRate: health.successRate(provider.id),
        fields: provider is ConfigurableStreamProvider
            ? provider.fields
            : const []);
  }

  void _changed(ProvidersState next) {
    emit(next);
    onChanged?.call();
  }

  void setEnabled(String id, bool value) =>
      _changed(state.copyWith(enabled: {...state.enabled, id: value}));

  void setAutomatic(bool value) => _changed(state.copyWith(automatic: value));

  /// Moves [id] to [index] in the listener's order.
  void move(String id, int index) {
    final order = orderedIds..remove(id);
    order.insert(index.clamp(0, order.length), id);
    _changed(state.copyWith(order: order, userOrdered: true));
  }

  /// Back to the default order and switches.
  void resetOrder() => _changed(state.copyWith(
      order: [for (final provider in providers) provider.id],
      userOrdered: false,
      enabled: const {}));

  /// Plays [songId] from [providerId] from now on, or forgets the choice.
  void pin(String songId, String? providerId) {
    final pinned = {...state.pinned}..remove(songId);
    if (providerId != null) {
      pinned[songId] = providerId;
      while (pinned.length > _pinLimit) {
        pinned.remove(pinned.keys.first);
      }
    }
    _changed(state.copyWith(pinned: pinned));
  }

  String valueOf(String id, ProviderField field) => field.secret
      ? _secretValues['$id.${field.key}'] ?? ''
      : state.config[id]?[field.key] ?? '';

  /// Saves a provider's settings, secrets apart, and applies them.
  Future<void> configure(String id, Map<String, String> values) async {
    final target = provider(id);
    if (target is! ConfigurableStreamProvider) return;
    final plain = <String, String>{};
    for (final field in target.fields) {
      final value = values[field.key]?.trim() ?? '';
      if (field.secret) {
        if (value.isEmpty) {
          _secretValues.remove('$id.${field.key}');
        } else {
          _secretValues['$id.${field.key}'] = value;
        }
      } else if (value.isNotEmpty) {
        plain[field.key] = value;
      }
    }
    _apply(target, plain);
    health.reset(id);
    final enabled = {...state.enabled};
    if (target.configured && !enabled.containsKey(id)) enabled[id] = true;
    _changed(
        state.copyWith(config: {...state.config, id: plain}, enabled: enabled));
    await secrets?.write(_secretValues);
  }

  void _apply(ConfigurableStreamProvider target, Map<String, String> plain) {
    target.configure({
      ...plain,
      for (final field in target.fields)
        if (field.secret)
          field.key: _secretValues['${target.id}.${field.key}'] ?? '',
    });
  }

  /// Tries a provider's settings. Null when it answered, else why not.
  Future<String?> check(String id) async {
    final target = provider(id);
    if (target is! ConfigurableStreamProvider) return null;
    try {
      await target.check().timeout(const Duration(seconds: 12));
      health.recordSuccess(id);
      return null;
    } on ProviderFailure catch (error) {
      return error.message;
    } on TimeoutException {
      return 'No answer within 12 seconds.';
    } catch (error) {
      return sanitizeError(error);
    }
  }

  /// The release manifest's `providers` block.
  void applyRemote({Set<String>? disabled, List<String>? order}) {
    final nextDisabled = disabled ?? const <String>{};
    final nextOrder = order ?? const <String>[];
    if (setEquals(nextDisabled, state.remoteDisabled) &&
        listEquals(nextOrder, state.remoteOrder)) return;
    _changed(state.copyWith(
        remoteDisabled: Set.unmodifiable(nextDisabled),
        remoteOrder: List.unmodifiable(nextOrder)));
  }

  Map<String, Object> get persisted => {
        'providers': {
          'order': state.order,
          if (state.userOrdered) 'userOrdered': true,
          'enabled': state.enabled,
          'automatic': state.automatic,
          'pinned': state.pinned,
          'config': state.config,
          if (state.remoteDisabled.isNotEmpty)
            'remoteDisabled': state.remoteDisabled.toList(),
          if (state.remoteOrder.isNotEmpty) 'remoteOrder': state.remoteOrder,
          'health': health.toJson(),
        }
      };

  Future<void> restore(Map<String, dynamic> data) async {
    _secretValues = await secrets?.read() ?? {};
    final row = data['providers'];
    if (row is! Map) {
      _applyAll();
      return;
    }
    health.restore(row['health']);
    final config = <String, Map<String, String>>{};
    final rawConfig = row['config'];
    if (rawConfig is Map) {
      for (final entry in rawConfig.entries) {
        if (entry.key is String && entry.value is Map) {
          config[entry.key as String] = {
            for (final value in (entry.value as Map).entries)
              if (value.key is String && value.value is String)
                value.key as String: value.value as String,
          };
        }
      }
    }
    Map<String, T> typed<T>(Object? raw) => {
          if (raw is Map)
            for (final entry in raw.entries)
              if (entry.key is String && entry.value is T)
                entry.key as String: entry.value as T,
        };
    List<String> strings(Object? raw) =>
        [if (raw is List) ...raw.whereType<String>()];
    final order = strings(row['order']);
    emit(state.copyWith(
        order: order.isEmpty ? null : order,
        userOrdered: row['userOrdered'] == true,
        enabled: typed<bool>(row['enabled']),
        automatic: row['automatic'] != false,
        pinned: typed<String>(row['pinned']),
        config: config,
        remoteDisabled: strings(row['remoteDisabled']).toSet(),
        remoteOrder: strings(row['remoteOrder']),
        revision: state.revision + 1));
    _applyAll();
  }

  void _applyAll() {
    for (final provider in providers) {
      if (provider is ConfigurableStreamProvider) {
        _apply(provider, state.config[provider.id] ?? const {});
      }
    }
  }
}

/// Provider passwords, stored under their own preferences key so they never
/// reach the `aria` blob or a library backup.
class ProviderSecretStore {
  const ProviderSecretStore();
  static const _key = 'aria.providerSecrets';

  Future<Map<String, String>> read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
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

  Future<void> write(Map<String, String> values) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(values));
  }
}
