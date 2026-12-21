import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:stillwave/main.dart';

// Windows check: libmpv lists output devices and switches between them.
//
//   flutter test integration_test/windows_output_test.dart -d windows
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  initializePlatformRuntime();
  testWidgets('lists and selects audio devices', (tester) async {
    final engine = MpvAudioEngine();
    try {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1));
        final devices = engine.audioDevices;
        // ignore: avoid_print
        print('devices: ${devices.map((d) => '${d.id} | ${d.label}').toList()}');
        expect(devices.first, AudioDeviceChoice.auto);
        expect(devices.length, greaterThan(1), reason: 'a sound device');

        final outputs = <AudioOutputDevice>[];
        final sub = engine.outputs.listen(outputs.add);
        final change = engine.audioDeviceChanges.first;
        await engine.selectAudioDevice(devices[1].id);
        await change;
        expect(engine.selectedAudioDevice, devices[1].id);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(outputs, isNotEmpty);

        await engine.selectAudioDevice('does-not-exist');
        expect(engine.selectedAudioDevice, 'auto');
        await sub.cancel();
      });
    } finally {
      await tester.runAsync(engine.dispose);
    }
  });

  test('device names map to output kinds', () {
    expect(const AudioDeviceChoice('x', 'Headphones (Realtek)').output.kind,
        'wired');
    expect(const AudioDeviceChoice('x', 'Speakers (Realtek)').output.kind,
        'speaker');
    expect(const AudioDeviceChoice('x', 'Buds Pro').output.kind, 'bluetooth');
    expect(const AudioDeviceChoice('x', 'USB DAC').output.kind, 'usb');
    expect(const AudioDeviceChoice('x', 'LG Monitor').output.kind, 'other');
    expect(AudioDeviceChoice.auto.output.kind, 'speaker');
  });
}
