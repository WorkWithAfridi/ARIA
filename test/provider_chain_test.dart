import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aria/main.dart';

const _song = Song(
    'yt:abc', 'Song', 'Artist', 'Album', Colors.black, Icons.music_note, 200,
    videoId: 'abc');

AudioSourceCandidate _source(String name) => AudioSourceCandidate(
    uri: Uri.parse('https://$name.example/audio'),
    container: 'mp4',
    codec: 'mp4a',
    bitrate: 128000);

class _Fake implements StreamProvider {
  _Fake(this.id,
      {this.kind = ProviderKind.youtube,
      this.delay = Duration.zero,
      this.error,
      this.empty = false});
  @override
  final String id;
  @override
  final ProviderKind kind;
  final Duration delay;
  final Object? error;
  final bool empty;
  int calls = 0;
  bool lastFresh = false, lastUnsure = false;
  @override
  String get label => id.toUpperCase();
  @override
  bool available = true;
  @override
  bool handles(Song song) => true;
  @override
  Future<List<AudioSourceCandidate>> resolve(Song song,
      {List<AudioSourceCandidate> failed = const [],
      bool fresh = false,
      bool allowUnsure = false}) async {
    calls++;
    lastFresh = fresh;
    lastUnsure = allowUnsure;
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    if (error != null) throw error!;
    return empty ? const [] : [_source(id)];
  }
}

