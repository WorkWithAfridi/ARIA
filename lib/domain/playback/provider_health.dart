part of '../domain.dart';

/// How each stream provider has been doing lately (docs/PROVIDERS.md §4.2).
///
/// Keeps the last [window] outcomes per provider and a cooldown after a
/// failure: 2 minutes, or 10 after a 403, doubled for each failure in a row
/// up to an hour. A success clears the cooldown. Persisted, so a provider
/// that broke stays down after a restart.
class ProviderHealth {
  ProviderHealth({DateTime Function()? clock, this.onChange})
      : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  void Function()? onChange;
  static const window = 20;
  static const _maxCooldown = Duration(hours: 1);
  final Map<String, _HealthRecord> _records = {};

  /// When [id] may be tried first again, or null when it is healthy.
  DateTime? coolingUntil(String id) {
    final until = _records[id]?.until;
    if (until == null || !until.isAfter(_clock())) return null;
    return until;
  }

  bool cooling(String id) => coolingUntil(id) != null;

  /// Share of recent attempts that played, or null before any.
  double? successRate(String id) {
    final outcomes = _records[id]?.outcomes;
    if (outcomes == null || outcomes.isEmpty) return null;
    return outcomes.where((ok) => ok).length / outcomes.length;
  }

  void recordSuccess(String id) {
    final record = _records.putIfAbsent(id, _HealthRecord.new);
    final wasCooling = record.until != null || record.streak > 0;
    record
      ..add(true)
      ..streak = 0
      ..until = null;
    if (wasCooling || record.outcomes.length == 1) onChange?.call();
  }

  void recordFailure(String id, {bool forbidden = false}) {
    final record = _records.putIfAbsent(id, _HealthRecord.new);
    record
      ..add(false)
      ..streak += 1;
    final base = forbidden ? 10 : 2;
    final minutes = base * (1 << min(record.streak - 1, 5));
    final cooldown = Duration(minutes: minutes) > _maxCooldown
        ? _maxCooldown
        : Duration(minutes: minutes);
    record.until = _clock().add(cooldown);
    onChange?.call();
  }

  /// Forgets everything about [id] (the listener reconfigured it).
  void reset(String id) {
    if (_records.remove(id) != null) onChange?.call();
  }

  Map<String, Object?> toJson() => {
        for (final entry in _records.entries) entry.key: entry.value.toJson(),
      };

  void restore(Object? data) {
    if (data is! Map) return;
    for (final entry in data.entries) {
      final record = _HealthRecord.tryParse(entry.value);
      if (entry.key is String && record != null) {
        _records[entry.key as String] = record;
      }
    }
  }
}

class _HealthRecord {
  final List<bool> outcomes = [];
  int streak = 0;
  DateTime? until;

  void add(bool ok) {
    outcomes.add(ok);
    if (outcomes.length > ProviderHealth.window) outcomes.removeAt(0);
  }

  Map<String, Object?> toJson() => {
        'o': outcomes.map((ok) => ok ? 1 : 0).toList(),
        if (streak > 0) 's': streak,
        if (until != null) 'u': until!.millisecondsSinceEpoch,
      };

  static _HealthRecord? tryParse(Object? row) {
    if (row is! Map) return null;
    final record = _HealthRecord();
    for (final value in (row['o'] as List? ?? const []).whereType<num>()) {
      record.add(value != 0);
    }
    final streak = row['s'], until = row['u'];
    if (streak is int) record.streak = streak;
    if (until is int) {
      record.until = DateTime.fromMillisecondsSinceEpoch(until);
    }
    return record;
  }
}
