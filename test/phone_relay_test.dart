import 'dart:convert';
import 'dart:io';

import 'package:aria/data/datasources/phone_relay.dart';
import 'package:flutter_test/flutter_test.dart';

/// "Send from phone" (docs/TV.md T7): the page and the send endpoint live
/// only under the relay's random token.
void main() {
  late PhoneRelay relay;
  late HttpClient client;

  setUp(() async {
    relay = (await PhoneRelay.start(host: '127.0.0.1'))!;
    client = HttpClient();
  });
  tearDown(() async {
    client.close(force: true);
    await relay.close();
  });

  Future<HttpClientResponse> request(String method, String path,
      [Object? body]) async {
    final uri = Uri.parse(relay.url).replace(path: path);
    final request = await client.openUrl(method, uri);
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
    }
    final response = await request.close();
    await response.drain<void>();
    return response;
  }

  test('the token is long and different each time', () {
    expect(relay.token.length, greaterThanOrEqualTo(21));
    expect(PhoneRelay.newToken(), isNot(PhoneRelay.newToken()));
    expect(relay.url, startsWith('http://127.0.0.1:'));
    expect(relay.url, endsWith('/${relay.token}'));
  });

  test('the page is served only under the token', () async {
    expect((await request('GET', '/${relay.token}')).statusCode, 200);
    expect((await request('GET', '/')).statusCode, 404);
    expect((await request('GET', '/nottoken')).statusCode, 404);
    expect((await request('POST', '/nottoken/send', {'text': 'x'})).statusCode,
        404);
  });

  test('text and files sent from the phone arrive in order', () async {
    final received = <PhoneMessage>[];
    final sub = relay.messages.listen(received.add);
    expect(
        (await request('POST', '/${relay.token}/send', {'text': ' daft punk '}))
            .statusCode,
        204);
    expect(
        (await request('POST', '/${relay.token}/send',
                {'text': '{"backup":1}', 'file': true}))
            .statusCode,
        204);
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();
    expect(received.map((m) => m.text), ['daft punk', '{"backup":1}']);
    expect(received.map((m) => m.file), [false, true]);
  });

  test('empty or malformed sends are refused', () async {
    expect(
        (await request('POST', '/${relay.token}/send', {'text': '  '}))
            .statusCode,
        400);
    expect((await request('POST', '/${relay.token}/send', [1])).statusCode,
        400);
  });

  test('only private addresses count as the local network', () async {
    final address = await PhoneRelay.localAddress();
    if (address != null) {
      expect(
          address,
          anyOf(startsWith('10.'), startsWith('192.168.'),
              matches(RegExp(r'^172\.(1[6-9]|2\d|3[01])\.'))));
    }
  });
}
