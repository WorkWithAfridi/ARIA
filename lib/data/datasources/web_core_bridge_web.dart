import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:web/web.dart' as web;

@JS('ariaCore')
external _WebCore? get _core;

/// The folder of this version's files, set in `web/index.html`.
@JS('ariaBase')
external String? get _base;

extension type _WebCore(JSObject _) implements JSObject {
  external JSPromise<JSString> call(String method, String argumentsJson);
}

/// `MediaSessionActionDetails`, which package:web leaves out.
extension type _ActionDetails(JSObject _) implements JSObject {
  external double? get seekTime;
}

Future<_WebCore>? _loading;

/// Adds the core's script on first use, so it does not hold up first paint.
Future<_WebCore> _load() {
  final ready = Completer<_WebCore>();
  final script = web.HTMLScriptElement()
    ..src = '${_base ?? ''}core/aria-core.js';
  void fail() {
    script.remove();
    _loading = null; // The next call tries again.
    ready.completeError(PlatformException(
        code: 'engine_unavailable', message: 'The music core did not load.'));
  }

  script.onload = (web.Event _) {
    final core = _core;
    core == null ? fail() : ready.complete(core);
  }.toJS;
  script.onerror = ((JSAny? _) => fail()).toJS;
  web.document.head!.append(script);
  return ready.future;
}

/// See the stub.
Future<String> callWebCore(String method, String argumentsJson) async {
  final core = await (_loading ??= _load());
  return (await core.call(method, argumentsJson).toDart).toDart;
}

/// See the stub. The same methods as `windows/runner` and `macos/Runner`, as
/// far as a page has them: `media` (Media Session) and `toggleFullscreen`.
void installWebHost() {
  final channel = MethodChannel(
      'aria/desktop', const StandardMethodCodec(), webPluginRegistrar);
  final session = web.window.navigator.mediaSession;

  void on(String action, void Function(_ActionDetails) run) {
    try {
      session.setActionHandler(action, run.toJS);
    } catch (_) {
      // This browser does not know the action.
    }
  }

  for (final (action, button) in const [
    ('play', 'play'),
    ('pause', 'pause'),
    ('nexttrack', 'next'),
    ('previoustrack', 'previous'),
  ]) {
    on(action, (_) => channel.invokeMethod<void>('button', button));
  }
  on(
      'seekto',
      (details) => channel.invokeMethod<void>(
          'seek', ((details.seekTime ?? 0) * 1000).round()));

  channel.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'media':
        _showMedia(session, call.arguments as Map);
      case 'openUrl':
        final url = (call.arguments as Map)['url'];
        if (url is String && url.startsWith('https://')) {
          web.window.open(url, '_blank', 'noopener');
        }
      case 'toggleFullscreen':
        if (web.document.fullscreenElement == null) {
          await web.document.documentElement?.requestFullscreen().toDart;
        } else {
          await web.document.exitFullscreen().toDart;
        }
    }
    return null;
  });
}

void _showMedia(web.MediaSession session, Map<Object?, Object?> info) {
  if (info['hasTrack'] != true) {
    session
      ..metadata = null
      ..playbackState = 'none';
    return;
  }
  final artwork = info['artwork'] as String? ?? '';
  session
    ..metadata = web.MediaMetadata(web.MediaMetadataInit(
        title: info['title'] as String? ?? '',
        artist: info['artist'] as String? ?? '',
        album: info['album'] as String? ?? '',
        artwork: [
          if (artwork.startsWith('http')) web.MediaImage(src: artwork),
        ].toJS))
    ..playbackState = info['playing'] == true ? 'playing' : 'paused';
  final duration = (info['durationMs'] as num? ?? 0) / 1000;
  final position = (info['positionMs'] as num? ?? 0) / 1000;
  // A position past the end is an error to the browser.
  if (duration > 0) {
    session.setPositionState(web.MediaPositionState(
        duration: duration,
        position: position.clamp(0, duration).toDouble()));
  }
}
