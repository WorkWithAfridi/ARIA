part of '../app.dart';

/// Keeps the Windows shell in step with the session: the media flyout and
/// media keys, the tray, and the title bar. Updates are sent when the song,
/// the play state, the transport or a seek changes, never on every position
/// tick.
class WindowsIntegration {
  WindowsIntegration(this._s, this._platform);
  final MusicSession _s;
  final WindowsPlatform _platform;
  final _subscriptions = <StreamSubscription<Object?>>[];
  Object? _lastKey;
  int _lastPosition = 0;
  DateTime _lastAt = DateTime.now();
  bool _started = false;

  bool get _media => Features.current.has(Feature.systemMediaControls);
  bool get _tray => Features.current.has(Feature.trayPlayback);

  void start() {
    if (_started) return;
    _started = true;
    final engine = _s._engine;
    if (_media) {
      _subscriptions.addAll([
        _s.playback.stream.listen(_onPlayback),
        _platform.buttons.listen(_onButton),
        _platform.seeks.listen((position) => _s.seek(position.inSeconds)),
      ]);
      if (engine is MpvAudioEngine) {
        engine.onTransport = (_, __) => _push();
      }
      _push();
    }
    if (Features.current.has(Feature.jumpList)) {
      unawaited(_platform.jumpList(true));
    }
    if (_tray) {
      _subscriptions.add(_platform.trayCommands.listen(_onTray));
      final desktop = DesktopController.instance;
      desktop.addListener(_syncTray);
      _syncTray();
    }
  }

  void _syncTray() => unawaited(_platform.tray(
      visible: true, closeToTray: DesktopController.instance.closeToTray));

  void _onPlayback(PlaybackState state) {
    final position = state.positionMilliseconds;
    final now = DateTime.now();
    // A seek is a position that is not where playback would have reached.
    final expected = _lastPosition +
        (state.playing ? now.difference(_lastAt).inMilliseconds : 0);
    final jumped = (position - expected).abs() > 2500;
    _lastPosition = position;
    _lastAt = now;
    final key = (
      state.current.id,
      state.playing,
      state.busy,
      state.queue.length,
      state.autoplay,
    );
    if (key == _lastKey && !jumped) return;
    _lastKey = key;
    _push();
  }

  void _push() {
    final state = _s.playback.state;
    final song = state.current;
    final engine = _s._engine;
    final has = _s.hasCurrent && song.title.trim().isNotEmpty;
    final canNext = engine is MpvAudioEngine
        ? engine.canNext
        : state.queue.length > 1 || state.autoplay;
    final canPrevious =
        engine is MpvAudioEngine ? engine.canPrevious : state.queue.isNotEmpty;
    unawaited(_platform.media({
      'hasTrack': has,
      'title': song.title,
      'artist': song.artist,
      'album': song.album,
      'artwork': song.artworkUrl ?? '',
      'playing': state.playing,
      'canNext': canNext,
      'canPrevious': canPrevious,
      'positionMs': state.positionMilliseconds,
      'durationMs': max(state.duration, song.duration) * 1000,
    }));
  }

  void _onButton(String button) {
    if (!_s.hasCurrent) return;
    switch (button) {
      case 'play':
        if (!_s.playing) _s.toggle();
      case 'pause':
        if (_s.playing) _s.toggle();
      case 'next':
        _s.next();
      case 'previous':
        _s.next(-1);
    }
  }

  void _onTray(String command) {
    switch (command) {
      case 'toggle':
        if (_s.hasCurrent) _s.toggle();
      case 'next':
        if (_s.hasCurrent) _s.next();
      case 'previous':
        if (_s.hasCurrent) _s.next(-1);
    }
  }

  Future<void> dispose() async {
    DesktopController.instance.removeListener(_syncTray);
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    final engine = _s._engine;
    if (engine is MpvAudioEngine) engine.onTransport = null;
  }
}

/// Starts [WindowsIntegration] and keeps the title bar on the theme.
class WindowsIntegrationHost extends StatefulWidget {
  const WindowsIntegrationHost(
      {super.key, required this.s, required this.child});
  final MusicSession s;
  final Widget child;
  @override
  State<WindowsIntegrationHost> createState() => _WindowsIntegrationHostState();
}

class _WindowsIntegrationHostState extends State<WindowsIntegrationHost> {
  late final WindowsIntegration _integration =
      WindowsIntegration(widget.s, WindowsPlatform.instance);
  Brightness? _brightness;

  @override
  void initState() {
    super.initState();
    unawaited(DesktopController.instance.attach(widget.s).then((_) {
      if (mounted) _integration.start();
    }));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!Features.current.has(Feature.windowChrome)) return;
    final brightness = Theme.of(context).brightness;
    if (brightness == _brightness) return;
    _brightness = brightness;
    unawaited(WindowsPlatform.instance
        .setDarkTitleBar(brightness == Brightness.dark));
  }

  @override
  void dispose() {
    unawaited(_integration.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
