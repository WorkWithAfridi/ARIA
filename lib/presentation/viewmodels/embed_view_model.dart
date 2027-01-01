import 'dart:async';

import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';

import '../../app/embed/embed_protocol.dart';
import 'catalog_view_model.dart';
import 'playback_view_model.dart';

@immutable
class EmbedState {
  const EmbedState({this.mini = false, this.dark, this.reducedMotion = false});

  /// Draw the mini player. Only the page decides this, never the frame's size.
  final bool mini;

  /// The page's theme; null follows the listener's own setting.
  final bool? dark;
  final bool reducedMotion;
}

/// ARIA inside another page's frame (docs/WEB_EMBED.md): follows the page's
/// messages and tells it what plays. Exists only in embed mode.
class EmbedViewModel extends Cubit<EmbedState> {
  EmbedViewModel(
      {required this.port,
      required this.playback,
      required this.catalog,
      required bool Function() hasTrack,
      required void Function() pausePreview})
      : _hasTrack = hasTrack,
        _pausePreview = pausePreview,
        super(const EmbedState()) {
    _subscriptions = [
      port.messages.listen(_onMessage),
      playback.stream.listen((_) => _report()),
      catalog.stream.listen((_) => _report()),
      // After the frame: one page's rail leaves as the next one's arrives.
      RailPresence.instance.changes.listen((_) => scheduleMicrotask(
          () => WidgetsBinding.instance.addPostFrameCallback((_) => _rail()))),
    ];
    RailPresence.instance.embedded = true;
  }

  final EmbedPort port;
  final PlaybackViewModel playback;
  final CatalogViewModel catalog;
  final bool Function() _hasTrack;
  final void Function() _pausePreview;
  late final List<StreamSubscription<void>> _subscriptions;

  bool _ready = false;
  bool? _railSent;

  /// The loading song to pause as soon as it starts.
  String? _pauseWhenPlaying;
  ({bool hasTrack, bool playing, String title, String artist})? _sent;
  bool _playbackFailed = false, _catalogFailed = false;

  /// Call once the app shows; the page answers with its mode and appearance.
  void ready(String version) {
    if (isClosed || _ready) return;
    _ready = true;
    _send('ready', {'version': version});
    _rail();
    _report();
  }

  void _rail() {
    final shown = RailPresence.instance.shown;
    if (!_ready || isClosed || shown == _railSent) return;
    _railSent = shown;
    _send('rail', {'shown': shown});
  }

  void open() => _send('open');

  /// Pauses, then lets the page take the player away.
  void dismiss() {
    pause();
    _send('close');
  }

  /// Keys the page wants back: `search` and `escape`.
  void shortcut(String key) => _send('shortcut', {'key': key});

  void pause() {
    _pausePreview();
    if (playback.state.playing) {
      playback.toggle();
    } else {
      // A song that is still loading would start after the pause.
      _pauseWhenPlaying =
          playback.state.busy ? playback.state.current.id : null;
    }
  }

  void _onMessage(Object? data) {
    if (isClosed) return;
    switch (EmbedCommand.tryParse(data)) {
      case EmbedModeCommand(:final mini):
        emit(EmbedState(
            mini: mini, dark: state.dark, reducedMotion: state.reducedMotion));
      case EmbedAppearanceCommand(:final dark, :final reducedMotion):
        emit(EmbedState(
            mini: state.mini,
            dark: dark ?? state.dark,
            reducedMotion: reducedMotion));
      case EmbedPauseCommand():
        pause();
      case null:
        break;
    }
  }

  /// Runs on every progress tick, so it only compares a few fields.
  void _report() {
    final now = playback.state;
    if (_pauseWhenPlaying case final id?
        when now.playing || !now.busy || now.current.id != id) {
      _pauseWhenPlaying = null;
      // Not from inside the state change that reported it. Another song means
      // the listener chose again.
      if (now.playing && now.current.id == id) scheduleMicrotask(pause);
    }
    if (!_ready || isClosed) return;
    final hasTrack = _hasTrack();
    final next = (
      hasTrack: hasTrack,
      // Loading the next song or buffering is not a pause.
      playing: hasTrack &&
          (now.playing ||
              now.busy &&
                  _pauseWhenPlaying == null &&
                  (_sent?.playing ?? false)),
      title: hasTrack ? now.current.title : '',
      artist: hasTrack ? now.current.artist : '',
    );
    if (next != _sent) {
      _sent = next;
      _send('state', {
        'hasTrack': next.hasTrack,
        'playing': next.playing,
        'title': next.title,
        'artist': next.artist,
      });
    }
    if (now.error && !_playbackFailed) {
      _send('error', {'code': 'playback_unavailable'});
    }
    _playbackFailed = now.error;
    final catalogFailed = catalog.state.error.isNotEmpty;
    if (catalogFailed && !_catalogFailed) {
      _send('error', {'code': 'catalog_unavailable'});
    }
    _catalogFailed = catalogFailed;
  }

  void _send(String type, [Map<String, Object?> fields = const {}]) =>
      port.send({'aria': embedProtocolVersion, 'type': type, ...fields});

  @override
  Future<void> close() async {
    RailPresence.instance.embedded = false;
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    return super.close();
  }
}
