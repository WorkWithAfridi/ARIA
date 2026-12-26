import 'dart:async';
import 'dart:convert';

import '../contracts/settings_store.dart';

/// Debounces encoding of feature snapshots and serializes writes to storage.
class SessionPersistence {
  SessionPersistence(this._store);

  final SettingsStore _store;
  Timer? _timer;
  String? _lastQueued;
  Future<void> _pending = Future.value();

  Future<Map<String, dynamic>?> read() async {
    final value = await _store.read();
    return value == null ? null : jsonDecode(value) as Map<String, dynamic>;
  }

  void markRestored(Map<String, Object> snapshot) {
    _lastQueued = jsonEncode(snapshot);
  }

  void schedule(Map<String, Object> Function() snapshot) {
    cancelScheduled();
    _timer = Timer(const Duration(milliseconds: 180), () {
      final value = jsonEncode(snapshot());
      if (value != _lastQueued) {
        unawaited(_write(value).catchError((Object _) {}));
      }
    });
  }

  Future<void> save(Map<String, Object> snapshot) {
    cancelScheduled();
    return _write(jsonEncode(snapshot));
  }

  void cancelScheduled() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _write(String value) async {
    _lastQueued = value;
    final write =
        _pending.catchError((Object _) {}).then((_) => _store.write(value));
    _pending = write;
    try {
      await write;
    } catch (_) {
      if (identical(_pending, write)) _lastQueued = null;
      rethrow;
    }
  }
}
