import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

AudioEqualizerSettings eq({
  bool enabled = true,
  List<double>? bands,
  double preamp = 0,
  bool autoHeadroom = false,
  bool normalize = false,
  bool mono = false,
}) =>
    AudioEqualizerSettings(
        enabled: enabled,
        bands: bands ?? List.filled(10, 0.0),
        preampDb: preamp,
        autoHeadroom: autoHeadroom,
        normalize: normalize,
        mono: mono);

void main() {
  test('a flat, neutral setting bypasses the chain', () {
    expect(AfChain.build(eq()), '');
    expect(AfChain.isActive(eq(), null), isFalse);
    expect(AfChain.outputVolume(eq(), null, 1), 100);
  });

  test('bands become equalizer filters at the band centres', () {
    final bands = List.filled(10, 0.0)
      ..[0] = 3
      ..[5] = -2.5;
    final chain = AfChain.build(eq(bands: bands));
    expect(chain, startsWith('@stillwave:lavfi=['));
    expect(chain, contains('equalizer=f=31:t=o:w=1:g=3'));
    expect(chain, contains('equalizer=f=1000:t=o:w=1:g=-2.5'));
    expect(chain, isNot(contains('f=62')));
    expect(chain, isNot(contains('volume')));
  });

  test('a disabled equalizer has no band filters', () {
    expect(AfChain.build(eq(enabled: false, bands: List.filled(10, 6.0))), '');
  });

  test('auto headroom lowers the gain below the loudest boost', () {
    final bands = List.filled(10, 0.0)..[3] = 4;
    final settings = eq(bands: bands, autoHeadroom: true);
    expect(AfChain.gainDb(settings, null), -4);
    expect(AfChain.outputVolume(settings, null, 1), closeTo(63.1, .1));
  });

  test('normalization follows the loudness and is clamped', () {
    expect(AfChain.gainDb(eq(normalize: true), 3.5), -3.5);
    expect(AfChain.gainDb(eq(normalize: true), -20),
        AudioEqualizerSettings.maxPreampDb);
    expect(AfChain.gainDb(eq(normalize: true), 30), -12);
    expect(AfChain.gainDb(eq(normalize: true), null), 0);
    expect(AfChain.gainDb(eq(normalize: false), 3.5), 0);
  });

  test('a disabled equalizer still normalizes', () {
    final settings = eq(
        enabled: false,
        bands: List.filled(10, 6.0),
        preamp: 3,
        normalize: true);
    expect(AfChain.build(settings), '');
    expect(AfChain.gainDb(settings, 2), -2);
    expect(AfChain.isActive(settings, 2), isTrue);
  });

  test('volume scales the gain and stays within the allowed range', () {
    expect(
        AfChain.outputVolume(eq(normalize: true), 3.5, .5), closeTo(33.5, .1));
    expect(AfChain.outputVolume(eq(normalize: true), -30, 1),
        lessThanOrEqualTo(200));
    // A quiet track's boost would clip mpv's software volume without a
    // limiter, so it stops at 100%; with alimiter in the chain it may boost.
    expect(AfChain.outputVolume(eq(normalize: true), -4, 1), 100);
    expect(AfChain.outputVolume(eq(normalize: true), -4, 1, limiter: true),
        closeTo(158.5, .1));
    expect(AfChain.outputVolume(eq(), null, 0), 0);
    expect(AfChain.outputVolume(eq(), null, 2), 100);
  });

  test('mono selects the mono channel layout', () {
    expect(AfChain.channels(eq(mono: true)), 'mono');
    expect(AfChain.channels(eq()), 'auto-safe');
    expect(AfChain.isActive(eq(mono: true), null), isTrue);
  });

  test('legacy five band curves never overrun the frequency table', () {
    final chain = AfChain.build(eq(bands: [1, 2, 3, 4, 5]));
    expect('equalizer='.allMatches(chain).length, 5);
  });

  group('parametric pipeline (docs/AUDIO.md A3)', () {
    AudioEqualizerSettings rich({StereoSettings stereo = const StereoSettings()}) =>
        AudioEqualizerSettings(
            enabled: true,
            bands: List.filled(10, 0.0),
            curve: const [
              EqFilter(type: EqFilterType.peak, hz: 2500, gainDb: 3, q: 2),
              EqFilter(type: EqFilterType.lowShelf, hz: 105, gainDb: 5, q: .7),
            ],
            stereo: stereo);
    const full = {
      'equalizer', 'lowshelf', 'highshelf', 'lowpass', 'highpass',
      'alimiter', 'crossfeed', 'extrastereo', 'stereotools'
    };

    test('a full libmpv renders every filter exactly, with a limiter', () {
      final chain = AfChain.build(
          rich(stereo: const StereoSettings(crossfeed: .5, width: 1.3, balance: -.2)),
          filters: full);
      expect(chain, contains('equalizer=f=2500:t=q:w=2:g=3'));
      expect(chain, contains('lowshelf=f=105:t=q:w=0.7:g=5'));
      expect(chain, contains('crossfeed=strength=0.4'));
      expect(chain, contains('extrastereo=m=1.3'));
      expect(chain, contains('stereotools=balance_out=-0.2'));
      expect(chain, endsWith('alimiter=limit=0.891:attack=2:release=60:level=disabled]'));
      expect(AfChain.exact(rich(), full), isTrue);
    });

    test('the stock libmpv gets a fitted peak curve and nothing it lacks', () {
      final settings =
          rich(stereo: const StereoSettings(crossfeed: .5));
      final chain = AfChain.build(settings);
      expect(chain, isNot(contains('lowshelf')));
      expect(chain, isNot(contains('crossfeed')));
      expect(chain, isNot(contains('alimiter')));
      expect(chain, contains('t=q:w=4.32'));
      expect(AfChain.exact(settings, const {'equalizer'}), isFalse);
      // The fitted curve still sounds like the original.
      final peaks = RegExp(r'equalizer=f=([\d.]+):t=q:w=([\d.]+):g=(-?[\d.]+)')
          .allMatches(chain)
          .map((m) => EqFilter(
              type: EqFilterType.peak,
              hz: double.parse(m.group(1)!),
              q: double.parse(m.group(2)!),
              gainDb: double.parse(m.group(3)!)))
          .toList();
      for (final hz in [60.0, 250.0, 2500.0, 8000.0]) {
        expect(EqResponse.magnitudeDb(peaks, hz),
            closeTo(EqResponse.magnitudeDb(settings.pipeline, hz), .8),
            reason: '$hz Hz');
      }
    });

    test('a peak-only curve stays exact on the stock libmpv', () {
      final settings = AudioEqualizerSettings(
          enabled: true,
          bands: List.filled(10, 0.0),
          curve: const [EqFilter(type: EqFilterType.peak, hz: 300, gainDb: -4, q: 3)]);
      expect(AfChain.build(settings), '@stillwave:lavfi=[equalizer=f=300:t=q:w=3:g=-4]');
      expect(AfChain.exact(settings, const {'equalizer'}), isTrue);
    });

    test('library scanning finds registered filter names', () {
      final bytes = 'xx\u0000equalizer\u0000yy\u0000alimiter\u0000zz'.codeUnits;
      expect(LibmpvFilters.scan(bytes), {'equalizer', 'alimiter'});
    });
  });
}
