part of '../app.dart';

/// Keeps the desktop shell in step with the session: the media flyout and
/// media keys, the tray, the title bar and the macOS notch player. Updates
/// are sent when the song, the play state, the transport, shuffle, repeat,
/// the like, the volume or a seek changes, never on every position tick.
class WindowsIntegration {
  WindowsIntegration(this._s, this._platform);
  final MusicSession _s;
  final DesktopPlatform _platform;
  final _subscriptions = <StreamSubscription<Object?>>[];
  Object? _lastKey;
  int _lastPosition = 0;
  DateTime _lastAt = DateTime.now();
  bool _started = false;
  bool? _lastLiked;
  double? _lastVolume;
  (bool, bool)? _lastNotch;

  bool get _media => Features.current.has(Feature.systemMediaControls);
  bool get _tray => Features.current.has(Feature.trayPlayback);
  bool get _notch => Features.current.has(Feature.notchPlayer);

  void start() {
    if (_started) return;
    _started = true;
    final engine = _s._engine;
    if (_media) {
      _subscriptions.addAll([
        _s.playback.stream.listen(_onPlayback),
        _platform.buttons.listen(_onButton),
        _platform.seeks.listen((position) => _s.seek(position.inSeconds)),
        _s.library.stream.listen((_) => _onLibrary()),
        _platform.volumes.listen(desktopController.setVolume),
      ]);
      desktopController.addListener(_onDesktop);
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
      final desktop = desktopController;
      desktop.addListener(_syncTray);
      _syncTray();
    }
    if (_notch) {
      desktopController.addListener(_syncNotch);
      _syncNotch();
    }
  }

  /// The notch player follows its two Desktop settings.
  void _syncNotch() {
    final desktop = desktopController;
    final next = (desktop.notchPlayer, desktop.notchAnyScreen);
    if (next == _lastNotch) return;
    _lastNotch = next;
    unawaited(_platform.notch(enabled: next.$1, anyScreen: next.$2));
  }

  /// A like or unlike of the playing song.
  void _onLibrary() {
    if (_s.liked == _lastLiked) return;
    _push();
  }

  /// A volume change from the app, a menu or the notch slider.
  void _onDesktop() {
    if (desktopController.effectiveVolume == _lastVolume) return;
    _push();
  }

  void _syncTray() => unawaited(_platform.tray(
      visible: true, closeToTray: desktopController.closeToTray));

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
      state.shuffle,
      state.repeatMode,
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
    final liked = has && _s.liked;
    final volume = desktopController.effectiveVolume;
    _lastLiked = liked;
    _lastVolume = volume;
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
      // The notch player (docs/MACOS_NOTCH.md); other hosts ignore them.
      'songId': song.id,
      'shuffle': state.shuffle,
      'repeat': state.repeatMode.name,
      'liked': liked,
      'volume': volume,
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
    desktopController.removeListener(_syncTray);
    desktopController.removeListener(_syncNotch);
    desktopController.removeListener(_onDesktop);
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
      WindowsIntegration(widget.s, DesktopPlatform.instance);
  Brightness? _brightness;

  @override
  void initState() {
    super.initState();
    unawaited(widget.s.attachDesktop().then((_) {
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
    unawaited(DesktopPlatform.instance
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
