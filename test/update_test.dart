import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aria/main.dart';

String _sha(List<int> bytes) => crypto.sha256.convert(bytes).toString();

Map<String, Object?> _manifest({
  String version = '1.3.0',
  int build = 4,
  Map<String, Object?>? android,
  Map<String, Object?>? windows,
  Object? minSupported,
  int rollout = 100,
}) =>
    {
      'schema': 1,
      'version': version,
      'build': build,
      'tag': 'v$version',
      'notesUrl':
          'https://github.com/WorkWithAfridi/ARIA/releases/tag/v$version',
      'notes': '### Features\n- **ui:** a new [thing](https://x.y)\n',
      'minSupported': minSupported,
      'rollout': rollout,
      'android': android ??
          {
            'variants': {
              'universal': _asset('u.apk', 'u', versionCode: build),
              'arm64-v8a': _asset('a.apk', 'a', versionCode: 2000 + build),
              'armeabi-v7a': _asset('v.apk', 'v', versionCode: 1000 + build),
              'x86_64': _asset('x.apk', 'x', versionCode: 4000 + build),
            }
          },
      'windows': windows ??
          {
            'installer': _asset('setup.exe', 'setup'),
            'portable': _asset('p.zip', 'zip'),
          },
    };

Map<String, Object?> _asset(String name, String content, {int? versionCode}) =>
    {
      'url': 'https://github.com/o/r/releases/download/v1/$name',
      'sha256': _sha(utf8.encode(content)),
      'size': content.length,
      if (versionCode != null) 'versionCode': versionCode,
    };

/// The mock catalog, but online, so the session is allowed to check.
class _OnlineRepository extends MockMusicRepository {
  const _OnlineRepository();
  @override
  bool get isOnline => true;
}

class _FakeFeed extends ReleaseFeed {
  _FakeFeed(this.release);
  ReleaseInfo? release;
  int calls = 0;
  @override
  Future<ReleaseInfo?> latest() async {
    calls++;
    return release;
  }
}

class _FakeInstaller implements UpdateInstaller {
  _FakeInstaller({this.signed = false, this.info0, this.permission = true});
  final bool signed;
  AppInfo? info0;

  bool permission;
  final failuresController = StreamController<UpdateException>.broadcast();
  final log = <String>[];
  UpdateException? downloadError;
  Completer<void>? gate;

  @override
  bool get requiresSignedManifest => signed;
  @override
  Stream<UpdateException> get failures => failuresController.stream;
  @override
  Future<AppInfo> info() async =>
      info0 ?? const AppInfo(version: AppVersion(1, 2, 0), versionCode: 3);
  @override
  UpdateAsset? assetFor(ReleaseInfo release, AppInfo info) =>
      release.androidVariants['universal'];
  @override
  Future<String> download(UpdateAsset asset,
      {required bool wifiOnly,
      required void Function(int, int) onProgress}) async {
    log.add('download wifiOnly=$wifiOnly');
    onProgress(5, 10);
    await gate?.future;
    final error = downloadError;
    if (error != null) throw error;
    return '/tmp/${asset.fileName}';
  }

  @override
  void cancelDownload() => log.add('cancel');
  @override
  Future<bool> canInstall() async => permission;
  @override
  Future<void> openInstallSettings() async => log.add('settings');
  @override
  Future<void> install(String path) async => log.add('install $path');
  @override
  Future<void> openReleasePage(String url) async => log.add('page $url');
  @override
  Future<void> cleanup() async => log.add('cleanup');
}

ReleaseInfo _release(
        {String version = '1.3.0',
        bool signed = true,
        int rollout = 100,
        String? minSupported}) =>
    ReleaseInfo.tryParse(_manifest(
            version: version, rollout: rollout, minSupported: minSupported))!
        .withSigned(signed);

