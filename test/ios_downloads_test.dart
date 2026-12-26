import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aria/main.dart';

// iOS downloads (docs/IOS.md, Downloads D2): the host fetches in a background
// URLSession; naming and file questions stay in Dart.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('aria/downloads-test');
  late Directory folder;
  late List<MethodCall> calls;
  Map<String, String> recovered = {};

  setUp(() {
    folder = Directory.systemTemp.createTempSync('aria-ios-downloads-');
    calls = [];
    recovered = {};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'download':
          final path = (call.arguments as Map)['path'] as String;
          File(path).writeAsBytesSync([1, 2, 3]);
          return File(path).uri.toString();
        case 'recovered':
          return recovered;
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    folder.deleteSync(recursive: true);
  });

  IosDownloads downloads() => IosDownloads(folder: folder, channel: channel);

  test('the host saves into the container under the desktop name', () async {
    final uri = await downloads().invokeMethod<String>('download', {
      'id': 'abc',
      'url': 'https://example.com/a',
      'title': 'A: Song?',
      'artist': 'Some/One',
      'container': 'webm',
      'wifiOnly': true,
    });
    final sent = calls.single.arguments as Map;
    expect(sent['path'], '${folder.path}/Some_One - A_ Song_ [abc].webm');
    expect(sent['wifiOnly'], isTrue);
    expect(sent['url'], 'https://example.com/a');
    expect(Uri.parse(uri!).toFilePath(), sent['path']);
  });

  test('file questions are answered in Dart, not by the host', () async {
    final file = File('${folder.path}/x.m4a')..writeAsBytesSync([1, 2]);
    final ios = downloads();
    final uri = file.uri.toString();
    expect(await ios.invokeMethod<bool>('exists', {'uri': uri}), isTrue);
    expect(await ios.invokeMethod<int>('size', {'uri': uri}), 2);
    expect(await ios.invokeMethod<bool>('delete', {'uri': uri}), isTrue);
    expect(calls, isEmpty);
  });

  test('a download finished after the app was ended is adopted on restore',
      () async {
    final done = File('${folder.path}/late.webm')..writeAsBytesSync([1]);
    Features.debugUse(Features.resolve(TargetPlatform.iOS, preview: true));
    addTearDown(() => Features.debugUse(null));
    recovered = {'late': done.uri.toString(), 'lost': 'file:///nowhere.webm'};
    final vm = DownloadsViewModel(ChannelDownloadsGateway(downloads()));
    addTearDown(vm.close);
    await vm.restore(const {});
    expect(vm.state.files, {'late': done.uri.toString()});
    expect(vm.state.completed, {'late'});
  });
}
