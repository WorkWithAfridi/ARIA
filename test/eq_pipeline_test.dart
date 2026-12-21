import 'package:flutter_test/flutter_test.dart';
import 'package:stillwave/main.dart';

void main() {
  group('EqResponse', () {
    test('a peak has its gain at the centre and fades away from it', () {
      const f = EqFilter(type: EqFilterType.peak, hz: 1000, gainDb: 6, q: 1.41);
      expect(EqResponse.magnitudeDb([f], 1000), closeTo(6, .01));
      expect(EqResponse.magnitudeDb([f], 100), closeTo(0, .2));
      expect(EqResponse.magnitudeDb([f], 10000), closeTo(0, .3));
    });

    test('shelves reach their gain on their side and half of it at the corner',
        () {
      const low =
          EqFilter(type: EqFilterType.lowShelf, hz: 200, gainDb: 8, q: .7071);
      expect(EqResponse.magnitudeDb([low], 25), closeTo(8, .2));
      expect(EqResponse.magnitudeDb([low], 200), closeTo(4, .1));
      expect(EqResponse.magnitudeDb([low], 5000), closeTo(0, .1));
      const high =
          EqFilter(type: EqFilterType.highShelf, hz: 4000, gainDb: -6, q: .7071);
      expect(EqResponse.magnitudeDb([high], 18000), closeTo(-6, .3));
      expect(EqResponse.magnitudeDb([high], 4000), closeTo(-3, .1));
    });

    test('pass filters are -3 dB at the corner with Q 0.707', () {
      const lp = EqFilter(type: EqFilterType.lowPass, hz: 1000, q: .7071);
      expect(EqResponse.magnitudeDb([lp], 1000), closeTo(-3.01, .05));
      expect(EqResponse.magnitudeDb([lp], 100), closeTo(0, .05));
      const hp = EqFilter(type: EqFilterType.highPass, hz: 80, q: .7071);
      expect(EqResponse.magnitudeDb([hp], 80), closeTo(-3.01, .05));
      expect(EqResponse.magnitudeDb([hp], 20), lessThan(-20));
    });

    test('gains add up and the peak covers overlapping boosts', () {
      const a = EqFilter(type: EqFilterType.peak, hz: 1000, gainDb: 6);
      const b = EqFilter(type: EqFilterType.peak, hz: 2000, gainDb: 6);
      expect(EqResponse.peakDb([a, b]), greaterThan(6.5));
      expect(EqResponse.peakDb(const []), 0);
    });
  });

  group('AudioEqualizerSettings pipeline', () {
    final legacy = AudioEqualizerSettings(
        enabled: true, bands: const [6, 0, 0, 0, 0, 0, 0, 0, 0, -3]);

    test('ten bands become one-octave peaks and are sent unchanged', () {
      expect(legacy.isLegacyCurve, isTrue);
      expect(legacy.pipeline.map((f) => f.hz), [31, 16000]);
      expect(legacy.pipeline.first.q, closeTo(1.4142, 1e-4));
      expect(legacy.toMap()['bands'], legacy.bands);
    });

    test('automatic headroom follows the real response', () {
      final stacked = AudioEqualizerSettings(
          enabled: true, bands: const [0, 0, 0, 0, 6, 6, 0, 0, 0, 0]);
      expect(stacked.effectivePreampDb, lessThan(-6.4));
      expect(legacy.effectivePreampDb, closeTo(-6, .2));
    });

    test('a parametric curve is sampled into ten bands for old engines', () {
      final settings = AudioEqualizerSettings(
          enabled: true,
          bands: const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
          curve: const [
            EqFilter(type: EqFilterType.peak, hz: 1000, gainDb: 5, q: 1)
          ],
          bassDb: 4);
      expect(settings.isLegacyCurve, isFalse);
      final bands = settings.legacyBands;
      expect(bands, hasLength(10));
      expect(bands[5], closeTo(5, .6));
      expect(bands[0], closeTo(4, .6));
      final map = settings.toMap();
      expect((map['filters'] as List), hasLength(2));
    });

    test('off means no filters and no preamp', () {
      final off = AudioEqualizerSettings(enabled: false, bands: legacy.bands);
      expect(off.pipeline, isEmpty);
      expect(off.effectivePreampDb, 0);
    });
  });

  group('ParametricEqText', () {
    test('reads AutoEQ ParametricEQ.txt', () {
      const text = '''
Preamp: -6.4 dB
Filter 1: ON LSC Fc 105 Hz Gain 5.9 dB Q 0.70
Filter 2: ON PK Fc 2541 Hz Gain 4.0 dB Q 2.25
Filter 3: OFF PK Fc 6000 Hz Gain -3.1 dB Q 4.00
Filter 4: ON HSC Fc 10000 Hz Gain -2.0 dB Q 0.70
Something else
''';
      final parsed = ParametricEqText.parse(text)!;
      expect(parsed.preampDb, -6.4);
      expect(parsed.filters, hasLength(4));
      expect(parsed.filters[0].type, EqFilterType.lowShelf);
      expect(parsed.filters[1].hz, 2541);
      expect(parsed.filters[2].enabled, isFalse);
      expect(parsed.filters[3].type, EqFilterType.highShelf);
    });

    test('round-trips', () {
      const filters = [
        EqFilter(type: EqFilterType.peak, hz: 120, gainDb: -2.5, q: 1.2),
        EqFilter(type: EqFilterType.highPass, hz: 30, q: .71),
      ];
      final again = ParametricEqText.parse(
          ParametricEqText.format(filters, preampDb: -3))!;
      expect(again.preampDb, -3);
      expect(again.filters.first.gainDb, -2.5);
      expect(again.filters.last.type, EqFilterType.highPass);
    });

    test('rejects text with no filters', () {
      expect(ParametricEqText.parse('hello'), isNull);
    });
  });

  test('graphic layouts sample a curve back at their centres', () {
    final source =
        GraphicLayout.ten.filters(const [0, 0, 0, 0, 0, 6, 0, 0, 0, 0]);
    final gains = GraphicLayout.thirtyOne.sample(source);
    expect(gains, hasLength(31));
    final heard = GraphicLayout.thirtyOne.filters(gains);
    for (final hz in [125.0, 500.0, 1000.0, 2000.0, 8000.0]) {
      expect(EqResponse.magnitudeDb(heard, hz),
          closeTo(EqResponse.magnitudeDb(source, hz), .5),
          reason: '$hz Hz');
    }
  });

  test('filters clamp and survive a map round-trip', () {
    final f = const EqFilter(type: EqFilterType.peak, hz: 1000)
        .copyWith(hz: 50000, gainDb: 40, q: 0);
    expect(f.hz, EqFilter.maxHz);
    expect(f.gainDb, EqFilter.maxGainDb);
    expect(f.q, EqFilter.minQ);
    expect(EqFilter.fromMap(f.toMap()), f);
    expect(EqFilter.fromMap({'type': 'nope', 'hz': 1}), isNull);
  });
}
