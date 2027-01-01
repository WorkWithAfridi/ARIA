import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aria/main.dart';

class _FakeCore implements CoreProcessHandle {
  _FakeCore({this.protocol = 1, this.autoReady = true}) {
    if (autoReady) {
      scheduleMicrotask(() => emit({'event': 'ready', 'protocol': protocol}));
    }
  }
  final int protocol;
  final bool autoReady;
  final _out = StreamController<String>();
  final _exit = Completer<int>();
  final requests = <Map<String, Object?>>[];
  bool killed = false;
  Object? Function(Map<String, Object?> request)? onRequest;

  void emit(Map<String, Object?> message) => _out.add(jsonEncode(message));
  void die() {
    if (!_exit.isCompleted) _exit.complete(1);
  }

  @override
  Stream<String> get lines => _out.stream;
  @override
  void send(String line) {
    final request = jsonDecode(line) as Map<String, Object?>;
    requests.add(request);
    final handler = onRequest;
    if (handler == null) return;
    final reply = handler(request);
    if (reply != null) emit({'id': request['id'], 'result': reply});
  }

  @override
  Future<int> get exitCode => _exit.future;
  @override
  void kill() {
    killed = true;
    die();
  }
}

void main() {
  test('list, map and scalar replies keep their types', () async {
    final core = _FakeCore();
    core.onRequest = (r) => switch (r['method']) {
          'list' => [1, 'two'],
          'map' => {'a': 1},
          _ => 7,
        };
    final transport = CoreProcessTransport(() async => core);
    expect(await transport.invokeListMethod<Object?>('list'), [1, 'two']);
    expect(
        await transport.invokeMapMethod<Object?, Object?>('map'), {'a': 1});
    expect(await transport.invokeMethod<int>('scalar'), 7);
  });

  test('an error reply becomes a PlatformException', () async {
    final core = _FakeCore();
    core.onRequest = (r) {
      core.emit({
        'id': r['id'],
        'error': {'code': 'metrolist_request_failed', 'message': 'no'}
      });
      return null;
    };
    final transport = CoreProcessTransport(() async => core);
    await expectLater(
        transport.invokeListMethod<Object?>('search'),
        throwsA(isA<PlatformException>()
            .having((e) => e.code, 'code', 'metrolist_request_failed')));
  });

  test('concurrent calls are matched by id', () async {
    final core = _FakeCore();
    final held = <Map<String, Object?>>[];
    core.onRequest = (r) {
      held.add(r);
      return null;
    };
    final transport = CoreProcessTransport(() async => core);
    final a = transport.invokeMethod<String>('a');
    final b = transport.invokeMethod<String>('b');
    await pumpEventQueue();
    for (final r in held.reversed) {
      core.emit({'id': r['id'], 'result': 'reply-${r['method']}'});
    }
    expect(await a, 'reply-a');
    expect(await b, 'reply-b');
  });

  test('a crash fails calls in flight and the next call restarts it', () async {
    final cores = <_FakeCore>[];
    final transport = CoreProcessTransport(() async {
      final core = _FakeCore();
      cores.add(core);
      return core;
    }, restartDelay: Duration.zero);
    final first = transport.invokeMethod<String>('slow');
    await pumpEventQueue();
    cores.single.die();
    await expectLater(first, throwsStateError);
    cores.last.onRequest = (r) => 'ok';
    // The restarted core answers.
    final next = transport.invokeMethod<String>('again');
    await pumpEventQueue();
    expect(cores, hasLength(2));
    cores.last.onRequest = (r) => 'ok';
    cores.last.emit({'id': cores.last.requests.last['id'], 'result': 'ok'});
    expect(await next, 'ok');
  });

  test('a call that never answers times out', () async {
    final core = _FakeCore();
    final transport = CoreProcessTransport(() async => core,
        timeout: const Duration(milliseconds: 50));
    await expectLater(
        transport.invokeMethod<String>('hang'), throwsA(isA<TimeoutException>()));
  });

  test('a core that never says ready is killed', () async {
    final core = _FakeCore(autoReady: false);
    final transport = CoreProcessTransport(() async => core,
        startTimeout: const Duration(milliseconds: 50));
    await expectLater(
        transport.invokeMethod<String>('x'), throwsA(isA<TimeoutException>()));
    expect(core.killed, isTrue);
  });

  test('a core that speaks another protocol is killed', () async {
    final core = _FakeCore(protocol: 99);
    final transport = CoreProcessTransport(() async => core,
        startTimeout: const Duration(milliseconds: 50));
    await expectLater(transport.invokeMethod<String>('x'), throwsA(anything));
    expect(core.killed, isTrue);
  });

  test('calls after close fail', () async {
    final transport = CoreProcessTransport(() async => _FakeCore());
    await transport.close();
    await expectLater(transport.invokeMethod<String>('x'), throwsStateError);
  });

  test('CatalogPlatform decodes search rows through any transport', () async {
    Features.debugUse(Features.only({Feature.providerSidecar},
        platform: TargetPlatform.windows));
    addTearDown(() {
      Features.debugUse(null);
      CatalogPlatform.useTransport(MethodChannelTransport('aria/catalog'));
    });
    final core = _FakeCore();
    core.onRequest = (r) => [
          {
            'kind': 'song',
            'id': 'abc',
            'videoId': 'abc',
            'title': 'Title',
            'artist': 'Artist',
          }
        ];
    CatalogPlatform.useTransport(CoreProcessTransport(() async => core));
    final songs = await CatalogPlatform.search('x');
    expect(songs.single.title, 'Title');
    expect(core.requests.single['method'], 'search');
  });

  group('the page core', () {
    test('sends JSON and keeps reply types', () async {
      final calls = <(String, Object?)>[];
      final transport = WebCoreTransport((method, arguments) async {
        calls.add((method, jsonDecode(arguments)));
        return jsonEncode({
          'result': switch (method) {
            'list' => [1, 'two'],
            'map' => {'a': 1},
            'nothing' => null,
            _ => 7,
          }
        });
      });
      expect(await transport.invokeListMethod<Object?>('list', {'q': 'é'}),
          [1, 'two']);
      expect(
          await transport.invokeMapMethod<Object?, Object?>('map'), {'a': 1});
      expect(await transport.invokeMethod<int>('scalar'), 7);
      expect(await transport.invokeListMethod<Object?>('nothing'), isNull);
      expect(calls.first.$2, {'q': 'é'});
    });

    test('an error keeps its code and message', () async {
      final transport = WebCoreTransport((_, __) async =>
          jsonEncode({'error': {'code': 'invalid_track', 'message': 'No ID'}}));
      await expectLater(
          transport.invokeMethod<Object?>('resolve'),
          throwsA(isA<PlatformException>()
              .having((e) => e.code, 'code', 'invalid_track')
              .having((e) => e.message, 'message', 'No ID')));
    });

    test('a call that never answers times out', () async {
      final transport = WebCoreTransport((_, __) => Completer<String>().future,
          timeout: const Duration(milliseconds: 10));
      await expectLater(transport.invokeMethod<Object?>('home'),
          throwsA(isA<TimeoutException>()));
    });
  });
}
