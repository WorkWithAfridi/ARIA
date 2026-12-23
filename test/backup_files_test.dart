import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  String? answer;
  final asked = <Map<Object?, Object?>>[];

  setUp(() {
    dir = Directory.systemTemp.createTempSync('stillwave_backup');
    asked.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('stillwave/desktop'),
            (call) async {
      asked.add({'method': call.method, ...(call.arguments as Map)});
      return answer;
    });
    Features.debugUse(Features.only({Feature.desktopBackup}));
  });

  tearDown(() {
    Features.debugUse(null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('stillwave/desktop'), null);
    dir.deleteSync(recursive: true);
  });

  test('Windows saves and opens a backup through the file dialogs', () async {
    expect(BackupFiles.available, isTrue);
    answer = '${dir.path}${Platform.pathSeparator}backup.json';
    expect(await BackupFiles.save('stillwave-backup.json', '{"a":1}'), isTrue);
    expect(File(answer!).readAsStringSync(), '{"a":1}');
    expect(asked.single['save'], true);
    expect(asked.single['name'], 'stillwave-backup.json');
    expect(await BackupFiles.open(), '{"a":1}');
  });

  test('cancelling a dialog writes and reads nothing', () async {
    answer = null;
    expect(await BackupFiles.save('x.json', 'text'), isFalse);
    expect(await BackupFiles.open(), isNull);
  });

  test('without the feature there are no backup files', () {
    Features.debugUse(Features.only({}));
    expect(BackupFiles.available, isFalse);
  });
}
