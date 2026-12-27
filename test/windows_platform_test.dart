import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aria/main.dart';

const _name = 'aria/desktop';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => Features.debugUse(null));

  test('launch arguments become widget commands', () {
    final commands = DesktopPlatform.parseLaunchArguments(
        ['--open=search', '--command=shuffleLiked', '--other', '--open=']);
    expect(commands.map((c) => c.type), ['open', 'shuffleLiked']);
    expect(commands.first.args['target'], 'search');
  });

  test('the first launch arguments are handed out once', () async {
    final platform = DesktopPlatform(channel: const MethodChannel('x/test'));
    platform.setLaunchArguments(['--open=downloads']);
    expect((await platform.takePending()).single.args['target'], 'downloads');
    expect(await platform.takePending(), isEmpty);
  });

  group('integration', () {
    final calls = <MethodCall>[];

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel(_name), (call) async {
        calls.add(call);
        return null;
      });
      Features.debugUse(Features.only({
        Feature.systemMediaControls,
        Feature.trayPlayback,
        Feature.jumpList
      }));
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel(_name), null);
    });

    Future<void> fromNative(String method, Object? arguments) async {
      final data = const StandardMethodCodec()
          .encodeMethodCall(MethodCall(method, arguments));
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(_name, data, (_) {});
    }

    test('sends the song once per change, not per tick', () async {
      final s = MusicSession(persist: false);
      final platform = DesktopPlatform();
      final integration = WindowsIntegration(s, platform)..start();
      await Future<void>.delayed(Duration.zero);
      final startup = calls.where((c) => c.method == 'media').length;
      expect(startup, greaterThanOrEqualTo(1));
      expect(calls.any((c) => c.method == 'tray'), isTrue);
      expect(
          calls
              .where((c) => c.method == 'jumpList')
              .map((c) => (c.arguments as Map)['enabled']),
          [true]);

      s.toggle();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final afterToggle = calls.where((c) => c.method == 'media').toList();
      expect(afterToggle.length, greaterThan(startup));
      expect((afterToggle.last.arguments as Map)['playing'], s.playing);

      final before = afterToggle.length;
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      expect(calls.where((c) => c.method == 'media').length, before,
          reason: 'position ticks must not reach the shell');
      await integration.dispose();
      s.dispose();
    });

    test('the notch player gets shuffle, repeat, like and volume', () async {
      Features.debugUse(Features.only({
        Feature.systemMediaControls,
        Feature.notchPlayer,
      }));
      final s = MusicSession(persist: false);
      final platform = DesktopPlatform();
      final integration = WindowsIntegration(s, platform)..start();
      await Future<void>.delayed(Duration.zero);
      final notch = calls.where((c) => c.method == 'notch').single;
      expect(notch.arguments, {'enabled': true, 'anyScreen': false});
      Map<Object?, Object?> last() =>
          calls.where((c) => c.method == 'media').last.arguments as Map;
      expect(last()['songId'], s.current.id);
      expect(last()['repeat'], s.repeatMode.name);

      s.setShuffle(!s.shuffle);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(last()['shuffle'], s.shuffle);

      s.like(s.current);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(last()['liked'], s.liked);

      await fromNative('volume', 0.4);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(desktopController.volume, closeTo(0.4, 1e-9));
      expect(last()['volume'], closeTo(0.4, 1e-9));

      desktopController.setNotchAnyScreen(true);
      await Future<void>.delayed(Duration.zero);
      expect(calls.where((c) => c.method == 'notch').last.arguments,
          {'enabled': true, 'anyScreen': true});
      desktopController
        ..setNotchAnyScreen(false)
        ..setVolume(1);
      await integration.dispose();
      s.dispose();
    });

    test('media keys and the tray drive playback', () async {
      final s = MusicSession(persist: false);
      final platform = DesktopPlatform();
      final integration = WindowsIntegration(s, platform)..start();
      final first = s.current.id;
      await fromNative('button', 'next');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(s.current.id, isNot(first));
      await fromNative('tray', 'previous');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(s.current.id, first);
      final playing = s.playing;
      await fromNative('button', playing ? 'pause' : 'play');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(s.playing, !playing);
      await integration.dispose();
      s.dispose();
    });
  });
}
