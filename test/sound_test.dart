import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('five-band curves spread over ten bands on a log scale', () {
    final bands = AudioEqualizerSettings.expandBands([8, 5, 0, -2, -3]);
    expect(bands, hasLength(10));
    expect(bands.first, 8, reason: '31 Hz sits below the old 60 Hz band');
    expect(bands[1], 8, reason: '62 Hz is about the old 60 Hz band');
    expect(bands[5], 0, reason: '1 kHz is an old band centre');
    expect(bands.last, -3);
    expect(AudioEqualizerSettings.gainAt(bands, 1000), 0);
    expect(
        AudioEqualizerSettings.gainAt([0, 0, 0, 0, 0, 0, 0, 0, 0, 0], 440), 0);
  });

  test('normalization brings loud tracks down and quiet ones up, bounded', () {
    expect(AudioEqualizerSettings.normalizationGainDb(null), 0);
    expect(AudioEqualizerSettings.normalizationGainDb(double.nan), 0);
    expect(AudioEqualizerSettings.normalizationGainDb(4.5), -4.5);
    expect(AudioEqualizerSettings.normalizationGainDb(-3), 3);
    expect(AudioEqualizerSettings.normalizationGainDb(-30), 6);
    expect(AudioEqualizerSettings.normalizationGainDb(30), -12);
  });

  test('presets are remembered per output and follow it', () async {
    final vm = EqualizerViewModel();
    vm.setOutput(const AudioOutputDevice('speaker'));
    vm.selectPreset('Treble');
    vm.setOutput(const AudioOutputDevice('bluetooth', 'Buds'));
    expect(vm.state.preset, 'Treble', reason: 'nothing remembered yet');
    vm.selectPreset('Bass');
    vm.setOutput(const AudioOutputDevice('speaker'));
    expect(vm.state.preset, 'Treble');
    expect(vm.state.bands, EqualizerViewModel.presets['Treble']);
    vm.setOutput(const AudioOutputDevice('bluetooth', 'Buds'));
    expect(vm.state.preset, 'Bass');

    vm.setPerOutput(false);
    vm.setOutput(const AudioOutputDevice('speaker'));
    expect(vm.state.preset, 'Bass', reason: 'switching is off');
    await vm.close();
  });

  test('hold to compare drops the curve but keeps the level, without saving',
      () async {
    final vm = EqualizerViewModel()..selectPreset('Rock');
    final eq = vm.state.settings;
    vm.setComparing(true);
    final original = vm.state.settings;
    expect(original.bands.every((b) => b == 0), isTrue);
    expect(AfChain.build(original), isEmpty);
    expect(original.normalize, isTrue);
    expect(original.effectivePreampDb, closeTo(eq.effectivePreampDb, 1e-9));
    expect(AfChain.gainDb(original, 4), closeTo(AfChain.gainDb(eq, 4), 1e-9));
    expect(vm.state.enabled, isTrue);
    expect(vm.state.bands, EqualizerViewModel.presets['Rock']);
    vm.setComparing(false);
    expect(vm.state.settings, eq);
    await vm.close();
  });

  test('simple view moves band pairs together', () async {
    final vm = EqualizerViewModel();
    vm.shiftBands(0, 2, 3);
    expect(vm.state.bands.take(3), [3, 3, 0]);
    expect(vm.state.preset, 'Custom');
    vm.shiftBands(0, 2, 20);
    expect(vm.state.bands.first, 12);
    await vm.close();
  });

  test('sound settings persist; old snapshots keep the defaults', () async {
    SharedPreferences.setMockInitialValues({});
    final s = MusicSession(persist: false);
    s.equalizer
      ..setNormalize(false)
      ..setMono(true)
      ..setPreamp(4)
      ..setOutput(const AudioOutputDevice('wired'))
      ..selectPreset('Vocal');
    await s.save();
    final restored = MusicSession(persist: false);
    await restored.restore();
    final state = restored.equalizer.state;
    expect(state.normalize, isFalse);
    expect(state.mono, isTrue);
    expect(state.preampDb, 4);
    expect(state.outputPresets, {'wired': 'Vocal'});

    final legacy = EqualizerViewModel()..restore({'preampDb': 3, 'eq': true});
    expect(legacy.state.normalize, isTrue);
    expect(legacy.state.mono, isFalse);
    expect(legacy.state.perOutput, isTrue);
    expect(legacy.state.preampDb, 3);
    await legacy.close();
    s.dispose();
    restored.dispose();
  });
}
