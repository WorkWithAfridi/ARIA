import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

void main() {
  setUp(() => Features.debugUse(Features.only(
      {Feature.parametricEq, Feature.headphoneCorrection, Feature.dspEngine})));
  tearDown(() => Features.debugUse(null));

  test('switching layouts keeps the sound', () {
    final vm = EqualizerViewModel();
    vm.adjustBand(5, 6); // 1 kHz
    vm.setMode(EqMode.graphic31);
    expect(EqResponse.magnitudeDb(vm.state.settings.pipeline, 1000),
        closeTo(6, .5));
    vm.setMode(EqMode.parametric);
    expect(vm.state.parametric, isNotEmpty);
    expect(EqResponse.magnitudeDb(vm.state.settings.pipeline, 1000),
        closeTo(6, 1));
  });

  test('parametric edits and APO import/export', () {
    final vm = EqualizerViewModel()..setMode(EqMode.parametric);
    vm.addFilter(const EqFilter(type: EqFilterType.lowShelf, hz: 100, gainDb: 4, q: .7));
    vm.updateFilter(0, vm.state.parametric[0].copyWith(gainDb: 5));
    expect(vm.state.parametric.single.gainDb, 5);
    final text = vm.exportText();
    vm.removeFilter(0);
    expect(vm.state.parametric, isEmpty);
    expect(vm.importText(text), isNull);
    expect(vm.state.parametric.single.type, EqFilterType.lowShelf);
    expect(vm.importText('nothing here'), isNotNull);
  });

  test('settings carry tone, stereo, correction and the DSP request', () {
    final vm = EqualizerViewModel()
      ..setBass(3)
      ..setStereo(const StereoSettings(width: 1.4, crossfeed: .3))
      ..setOutput(const AudioOutputDevice('wired'))
      ..setCorrection(const HeadphoneProfile(name: 'HD 600', filters: [
        EqFilter(type: EqFilterType.peak, hz: 3000, gainDb: -2)
      ]));
    final settings = vm.state.settings;
    expect(settings.dsp, isTrue);
    expect(settings.correction, hasLength(1));
    expect(settings.pipeline.any((f) => f.type == EqFilterType.lowShelf),
        isTrue);
    expect(settings.stereo.width, 1.4);
    vm.setOutput(const AudioOutputDevice('speaker'));
    expect(vm.state.settings.correction, isEmpty);
  });

  test('everything survives a save and restore', () {
    final vm = EqualizerViewModel()
      ..setMode(EqMode.parametric)
      ..addFilter(const EqFilter(type: EqFilterType.highPass, hz: 40, q: .7))
      ..setTreble(-2)
      ..setStereo(const StereoSettings(balance: .2));
    expect(vm.saveCurve('Night'), isNull);
    final again = EqualizerViewModel()..restore(vm.persisted);
    expect(again.state.mode, EqMode.parametric);
    expect(again.state.parametric.single.type, EqFilterType.highPass);
    expect(again.state.trebleDb, -2);
    expect(again.state.stereo.balance, .2);
    expect(again.state.savedCurves['Night'], hasLength(1));
    again.selectPreset('Flat');
    again.selectPreset('Night');
    expect(again.state.parametric.single.hz, 40);
  });

  test('without the flag a release build stays on ten bands', () {
    final vm = EqualizerViewModel()
      ..setMode(EqMode.parametric)
      ..addFilter(const EqFilter(type: EqFilterType.peak, hz: 500, gainDb: 3))
      ..setBass(5);
    Features.debugUse(Features.only({}));
    final settings = vm.state.settings;
    expect(settings.curve, isNull);
    expect(settings.bassDb, 0);
    expect(settings.dsp, isFalse);
    expect(settings.isLegacyCurve, isTrue);
  });

  test('old snapshots restore with the new fields at their defaults', () {
    final vm = EqualizerViewModel()
      ..restore({'eq': true, 'preset': 'Bass', 'bands': [8, 5, 0, -2, -3]});
    expect(vm.state.mode, EqMode.graphic);
    expect(vm.state.parametric, isEmpty);
    expect(vm.state.stereo, const StereoSettings());
  });
}
