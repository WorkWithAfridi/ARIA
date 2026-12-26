import 'dart:async';

import 'package:aria/app/contracts/settings_store.dart';
import 'package:aria/app/session/session_persistence.dart';
import 'package:flutter_test/flutter_test.dart';

class _Store implements SettingsStore {
  final writes = <String>[];
  final firstWrite = Completer<void>();
  bool pauseFirstWrite = false;

  @override
  Future<String?> read() async => writes.lastOrNull;

  @override
  Future<void> write(String value) async {
    writes.add(value);
    if (pauseFirstWrite && writes.length == 1) await firstWrite.future;
  }
}

void main() {
  testWidgets('bursts of changes build one snapshot with the latest state',
      (tester) async {
    final store = _Store();
    final persistence = SessionPersistence(store);
    var snapshotReads = 0;
    var value = 1;

    Map<String, Object> snapshot() {
      snapshotReads++;
      return {'value': value};
    }

    persistence.schedule(snapshot);
    await tester.pump(const Duration(milliseconds: 100));
    value = 2;
    persistence.schedule(snapshot);
    await tester.pump(const Duration(milliseconds: 100));
    expect(snapshotReads, 0);

    await tester.pump(const Duration(milliseconds: 80));
    expect(snapshotReads, 1);
    expect(store.writes, ['{"value":2}']);
  });

  test('a failed write releases the queue for the next save', () async {
    final store = _Store()..pauseFirstWrite = true;
    final persistence = SessionPersistence(store);
    final first = persistence.save({'value': 1});
    final failure = expectLater(first, throwsStateError);
    final second = persistence.save({'value': 2});

    await Future<void>.delayed(Duration.zero);
    expect(store.writes, ['{"value":1}']);
    store.firstWrite.completeError(StateError('write failed'));
    await failure;
    await second;
    expect(store.writes, ['{"value":1}', '{"value":2}']);
  });
}
