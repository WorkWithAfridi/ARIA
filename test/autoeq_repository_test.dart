import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stillwave/main.dart';

const _index = '''# Index
- [Sennheiser HD 600](./oratory1990/over-ear/Sennheiser%20HD%20600) by oratory1990
- [Sennheiser HD 650](./crinacle/GRAS%2043AG-7%20over-ear/Sennheiser%20HD%20650) by crinacle on GRAS 43AG-7
- [Apple AirPods Pro](./Rtings/in-ear/Apple%20AirPods%20Pro) by Rtings
''';

const _profile = '''Preamp: -6.3 dB
Filter 1: ON LSC Fc 105 Hz Gain 6.5 dB Q 0.70
Filter 2: ON PK Fc 125 Hz Gain -2.7 dB Q 0.55
''';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('parses the index and searches by every word', () async {
    final requests = <String>[];
    final repo = AutoEqRepository(
        client: MockClient((request) async {
      requests.add(request.url.toString());
      if (request.url.path.endsWith('INDEX.md')) {
        return http.Response(_index, 200);
      }
      return http.Response(_profile, 200);
    }));
    final hits = await repo.search('hd 6');
    expect(hits.map((e) => e.name), ['Sennheiser HD 600', 'Sennheiser HD 650']);
    expect(hits.last.source, 'crinacle on GRAS 43AG-7');
    expect(await repo.search('airpods'), hasLength(1));

    final profile = await repo.profile(hits.first);
    expect(profile.name, 'Sennheiser HD 600');
    expect(profile.filters.first.type, EqFilterType.lowShelf);
    expect(requests.last,
        endsWith('oratory1990/over-ear/Sennheiser%20HD%20600/Sennheiser%20HD%20600%20ParametricEQ.txt'));

    // Cached: no second download.
    final count = requests.length;
    await repo.profile(hits.first);
    expect(requests.length, count);
  });

  test('a failed index load can be retried', () async {
    var fail = true;
    final repo = AutoEqRepository(
        client: MockClient((request) async =>
            fail ? http.Response('', 500) : http.Response(_index, 200)));
    await expectLater(repo.search('hd'), throwsA(isA<http.ClientException>()));
    fail = false;
    expect(await repo.search('hd'), hasLength(2));
  });
}
