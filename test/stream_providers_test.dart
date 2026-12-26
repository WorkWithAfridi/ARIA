import 'dart:convert';
import 'dart:io' as io;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:aria/main.dart';

const _song = Song('yt:abc', 'Midnight City', 'M83', 'Hurry Up', Colors.black,
    Icons.music_note, 244,
    videoId: 'abc');

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json'});

void main() {
  test('instance addresses are cleaned up', () {
    expect(parseInstanceUrl('pipedapi.example.com/')?.toString(),
        'https://pipedapi.example.com');
    expect(parseInstanceUrl('http://192.168.1.5:8080/')?.toString(),
        'http://192.168.1.5:8080');
    expect(parseInstanceUrl('ftp://x'), isNull);
    expect(parseInstanceUrl(''), isNull);
  });

  test('Piped returns its audio streams, best first', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/streams/abc');
      return _json({
        'audioStreams': [
          {
            'url': 'https://proxy.example/a',
            'format': 'M4A',
            'codec': 'mp4a.40.2',
            'bitrate': 130000
          },
          {
            'url': 'https://proxy.example/b',
            'format': 'WEBMA_OPUS',
            'codec': 'opus',
            'bitrate': 160000
          },
        ]
      });
    });
    final piped = PipedProvider(client: client)
      ..configure({'url': 'pipedapi.example'});
    expect(piped.configured, isTrue);
    final sources = await piped.resolve(_song);
    expect(sources.map((s) => s.codec), ['opus', 'mp4a.40.2']);
    expect(sources.first.uri.host, 'proxy.example');
  });

  test('Invidious resolves relative local URLs against the instance', () async {
    final client = MockClient((request) async {
      expect(request.url.queryParameters['local'], 'true');
      return _json({
        'adaptiveFormats': [
          {
            'url': '/videoplayback?id=1',
            'type': 'audio/webm; codecs="opus"',
            'bitrate': '140000',
            'container': 'webm'
          },
          {'url': '/video', 'type': 'video/mp4; codecs="avc1"', 'bitrate': '1'},
        ]
      });
    });
    final invidious = InvidiousProvider(client: client)
      ..configure({'url': 'https://inv.example'});
    final sources = await invidious.resolve(_song);
    expect(sources.single.uri.toString(),
        'https://inv.example/videoplayback?id=1');
    expect(sources.single.codec, 'opus');
    expect(sources.single.bitrate, 140000);
  });

  test('a 403 from an instance is a forbidden failure', () async {
    final piped =
        PipedProvider(client: MockClient((_) async => http.Response('no', 403)))
          ..configure({'url': 'pipedapi.example'});
    await expectLater(
        piped.resolve(_song),
        throwsA(isA<ProviderFailure>()
            .having((e) => e.forbidden, 'forbidden', isTrue)));
  });

  test('yt-dlp output becomes a source with its headers', () async {
    final provider = YtDlpProvider(
        run: (executable, arguments) async => io.ProcessResult(
            1,
            0,
            jsonEncode({
              'url': 'https://rr.example/audio',
              'ext': 'webm',
              'acodec': 'opus',
              'abr': 129.5,
              'http_headers': {'User-Agent': 'yt'}
            }),
            ''));
    final sources = await provider.resolve(_song);
    expect(sources.single.headers['User-Agent'], 'yt');
    expect(sources.single.bitrate, 129500);
    final broken = YtDlpProvider(
        run: (_, __) async => io.ProcessResult(1, 1, '', 'HTTP Error 403'));
    await expectLater(
        broken.resolve(_song),
        throwsA(isA<ProviderFailure>()
            .having((e) => e.forbidden, 'forbidden', isTrue)));
  });

  group('matching providers', () {
    test(
        'a sure match plays, an unsure one only when chosen, and both are '
        'cached', () async {
      var searches = 0;
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/tracks/search')) {
          searches++;
          expect(request.url.queryParameters['app_name'], 'ARIA');
          return _json({
            'data': [
              {
                'id': 'x1',
                'title': 'Midnight City',
                'user': {'name': 'M83'},
                'duration': 243
              },
              {
                'id': 'x2',
                'title': 'Midnight City (Live)',
                'user': {'name': 'M83'},
                'duration': 300
              },
              {
                'id': 'gated',
                'title': 'Midnight City',
                'user': {'name': 'M83'},
                'duration': 244,
                'stream_conditions': {'usdc_purchase': {}}
              },
            ]
          });
        }
        fail('unexpected ${request.url}');
      });
      final cache = ProviderMatchCache();
      final audius = AudiusProvider(cache, client: client);
      final sources = await audius.resolve(_song);
      expect(sources.single.uri.path, '/v1/tracks/x1/stream');
      expect(sources.single.providerId, 'audius');
      expect(sources.single.matchScore, greaterThan(.72));
      await audius.resolve(_song);
      expect(searches, 1);

      final copy = ProviderMatchCache()..restore(cache.toJson());
      expect(copy.lookup('audius', _song.id).$2?.id, 'x1');
    });

    test('an unsure match does not play by itself', () async {
      final client = MockClient((_) async => _json({
            'data': [
              {
                'id': 'cover',
                'title': 'Midnight City',
                'user': {'name': 'Some Band'},
                'duration': 200
              }
            ]
          }));
      final audius = AudiusProvider(ProviderMatchCache(), client: client);
      final match = await audius.match(_song);
      expect(match?.confidence, MatchConfidence.unsure);
      expect(await audius.resolve(_song), isEmpty);
      expect(await audius.resolve(_song, allowUnsure: true), hasLength(1));
    });

    test('a re-upload by someone else is never a sure match', () {
      final match = bestProviderMatch(_song, const [
        ProviderCandidate('reupload', 'M83 - Midnight City', 'Some Uploader',
            seconds: 244),
      ]);
      expect(match?.confidence, MatchConfidence.unsure);
      final real = bestProviderMatch(_song, const [
        ProviderCandidate('reupload', 'M83 - Midnight City', 'Some Uploader',
            seconds: 244),
        ProviderCandidate('real', 'Midnight City', 'M83', seconds: 243),
      ]);
      expect(real?.id, 'real');
      expect(real?.confidence, MatchConfidence.sure);
    });

    test('Internet Archive prefers FLAC and builds download URLs', () async {
      final client = MockClient((request) async {
        if (request.url.path == '/advancedsearch.php') {
          expect(request.url.queryParametersAll['fl[]'],
              ['identifier', 'title', 'creator']);
          return _json({
            'response': {
              'docs': [
                {'identifier': 'm83-live', 'creator': 'M83'}
              ]
            }
          });
        }
        expect(request.url.path, '/metadata/m83-live');
        return _json({
          'files': [
            {
              'name': '01 Midnight City.mp3',
              'format': 'VBR MP3',
              'title': 'Midnight City',
              'length': '04:04'
            },
            {
              'name': '01 Midnight City.flac',
              'format': 'Flac',
              'title': 'Midnight City',
              'length': '244.1'
            },
            {'name': 'cover.jpg', 'format': 'JPEG'},
          ]
        });
      });
      final archive =
          InternetArchiveProvider(ProviderMatchCache(), client: client);
      final sources = await archive.resolve(_song);
      expect(sources.single.codec, 'flac');
      expect(sources.single.uri.toString(),
          'https://archive.org/download/m83-live/01%20Midnight%20City.flac');
    });

    test('Jamendo is unavailable without a client id', () {
      expect(JamendoProvider(ProviderMatchCache()).available, isFalse);
    });

    test('Subsonic uses token auth and never sends the password', () async {
      final requests = <Uri>[];
      final client = MockClient((request) async {
        requests.add(request.url);
        if (request.url.path.endsWith('/rest/search3.view')) {
          return _json({
            'subsonic-response': {
              'status': 'ok',
              'searchResult3': {
                'song': [
                  {
                    'id': 's1',
                    'title': 'Midnight City',
                    'artist': 'M83',
                    'duration': 244,
                    'suffix': 'flac'
                  }
                ]
              }
            }
          });
        }
        return _json({
          'subsonic-response': {'status': 'ok'}
        });
      });
      final subsonic = SubsonicProvider(ProviderMatchCache(), client: client)
        ..configure(
            {'url': 'music.example', 'user': 'me', 'password': 'hunter2'});
      await subsonic.check();
      final sources = await subsonic.resolve(_song);
      expect(sources.single.uri.path, '/rest/stream.view');
      expect(sources.single.uri.queryParameters['id'], 's1');
      expect(sources.single.uri.queryParameters['format'], 'raw');
      for (final uri in [...requests, sources.single.uri]) {
        expect(uri.toString(), isNot(contains('hunter2')));
        final query = uri.queryParameters;
        expect(query['u'], 'me');
        expect(query['t'], hasLength(32));
      }
    });

    test('Subsonic reports a wrong password as forbidden', () async {
      final subsonic = SubsonicProvider(ProviderMatchCache(),
          client: MockClient((_) async => _json({
                'subsonic-response': {
                  'status': 'failed',
                  'error': {'code': 40}
                }
              })))
        ..configure({'url': 'music.example', 'user': 'me', 'password': 'x'});
      await expectLater(
          subsonic.check(),
          throwsA(isA<ProviderFailure>()
              .having((e) => e.forbidden, 'forbidden', isTrue)));
    });

    test('Jellyfin signs in once and streams the original file', () async {
      var signIns = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/Users/AuthenticateByName') {
          signIns++;
          expect(jsonDecode(request.body), {'Username': 'me', 'Pw': 'pw'});
          return _json({
            'AccessToken': 'tok',
            'User': {'Id': 'u1'}
          });
        }
        expect(request.headers['Authorization'], contains('Token="tok"'));
        return _json({
          'Items': [
            {
              'Id': 'j1',
              'Name': 'Midnight City',
              'Artists': ['M83'],
              'RunTimeTicks': 2440000000
            }
          ]
        });
      });
      final jellyfin = JellyfinProvider(ProviderMatchCache(), client: client)
        ..configure({'url': 'jf.example', 'user': 'me', 'password': 'pw'});
      final sources = await jellyfin.resolve(_song);
      expect(sources.single.uri.path, '/Audio/j1/stream');
      expect(sources.single.uri.queryParameters['static'], 'true');
      await jellyfin.resolve(_song.copyWithId('yt:other'));
      expect(signIns, 1);
    });
  });
}

extension on Song {
  Song copyWithId(String id) =>
      Song(id, title, artist, album, color, icon, duration, videoId: videoId);
}