void main() {
  group('ProviderHealth', () {
    test('cools down after failures, longer after 403, and recovers', () {
      var now = DateTime(2026, 12, 26, 12);
      final health = ProviderHealth(clock: () => now);
      health.recordFailure('a');
      expect(health.coolingUntil('a'), now.add(const Duration(minutes: 2)));
      health.recordFailure('a');
      expect(health.coolingUntil('a'), now.add(const Duration(minutes: 4)));
      health.recordFailure('b', forbidden: true);
      expect(health.coolingUntil('b'), now.add(const Duration(minutes: 10)));
      for (var i = 0; i < 10; i++) {
        health.recordFailure('c', forbidden: true);
      }
      expect(health.coolingUntil('c'), now.add(const Duration(hours: 1)));
      now = now.add(const Duration(minutes: 5));
      expect(health.cooling('a'), isFalse);
      health.recordSuccess('b');
      expect(health.cooling('b'), isFalse);
      expect(health.successRate('b'), .5);
    });

    test('round-trips through JSON and keeps a rolling window', () {
      final now = DateTime(2026, 12, 26, 12);
      final health = ProviderHealth(clock: () => now);
      for (var i = 0; i < 30; i++) {
        health.recordSuccess('a');
      }
      health.recordFailure('a', forbidden: true);
      final copy = ProviderHealth(clock: () => now)..restore(health.toJson());
      expect(copy.cooling('a'), isTrue);
      expect(copy.successRate('a'), 19 / 20);
    });
  });

  group('ProviderChainResolver', () {
    test('uses the first provider that answers and tags its sources', () async {
      final a = _Fake('a', empty: true), b = _Fake('b');
      final chain =
          ProviderChainResolver((_) => [a, b], health: ProviderHealth());
      final sources = await chain.resolve(_song);
      expect(sources.single.providerId, 'b');
      expect(sources.single.providerLabel, 'B');
      expect(a.calls, 1);
    });

    test('a failing provider cools down and the next one plays', () async {
      final health = ProviderHealth();
      final a = _Fake('a', error: const ProviderFailure('down')),
          b = _Fake('b');
      final chain = ProviderChainResolver((_) => [a, b], health: health);
      expect((await chain.resolve(_song)).single.providerId, 'b');
      expect(health.cooling('a'), isTrue);
      expect(health.cooling('b'), isFalse);
    });

    // Real timers, scaled down: hedge after 30 ms, time out after 150 ms.
    ProviderChainResolver quickChain(List<StreamProvider> providers,
            [ProviderHealth? health]) =>
        ProviderChainResolver((_) => providers,
            health: health ?? ProviderHealth(),
            hedgeAfter: const Duration(milliseconds: 30),
            firstTimeout: const Duration(milliseconds: 150),
            laterTimeout: const Duration(milliseconds: 150));

    test('a slow provider is hedged', () async {
      final slow = _Fake('slow', delay: const Duration(milliseconds: 120)),
          quick = _Fake('quick', delay: const Duration(milliseconds: 10));
      final result = await quickChain([slow, quick]).resolve(_song);
      expect(quick.calls, 1);
      expect(result.single.providerId, 'quick');
    });

    test('songs resolved ahead of time are never hedged', () async {
      final slow = _Fake('slow', delay: const Duration(milliseconds: 80)),
          other = _Fake('other');
      final result = await quickChain([slow, other]).resolveInBackground(_song);
      expect(other.calls, 0);
      expect(result.single.providerId, 'slow');
    });

    test('a timeout counts as a failure', () async {
      final health = ProviderHealth();
      final stuck = _Fake('stuck', delay: const Duration(seconds: 2));
      await expectLater(quickChain([stuck], health).resolve(_song),
          throwsA(isA<TimeoutException>()));
      expect(health.cooling('stuck'), isTrue);
    });

    test('fails with a readable reason when no provider has the song',
        () async {
      final chain = ProviderChainResolver((_) => [_Fake('a', empty: true)],
          health: ProviderHealth());
      await expectLater(chain.resolve(_song), throwsA(isA<ProviderFailure>()));
    });

    test('after a player failure the next provider goes first, fresh',
        () async {
      final a = _Fake('a'), b = _Fake('b');
      final catalog = _Fake('c', kind: ProviderKind.catalog);
      final chain = ProviderChainResolver((_) => [a, catalog, b],
          health: ProviderHealth());
      final failed = (await chain.resolve(_song));
      expect(failed.single.providerId, 'a');
      final fresh = await chain.resolveFresh(_song, failed);
      // The catalog provider (another recording) is not used mid-song.
      expect(fresh.single.providerId, 'b');
      expect(b.lastFresh, isTrue);
      expect(catalog.calls, 0);
    });

    test('preferOnce plays a chosen provider first, once', () async {
      final a = _Fake('a'), b = _Fake('b', kind: ProviderKind.catalog);
      final chain =
          ProviderChainResolver((_) => [a, b], health: ProviderHealth());
      chain.preferOnce(_song.id, 'b', allowUnsure: true);
      expect((await chain.resolve(_song)).single.providerId, 'b');
      expect(b.lastUnsure, isTrue);
      expect((await chain.resolve(_song)).single.providerId, 'a');
    });

    test('download chains leave catalog providers out', () async {
      final catalog = _Fake('c', kind: ProviderKind.catalog);
      final chain = ProviderChainResolver((_) => [catalog],
          health: ProviderHealth(),
          kinds: const [ProviderKind.owned, ProviderKind.youtube]);
      await expectLater(chain.resolve(_song), throwsA(isA<ProviderFailure>()));
      expect(catalog.calls, 0);
    });

    test('playback outcomes feed health', () {
      final health = ProviderHealth();
      final chain = ProviderChainResolver((_) => [], health: health);
      final source = _source('a').withProvider('a', 'A');
      chain.playbackFailed(_song, source, 'HTTP 403 Forbidden');
      expect(health.cooling('a'), isTrue);
      chain.playbackSucceeded(_song, source);
      expect(health.cooling('a'), isFalse);
    });
  });

  group('source notes', () {
    test('the chain says which source it moves to, in the foreground only',
        () async {
      final notes = <String>[];
      final a = _Fake('a', error: const ProviderFailure('down')),
          miss = _Fake('m', empty: true),
          b = _Fake('b');
      final chain =
          ProviderChainResolver((_) => [a, miss, b], health: ProviderHealth())
            ..onStatus = (song, note) => notes.add(note);
      await chain.resolve(_song);
      expect(notes, [
        'Couldn’t play from A. Trying M…',
        'M doesn’t have this song. Trying B…'
      ]);
      notes.clear();
      await chain.resolveInBackground(_song);
      expect(notes, isEmpty);
      final failed = [_source('a').withProvider('b', 'B')];
      await chain.resolveFresh(_song, failed);
      expect(notes.first, 'Couldn’t play from B. Trying A…');
    });

    test('a slow source and a retry of the same one read naturally', () {
      expect(
          ProviderChainResolver.switchNote('YouTube Music', 'NewPipe',
              slow: true),
          'YouTube Music is slow. Trying NewPipe too…');
      expect(ProviderChainResolver.switchNote('NewPipe', 'NewPipe'),
          'Trying NewPipe again…');
    });

    test('the controller shows the note while loading and clears it', () async {
      final engine = _ScriptedEngine();
      final chain = ProviderChainResolver((_) => [_Fake('a'), _Fake('b')],
          health: ProviderHealth());
      final controller = StreamingPlaybackController(chain, engine);
      addTearDown(controller.dispose);
      final states = <StreamingPlaybackState>[];
      controller.states.listen(states.add);
      await controller.play(_song);
      engine.fail('HTTP 403');
      await pumpEventQueue();
      expect(states.map((s) => s.note),
          contains('Couldn’t play from A. Trying B…'));
      engine.emit(PlaybackStatus.playing);
      await pumpEventQueue();
      expect(controller.current.note, isNull);
    });
  });

  group('ProvidersViewModel', () {
    test('orders by the listener, health, pins and the kill switch', () {
      final a = _Fake('a'),
          b = _Fake('b'),
          c = _Fake('c', kind: ProviderKind.catalog);
      final vm = ProvidersViewModel([a, b, c]);
      addTearDown(vm.close);
      List<String> ids() => [for (final p in vm.orderFor(_song)) p.id];
      // Catalog providers start off.
      expect(ids(), ['a', 'b']);
      vm.setEnabled('c', true);
      expect(ids(), ['a', 'b', 'c']);
      vm.health.recordFailure('a');
      expect(ids(), ['b', 'c', 'a']);
      vm.setAutomatic(false);
      expect(ids(), ['a', 'b', 'c']);
      vm.move('c', 0);
      expect(ids(), ['c', 'a', 'b']);
      vm.pin(_song.id, 'b');
      expect(ids(), ['b', 'c', 'a']);
      vm.applyRemote(disabled: {'b'});
      expect(ids(), ['c', 'a']);
      expect(vm.entries.firstWhere((e) => e.id == 'b').status,
          ProviderStatus.remoteOff);
    });

    test('a remote order applies until the listener reorders', () {
      final vm = ProvidersViewModel([_Fake('a'), _Fake('b')]);
      addTearDown(vm.close);
      vm.applyRemote(order: ['b', 'a']);
      expect(vm.orderedIds, ['b', 'a']);
      vm.move('a', 0);
      expect(vm.orderedIds, ['a', 'b']);
    });

    test('settings survive a restart; secrets stay out of the blob', () async {
      final piped = PipedProvider();
      final vm = ProvidersViewModel([piped, _Fake('a')]);
      addTearDown(vm.close);
      await vm.configure('piped', {'url': 'pipedapi.example.com/'});
      vm.setAutomatic(false);
      vm.health.recordFailure('a');
      final saved = vm.persisted;
      expect(piped.configured, isTrue);

      final restoredPiped = PipedProvider();
      final copy = ProvidersViewModel([restoredPiped, _Fake('a')]);
      addTearDown(copy.close);
      await copy.restore(Map<String, dynamic>.from(saved));
      expect(copy.state.automatic, isFalse);
      expect(copy.health.cooling('a'), isTrue);
      expect(restoredPiped.configured, isTrue);
      expect(
          copy.valueOf('piped', piped.fields.single), 'pipedapi.example.com/');

      final jellyfin = JellyfinProvider(ProviderMatchCache());
      final withSecret = ProvidersViewModel([jellyfin]);
      addTearDown(withSecret.close);
      await withSecret.configure('jellyfin',
          {'url': 'https://jf.example', 'user': 'me', 'password': 'hunter2'});
      expect(withSecret.persisted.toString(), isNot(contains('hunter2')));
      expect(withSecret.valueOf('jellyfin', jellyfin.fields.last), 'hunter2');
    });
  });

  group('StreamingPlaybackController failover', () {
    test('reports outcomes and moves to the next provider', () async {
      final engine = _ScriptedEngine();
      final a = _Fake('a'), b = _Fake('b');
      final health = ProviderHealth();
      final chain = ProviderChainResolver((_) => [a, b], health: health);
      final controller = StreamingPlaybackController(chain, engine);
      addTearDown(controller.dispose);
      await controller.play(_song);
      expect(engine.played.last.single.providerId, 'a');
      engine.fail('HTTP 403');
      await pumpEventQueue();
      expect(health.cooling('a'), isTrue);
      expect(engine.played.last.single.providerId, 'b');
      engine.emit(PlaybackStatus.playing);
      await pumpEventQueue();
      expect(health.successRate('b'), 1);
    });
  });

  test('the Sources page says how each source is doing', () {
    final now = DateTime(2026, 12, 26, 12);
    ProviderEntry entry(ProviderStatus status,
            {double? rate, DateTime? until}) =>
        ProviderEntry(
            id: 'a',
            label: 'A',
            kind: ProviderKind.youtube,
            enabled: true,
            status: status,
            successRate: rate,
            coolingUntil: until);
    expect(
        SourcesPage.statusLabel(entry(ProviderStatus.working), now), 'Ready');
    expect(
        SourcesPage.statusLabel(entry(ProviderStatus.working, rate: .95), now),
        'Working · 95% played');
    expect(
        SourcesPage.statusLabel(
            entry(ProviderStatus.cooling,
                until: now.add(const Duration(minutes: 8, seconds: 30))),
            now),
        'Paused after errors · back in 8 min');
    expect(SourcesPage.statusLabel(entry(ProviderStatus.needsSetup), now),
        'Needs setup');
  });

  test('the release manifest carries the provider kill switch', () {
    final release = ReleaseInfo.tryParse({
      'schema': 1,
      'version': '2.0.0',
      'providers': {
        'disabled': ['newpipe', 3],
        'order': ['innertubex', 'explode']
      }
    })!;
    expect(release.disabledProviders, {'newpipe'});
    expect(release.providerOrder, ['innertubex', 'explode']);
    expect(release.withSigned(true).disabledProviders, {'newpipe'});
    final plain = ReleaseInfo.tryParse({'schema': 1, 'version': '2.0.0'})!;
    expect(plain.disabledProviders, isEmpty);
  });

  group('describeStream', () {
    test('names a provider other than the primary', () {
      expect(describeStream(_source('x').withProvider('innertubex', 'YouTube')),
          isNot(contains('YouTube')));
      expect(describeStream(_source('x').withProvider('newpipe', 'NewPipe')),
          contains('NewPipe'));
    });
  });
}

class _ScriptedEngine implements AudioEngine {
  final _snapshots = StreamController<PlaybackSnapshot>.broadcast();
  final played = <List<AudioSourceCandidate>>[];
  int _generation = 0;

  void emit(PlaybackStatus status, {String? error}) => _snapshots.add(
      PlaybackSnapshot(generation: _generation, status: status, error: error));
  void fail(String reason) => emit(PlaybackStatus.error, error: reason);

  @override
  Stream<PlaybackSnapshot> get snapshots => _snapshots.stream;
  @override
  Future<void> play(List<AudioSourceCandidate> sources,
      {required int generation}) async {
    played.add(sources);
    _generation = generation;
  }

  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> dispose() => _snapshots.close();
}