UpdateViewModel _vm(_FakeFeed feed, _FakeInstaller installer,
        {bool Function()? canCheck,
        bool wifi = true,
        DateTime Function()? clock,
        int bucket = 0}) =>
    UpdateViewModel(
        feed: feed,
        installer: installer,
        wifiOnly: () => wifi,
        canCheck: canCheck ?? () => true,
        clock: clock,
        bucket: bucket);

void main() {
  group('AppVersion', () {
    test('compares numbers, not text', () {
      expect(AppVersion.tryParse('1.10.0')! > AppVersion.tryParse('1.9.9')!,
          isTrue);
      expect(AppVersion.tryParse('2.0.0')! > AppVersion.tryParse('1.99.99')!,
          isTrue);
    });

    test('a pre-release ranks below its release', () {
      final beta = AppVersion.tryParse('2.0.0-beta.1')!;
      final stable = AppVersion.tryParse('2.0.0')!;
      expect(stable > beta, isTrue);
      expect(AppVersion.tryParse('2.0.0-beta.2')! > beta, isTrue);
      expect(
          AppVersion.tryParse('2.0.0-beta.10')! >
              AppVersion.tryParse('2.0.0-beta.9')!,
          isTrue);
      expect(AppVersion.tryParse('1.9.0')! > beta, isFalse);
    });

    test('ignores the build suffix and a leading v; rejects text', () {
      expect(AppVersion.tryParse('v1.2.0+3'), AppVersion.tryParse('1.2.0'));
      expect(AppVersion.tryParse('1.2'), isNull);
      expect(AppVersion.tryParse('latest'), isNull);
      expect(AppVersion.tryParse(null), isNull);
    });
  });

  group('manifest', () {
    test('reads every platform', () {
      final release = ReleaseInfo.tryParse(_manifest())!;
      expect(release.version, AppVersion.tryParse('1.3.0'));
      expect(release.androidVariants.keys,
          containsAll(['universal', 'arm64-v8a', 'armeabi-v7a', 'x86_64']));
      expect(release.windowsInstaller!.fileName, 'setup.exe');
      expect(release.windowsPortable!.fileName, 'p.zip');
    });

    test('drops assets that are not https or have a bad checksum', () {
      final release = ReleaseInfo.tryParse(_manifest(android: {
        'variants': {
          'universal': {
            'url': 'http://x/u.apk',
            'sha256': _sha([1])
          },
          'arm64-v8a': {'url': 'https://x/a.apk', 'sha256': 'nope'},
          'x86_64': _asset('x.apk', 'x', versionCode: 4004),
        }
      }, windows: const {}))!;
      expect(release.androidVariants.keys, ['x86_64']);
      expect(release.windowsInstaller, isNull);
    });

    test('ignores an unknown schema and garbage', () {
      expect(ReleaseInfo.tryParse({..._manifest(), 'schema': 2}), isNull);
      expect(ReleaseInfo.tryParse('nope'), isNull);
      expect(ReleaseInfo.tryParse({'schema': 1, 'version': 'x'}), isNull);
    });
  });

  group('Android variant', () {
    final release = ReleaseInfo.tryParse(_manifest())!;
    test('stays on the installed ABI', () {
      expect(pickAndroidAsset(release, 2003)!.fileName, 'a.apk');
      expect(pickAndroidAsset(release, 1003)!.fileName, 'v.apk');
      expect(pickAndroidAsset(release, 4003)!.fileName, 'x.apk');
      expect(pickAndroidAsset(release, 3)!.fileName, 'u.apk');
    });

    test('the TV APK takes only the tv asset', () {
      expect(pickAndroidAsset(release, 3, tv: true), isNull);
      final withTv = ReleaseInfo.tryParse(_manifest(android: {
        'variants': {
          'universal': {
            'url': 'https://x/u.apk',
            'sha256': '0' * 64,
            'size': 1,
            'versionCode': 4
          },
          'tv': {
            'url': 'https://x/t.apk',
            'sha256': '0' * 64,
            'size': 1,
            'versionCode': 4
          },
        }
      }))!;
      expect(pickAndroidAsset(withTv, 3, tv: true)!.fileName, 't.apk');
      expect(pickAndroidAsset(withTv, 3)!.fileName, 'u.apk');
      expect(pickAndroidAsset(withTv, 4, tv: true), isNull);
    });

    test('never offers the same or an older build', () {
      expect(pickAndroidAsset(release, 2004), isNull);
      expect(pickAndroidAsset(release, 2010), isNull);
      expect(pickAndroidAsset(release, 4), isNull);
    });

    test('nothing for an ABI the release lacks', () {
      final partial = ReleaseInfo.tryParse(_manifest(android: {
        'variants': {'universal': _asset('u.apk', 'u', versionCode: 4)}
      }))!;
      expect(pickAndroidAsset(partial, 2003), isNull);
    });
  });

  group('signature', () {
    // `{"schema":1,"version":"9.9.9"}` signed with the update key by openssl.
    const body = '{"schema":1,"version":"9.9.9"}';
    const signature =
        'emZ+o2owQuKex6MSbRzyUVhfq223T6U2GYw5ZBCEGHNxQJVf3qMLGcGWOGfeAh3PJ7aGpvXh69CWVqEvg+NxAg==';

    test('accepts the maintainer key and rejects any change', () async {
      final key = base64.decode(updatePublicKey);
      expect(
          await verifyManifestSignature(
              utf8.encode(body), base64.decode(signature), key),
          isTrue);
      expect(
          await verifyManifestSignature(
              utf8.encode(body.replaceFirst('9.9.9', '9.9.8')),
              base64.decode(signature),
              key),
          isFalse);
      expect(
          await verifyManifestSignature(
              utf8.encode(body), base64.decode(signature), List.filled(32, 7)),
          isFalse);
      expect(await verifyManifestSignature(utf8.encode(body), [1, 2, 3], key),
          isFalse);
    });
  });

  group('ReleaseFeed', () {
    test('a good manifest without a signature is unsigned', () async {
      final feed = ReleaseFeed(
          manifestUrl: 'https://x/update.json',
          client: MockClient((request) async =>
              request.url.path.endsWith('.sig')
                  ? http.Response('', 404)
                  : http.Response(jsonEncode(_manifest()), 200)));
      final release = await feed.latest();
      expect(release!.version.toString(), '1.3.0');
      expect(release.signed, isFalse);
    });

    test('a wrong signature does not count', () async {
      final feed = ReleaseFeed(
          manifestUrl: 'https://x/update.json',
          client: MockClient((request) async =>
              request.url.path.endsWith('.sig')
                  ? http.Response(base64.encode(List.filled(64, 1)), 200)
                  : http.Response(jsonEncode(_manifest()), 200)));
      expect((await feed.latest())!.signed, isFalse);
    });

    test('network errors and bad bodies give null', () async {
      expect(
          await ReleaseFeed(
                  client:
                      MockClient((_) async => throw const SocketException('x')))
              .latest(),
          isNull);
      expect(
          await ReleaseFeed(
                  client: MockClient((_) async => http.Response('nope', 200)))
              .latest(),
          isNull);
      expect(
          await ReleaseFeed(
              client: MockClient((_) async => http.Response('', 500))).latest(),
          isNull);
    });
  });

  group('UpdateViewModel', () {
    test('offers a newer release and shows the notice', () async {
      final vm = _vm(_FakeFeed(_release()), _FakeInstaller());
      await vm.check();
      expect(vm.state.phase, UpdatePhase.available);
      expect(vm.state.showNotice, isTrue);
      expect(vm.state.current, AppVersion.tryParse('1.2.0'));
    });

    test('is up to date for the same or an older release', () async {
      for (final version in ['1.2.0', '1.1.0']) {
        final vm = _vm(_FakeFeed(_release(version: version)), _FakeInstaller());
        await vm.check(manual: true);
        expect(vm.state.phase, UpdatePhase.upToDate, reason: version);
        expect(vm.state.showNotice, isFalse);
      }
    });

    test('later hides it, skip hides that version, a newer one returns',
        () async {
      final feed = _FakeFeed(_release());
      final vm = _vm(feed, _FakeInstaller());
      await vm.check();
      vm.later();
      expect(vm.state.showNotice, isFalse);
      vm.skip();
      await vm.check();
      expect(vm.state.showNotice, isFalse, reason: 'skipped 1.3.0');
      feed.release = _release(version: '1.4.0');
      await vm.check();
      expect(vm.state.showNotice, isTrue);
    });

    test('a manual check still shows a skipped version', () async {
      final vm = _vm(_FakeFeed(_release()), _FakeInstaller());
      await vm.check();
      vm.skip();
      await vm.check(manual: true);
      expect(vm.state.phase, UpdatePhase.available);
    });

    test('checks at most once a day and never when switched off', () async {
      var now = DateTime(2026, 12, 22, 9);
      final feed = _FakeFeed(_release());
      final vm = _vm(feed, _FakeInstaller(), clock: () => now);
      await vm.checkIfDue();
      await vm.checkIfDue();
      expect(feed.calls, 1);
      now = now.add(const Duration(hours: 23));
      await vm.checkIfDue();
      expect(feed.calls, 1);
      now = now.add(const Duration(hours: 2));
      await vm.checkIfDue();
      expect(feed.calls, 2);
      vm.setAutoCheck(false);
      now = now.add(const Duration(days: 3));
      await vm.checkIfDue();
      expect(feed.calls, 2);
    });

    test('does not check offline, but says so on a manual check', () async {
      final feed = _FakeFeed(_release());
      final vm = _vm(feed, _FakeInstaller(), canCheck: () => false);
      await vm.checkIfDue();
      expect(feed.calls, 0);
      await vm.check(manual: true);
      expect(vm.state.phase, UpdatePhase.failed);
      expect(feed.calls, 0);
    });

    test('a failed automatic check is silent', () async {
      final vm = _vm(_FakeFeed(null), _FakeInstaller());
      await vm.check();
      expect(vm.state.error, isNull);
      expect(vm.state.showNotice, isFalse);
      await vm.check(manual: true);
      expect(vm.state.phase, UpdatePhase.failed);
      expect(vm.state.error, isNotNull);
    });

    test('rollout keeps a release from installs outside its bucket', () async {
      final low =
          _vm(_FakeFeed(_release(rollout: 25)), _FakeInstaller(), bucket: 10);
      final high =
          _vm(_FakeFeed(_release(rollout: 25)), _FakeInstaller(), bucket: 60);
      await low.check();
      await high.check();
      expect(low.state.phase, UpdatePhase.available);
      expect(high.state.phase, UpdatePhase.upToDate);
      await high.check(manual: true);
      expect(high.state.phase, UpdatePhase.available);
    });

    test('minSupported makes the notice impossible to dismiss', () async {
      final vm =
          _vm(_FakeFeed(_release(minSupported: '1.2.5')), _FakeInstaller());
      await vm.check();
      expect(vm.state.mandatory, isTrue);
      vm.later();
      expect(vm.state.showNotice, isTrue);
    });

    test('Update downloads, then installs, following Wi-Fi only', () async {
      final installer = _FakeInstaller();
      final vm = _vm(_FakeFeed(_release()), installer, wifi: true);
      await vm.check();
      await vm.startUpdate();
      expect(installer.log, ['download wifiOnly=true', 'install /tmp/u.apk']);
      expect(vm.state.phase, UpdatePhase.installing);
    });

    test('shows progress while it downloads and can cancel', () async {
      final installer = _FakeInstaller()..gate = Completer<void>();
      final vm = _vm(_FakeFeed(_release()), installer);
      await vm.check();
      final running = vm.startUpdate();
      await Future<void>.delayed(Duration.zero);
      expect(vm.state.phase, UpdatePhase.downloading);
      expect(vm.state.progress, .5);
      vm.cancel();
      installer.downloadError =
          const UpdateException('cancelled', 'Download cancelled.');
      installer.gate!.complete();
      await running;
      expect(installer.log, contains('cancel'));
      expect(vm.state.phase, UpdatePhase.available);
    });

    test('metered network stops the download and offers mobile data', () async {
      final installer = _FakeInstaller()
        ..downloadError = const UpdateException('metered', 'On mobile data.');
      final vm = _vm(_FakeFeed(_release()), installer);
      await vm.check();
      await vm.startUpdate();
      expect(vm.state.phase, UpdatePhase.failed);
      expect(vm.state.metered, isTrue);
      installer.downloadError = null;
      await vm.retry(allowMetered: true);
      expect(installer.log, contains('download wifiOnly=false'));
      expect(vm.state.phase, UpdatePhase.installing);
    });

    test('asks for the install permission before installing', () async {
      final installer = _FakeInstaller(permission: false);
      final vm = _vm(_FakeFeed(_release()), installer);
      await vm.check();
      await vm.startUpdate();
      expect(vm.state.phase, UpdatePhase.ready);
      expect(vm.state.needsPermission, isTrue);
      expect(installer.log.any((l) => l.startsWith('install')), isFalse);
      await vm.openInstallSettings();
      installer.permission = true;
      await vm.install();
      expect(installer.log.last, 'install /tmp/u.apk');
      expect(vm.state.phase, UpdatePhase.installing);
    });

    test('declining the system prompt returns to Install', () async {
      final installer = _FakeInstaller();
      final vm = _vm(_FakeFeed(_release()), installer);
      await vm.check();
      await vm.startUpdate();
      installer.failuresController
          .add(const UpdateException('aborted', 'Cancelled'));
      await Future<void>.delayed(Duration.zero);
      expect(vm.state.phase, UpdatePhase.ready);
      expect(vm.state.error, isNull);
    });

    test('a build that cannot update itself opens the release page', () async {
      final installer = _FakeInstaller(
          info0: const AppInfo(
              version: AppVersion(1, 2, 0),
              versionCode: 3,
              unsupportedReason: 'Debug build'));
      final vm = _vm(_FakeFeed(_release()), installer);
      await vm.check();
      await vm.startUpdate();
      expect(installer.log.single, startsWith('page https://github.com/'));
    });

    test('an installer that needs a signed manifest refuses an unsigned one',
        () async {
      final installer = _FakeInstaller(signed: true);
      final vm = _vm(_FakeFeed(_release(signed: false)), installer);
      await vm.check();
      await vm.startUpdate();
      expect(installer.log.single, startsWith('page '));
      final signed =
          _vm(_FakeFeed(_release(signed: true)), installer..log.clear());
      await signed.check();
      await signed.startUpdate();
      expect(installer.log.first, startsWith('download'));
    });

    test('keeps the notice through a failed background check', () async {
      final feed = _FakeFeed(_release());
      final vm = _vm(feed, _FakeInstaller());
      await vm.check();
      feed.release = null;
      await vm.check();
      expect(vm.state.phase, UpdatePhase.available);
      expect(vm.state.showNotice, isTrue);
    });

    test('saves and restores only the settings', () async {
      final vm = _vm(_FakeFeed(_release()), _FakeInstaller(), bucket: 42);
      await vm.check();
      vm.skip();
      vm.setAutoCheck(false);
      final saved =
          jsonDecode(jsonEncode(vm.persisted)) as Map<String, dynamic>;
      expect(saved.keys,
          containsAll(['autoCheck', 'lastCheckAt', 'skipped', 'bucket']));
      final other = _vm(_FakeFeed(null), _FakeInstaller());
      other.restore(saved);
      expect(other.state.autoCheck, isFalse);
      expect(other.state.skipped, '1.3.0');
      expect(other.state.lastCheckAt, isNotNull);
      expect(other.bucket, 42);
      expect(other.state.phase, UpdatePhase.idle);
    });
  });

  group('Windows installer', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('sw-update-'));
    tearDown(() => dir.deleteSync(recursive: true));

    WindowsUpdateInstaller make(http.Client client,
            {List<List<String>>? started,
            List<String>? events,
            File? executable}) =>
        WindowsUpdateInstaller(
            client: client,
            directory: dir,
            executable: executable ?? File('${dir.path}/aria.exe'),
            beforeExit: () async => events?.add('save'),
            start: (path, args) async {
              started?.add([path, ...args]);
              events?.add('start');
              throw const ProcessException('x', [], 'fake', 0);
            },
            quit: () async => events?.add('quit'),
            packageInfo: () async => PackageInfo(
                appName: 'ARIA',
                packageName: 'x',
                version: '1.2.0',
                buildNumber: '3'));

    UpdateAsset assetOf(String content, {String name = 'setup.exe'}) =>
        UpdateAsset(
            url: 'https://x/$name',
            sha256: _sha(utf8.encode(content)),
            size: content.length);

    test('downloads, checks and keeps the verified file', () async {
      final progress = <int>[];
      final installer = make(MockClient.streaming((request, _) async =>
          http.StreamedResponse(Stream.value(utf8.encode('setup')), 200,
              contentLength: 5)));
      final path = await installer.download(assetOf('setup'),
          wifiOnly: true,
          onProgress: (received, total) => progress.add(received));
      expect(File(path).readAsStringSync(), 'setup');
      expect(progress.last, 5);
      expect(File('$path.part').existsSync(), isFalse);
    });

    test('a damaged download is deleted and reported', () async {
      final installer = make(MockClient.streaming((request, _) async =>
          http.StreamedResponse(Stream.value(utf8.encode('setuX')), 200)));
      await expectLater(
          installer.download(assetOf('setup'),
              wifiOnly: true, onProgress: (_, __) {}),
          throwsA(isA<UpdateException>()
              .having((e) => e.code, 'code', 'checksum')));
      expect(dir.listSync(), isEmpty);
    });

    test('resumes a partial download with a Range request', () async {
      File('${dir.path}/setup.exe.part').writeAsStringSync('set');
      String? range;
      final installer = make(MockClient.streaming((request, _) async {
        range = request.headers['Range'];
        return http.StreamedResponse(Stream.value(utf8.encode('up')), 206);
      }));
      final path = await installer.download(assetOf('setup'),
          wifiOnly: true, onProgress: (_, __) {});
      expect(range, 'bytes=3-');
      expect(File(path).readAsStringSync(), 'setup');
    });

    test('starts over when the server ignores Range', () async {
      File('${dir.path}/setup.exe.part').writeAsStringSync('junk!');
      final installer = make(MockClient.streaming((request, _) async =>
          http.StreamedResponse(Stream.value(utf8.encode('setup')), 200)));
      final path = await installer.download(assetOf('setup'),
          wifiOnly: true, onProgress: (_, __) {});
      expect(File(path).readAsStringSync(), 'setup');
    });

    test('a server error is reported', () async {
      final installer = make(MockClient.streaming((request, _) async =>
          http.StreamedResponse(const Stream.empty(), 404)));
      await expectLater(
          installer.download(assetOf('setup'),
              wifiOnly: true, onProgress: (_, __) {}),
          throwsA(isA<UpdateException>()));
    });

    test('installing saves, starts the silent setup with relaunch, then quits',
        () async {
      final started = <List<String>>[];
      final events = <String>[];
      final installer = make(MockClient((_) async => http.Response('', 500)),
          started: started, events: events);
      // The fake start fails, so only the order up to it is checked.
      await expectLater(
          installer.install('C:/u/setup.exe'), throwsA(isA<UpdateException>()));
      expect(events, ['save', 'start']);
      expect(started.single, [
        'C:/u/setup.exe',
        '/SILENT',
        '/SP-',
        '/SUPPRESSMSGBOXES',
        '/NORESTART',
        '/CLOSEAPPLICATIONS',
        '/RELAUNCH=1',
      ]);
      expect(events, isNot(contains('quit')),
          reason: 'a setup that did not start must not close the app');
    });

    test('a portable copy takes the ZIP and only reveals it', () async {
      final events = <String>[];
      final started = <List<String>>[];
      final installer = WindowsUpdateInstaller(
          client: MockClient((_) async => http.Response('', 500)),
          directory: dir,
          executable: File('${dir.path}/aria.exe'),
          beforeExit: () async => events.add('save'),
          start: (path, args) async {
            started.add([path, ...args]);
            throw const ProcessException('x', [], 'fake', 0);
          },
          quit: () async => events.add('quit'),
          packageInfo: () async => PackageInfo(
              appName: 's',
              packageName: 's',
              version: '1.2.0',
              buildNumber: '1'));
      final info = await installer.info();
      expect(info.portable, isTrue, reason: 'no unins000.exe next to the exe');
      final release = ReleaseInfo.tryParse(_manifest())!;
      expect(installer.assetFor(release, info)!.fileName, 'p.zip');
      expect(events, isEmpty);
    });

    test('an installed copy is told apart by its uninstaller', () async {
      File('${dir.path}/unins000.exe').writeAsStringSync('');
      final info =
          await make(MockClient((_) async => http.Response('', 500))).info();
      expect(info.portable, isFalse);
      final release = ReleaseInfo.tryParse(_manifest())!;
      expect(
          make(MockClient((_) async => http.Response('', 500)))
              .assetFor(release, info)!
              .fileName,
          'setup.exe');
    });

    test('cleanup removes leftovers', () async {
      File('${dir.path}/old.exe').writeAsStringSync('x');
      await make(MockClient((_) async => http.Response('', 500))).cleanup();
      expect(dir.listSync(), isEmpty);
    });
  });

  group('release notes', () {
    test('become plain headings and bullets', () {
      final lines = parseReleaseNotes(
          '### Features\n\n- **ui:** a new [thing](https://x.y) `code`\n- second\n');
      expect(lines.map((l) => (l.heading, l.text)), [
        (true, 'Features'),
        (false, 'ui: a new thing code'),
        (false, 'second'),
      ]);
    });

    test('sizes read naturally', () {
      expect(formatUpdateSize(0), '');
      expect(formatUpdateSize(900), '900 B');
      expect(formatUpdateSize(2048), '2 KB');
      expect(formatUpdateSize(12 * 1024 * 1024 + 400 * 1024), '12.4 MB');
    });
  });

  group('session', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('Home notice offers the update and starts it', (tester) async {
      final installer = _FakeInstaller();
      final session = MusicSession(
          persist: false,
          repository: const _OnlineRepository(),
          updateInstaller: installer,
          releaseFeed: _FakeFeed(_release()));
      addTearDown(session.dispose);
      await session.updates!.check();
      await tester.pumpWidget(
          MaterialApp(home: Scaffold(body: UpdateNotice(s: session))));
      expect(find.text('ARIA 1.3.0 is available'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('update-action')));
      await tester.pump();
      expect(installer.log.where((l) => l != 'cleanup'),
          ['download wifiOnly=true', 'install /tmp/u.apk']);
      expect(find.text('Installing ARIA 1.3.0'), findsOneWidget);
    });

    testWidgets('no notice when nothing is new or updates are off',
        (tester) async {
      final session = MusicSession(persist: false);
      addTearDown(session.dispose);
      expect(session.updates, isNull);
      await tester.pumpWidget(
          MaterialApp(home: Scaffold(body: UpdateNotice(s: session))));
      expect(find.byKey(const ValueKey('update-notice')), findsNothing);
    });
  });
}
