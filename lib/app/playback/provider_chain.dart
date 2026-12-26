import 'dart:async';

import '../../domain/domain.dart';

/// Resolves a song through every enabled provider in turn
/// (docs/PROVIDERS.md §4.2): the listener's order, providers cooling down
/// after errors last, a hedge to the next provider when one is slow, and a
/// move to the next provider when a source fails after it started.
class ProviderChainResolver
    implements
        RefreshablePlaybackResolver,
        BackgroundPlaybackResolver,
        PlaybackOutcomeListener,
        SourceStatusReporter {
  ProviderChainResolver(this.order,
      {required this.health,
      this.kinds = ProviderKind.values,
      this.hedgeAfter = const Duration(seconds: 3),
      this.firstTimeout = const Duration(seconds: 8),
      this.laterTimeout = const Duration(seconds: 6)});

  /// The providers to try for a song, best first.
  final List<StreamProvider> Function(Song song) order;
  final ProviderHealth health;

  /// Kinds this chain may use (downloads leave out catalog providers).
  final List<ProviderKind> kinds;
  final Duration hedgeAfter, firstTimeout, laterTimeout;

  /// Hears each move to another provider while a song is being played.
  void Function(Song song, String note)? _onStatus;
  @override
  set onStatus(void Function(Song song, String note)? callback) =>
      _onStatus = callback;

  /// The status line for moving from [previous] to [next].
  static String switchNote(String previous, String next,
          {bool slow = false, bool missing = false}) =>
      previous == next
          ? 'Trying $next again…'
          : slow
              ? '$previous is slow. Trying $next too…'
              : missing
                  ? '$previous doesn’t have this song. Trying $next…'
                  : 'Couldn’t play from $previous. Trying $next…';

  /// A provider to try first once for a song ("Try another source").
  final Map<String, String> _once = {};

  /// Songs whose next resolution may take an unsure catalog match from the
  /// provider the listener picked.
  final Map<String, String> _unsureOnce = {};

  /// Plays [songId] from [providerId] the next time it resolves. With
  /// [allowUnsure] a catalog match below the sure score is accepted.
  void preferOnce(String songId, String providerId,
      {bool allowUnsure = false}) {
    _once[songId] = providerId;
    if (allowUnsure) _unsureOnce[songId] = providerId;
  }

  List<StreamProvider> _providers(Song song) {
    final all =
        order(song).where((provider) => kinds.contains(provider.kind)).toList();
    final first = _once.remove(song.id);
    if (first != null) {
      final index = all.indexWhere((provider) => provider.id == first);
      if (index > 0) all.insert(0, all.removeAt(index));
    }
    return all;
  }

  @override
  Future<List<AudioSourceCandidate>> resolve(Song song) =>
      _race(song, _providers(song), hedge: true);

  @override
  Future<List<AudioSourceCandidate>> resolveInBackground(Song song) =>
      _race(song, _providers(song), hedge: false);

  /// After a source failed in the player: the next provider first, the one
  /// that failed only as the last resort (asked for fresh sources).
  @override
  Future<List<AudioSourceCandidate>> resolveFresh(
      Song song, List<AudioSourceCandidate> failedSources) {
    final failedProvider = failedSources.firstOrNull?.providerId;
    final providers = _providers(song);
    if (failedProvider != null) {
      final index =
          providers.indexWhere((provider) => provider.id == failedProvider);
      if (index >= 0) providers.add(providers.removeAt(index));
    }
    // A song already playing does not switch to another recording unless
    // nothing else is left.
    providers.sort((a, b) =>
        (a.kind == ProviderKind.catalog ? 1 : 0) -
        (b.kind == ProviderKind.catalog ? 1 : 0));
    return _race(song, providers,
        hedge: true,
        failed: failedSources,
        fresh: true,
        after: failedSources.firstOrNull?.providerLabel);
  }

  Future<List<AudioSourceCandidate>> _race(
      Song song, List<StreamProvider> providers,
      {required bool hedge,
      List<AudioSourceCandidate> failed = const [],
      bool fresh = false,
      String? after}) {
    final candidates =
        providers.where((provider) => provider.handles(song)).toList();
    if (candidates.isEmpty) {
      return Future.error(
          const ProviderFailure('No music source can play this song.'));
    }
    final failedUris = failed.map((source) => source.uri).toSet();
    final done = Completer<List<AudioSourceCandidate>>();
    var next = 0, running = 0;
    Object? firstError;
    Timer? hedgeTimer;
    // The provider the listener last heard about, and why the next starts.
    var previous = after;
    var missing = false, slow = false;

    void finishIfExhausted() {
      if (done.isCompleted || running > 0 || next < candidates.length) return;
      hedgeTimer?.cancel();
      done.completeError(firstError ??
          const ProviderFailure('This song isn’t available from any source.'));
    }

    late void Function() launch;
    launch = () {
      hedgeTimer?.cancel();
      if (done.isCompleted) return;
      if (next >= candidates.length) {
        finishIfExhausted();
        return;
      }
      final provider = candidates[next];
      // Only playback in the foreground talks; resolving ahead stays quiet.
      if (hedge && previous != null) {
        _onStatus?.call(
            song,
            switchNote(previous!, provider.label,
                slow: slow, missing: missing));
      }
      previous = provider.label;
      slow = true;
      missing = false;
      final unsure = _unsureOnce[song.id] == provider.id;
      if (unsure) _unsureOnce.remove(song.id);
      final timeout = next == 0 ? firstTimeout : laterTimeout;
      next++;
      running++;
      if (hedge && next < candidates.length) {
        hedgeTimer = Timer(hedgeAfter, launch);
      }
      Future<List<AudioSourceCandidate>>.sync(() => provider.resolve(song,
          failed: failed,
          fresh: fresh,
          allowUnsure: unsure)).timeout(timeout).then((sources) {
        running--;
        final usable = [
          for (final source in sources)
            if (!failedUris.contains(source.uri))
              source.withProvider(provider.id, provider.label),
        ];
        if (done.isCompleted) return;
        if (usable.isEmpty) {
          // No match is not a fault: the next provider gets its turn.
          previous = provider.label;
          slow = false;
          missing = true;
          launch();
          return;
        }
        hedgeTimer?.cancel();
        done.complete(usable);
      }, onError: (Object error) {
        running--;
        health.recordFailure(provider.id,
            forbidden: error is ProviderFailure && error.forbidden);
        firstError ??= error;
        previous = provider.label;
        slow = false;
        missing = false;
        if (!done.isCompleted) launch();
      });
    };
    launch();
    return done.future;
  }

  /// A failed song moves through at most two more providers.
  @override
  int get playbackRetries => 2;

  @override
  void playbackSucceeded(Song song, AudioSourceCandidate source) {
    final id = source.providerId;
    if (id != null) health.recordSuccess(id);
  }

  @override
  void playbackFailed(Song song, AudioSourceCandidate source, String reason) {
    final id = source.providerId;
    if (id == null) return;
    final forbidden =
        reason.contains('403') || reason.toLowerCase().contains('forbidden');
    health.recordFailure(id, forbidden: forbidden);
  }
}
