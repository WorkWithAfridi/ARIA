part of '../../app/app.dart';

/// The desktop runner's side of the app: system media controls, the tray or
/// Dock menu, the title bar, file dialogs, the hidden PoToken browser and
/// launch commands. Channel `aria/desktop`, implemented by
/// `windows/runner` (C++) and `macos/Runner` (Swift) with the same methods;
/// a method a runner lacks is ignored.
///
/// It is also the [WidgetBridge] on desktop: a launch like
/// `aria.exe --command=shuffleLiked` (or a Dock menu item on macOS)
/// becomes the same [WidgetCommand] that an Android widget tap produces, so
/// the handling code is shared.
class DesktopPlatform implements WidgetBridge {
  DesktopPlatform({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('aria/desktop') {
    _channel.setMethodCallHandler(_onCall);
  }

  static final instance = DesktopPlatform();

  final MethodChannel _channel;
  final _buttons = StreamController<String>.broadcast();
  final _seeks = StreamController<Duration>.broadcast();
  final _tray = StreamController<String>.broadcast();
  final _volumes = StreamController<double>.broadcast();
  final _commands = StreamController<WidgetCommand>.broadcast();
  final _webview = StreamController<Map<String, Object?>>.broadcast();
  List<WidgetCommand> _pending = const [];

  /// Whether the window is full screen (macOS reports it; the title bar is
  /// hidden then, so the app drops its title band).
  final fullScreen = ValueNotifier<bool>(false);

  /// `play`, `pause`, `next` or `previous` from media keys and the flyout.
  Stream<String> get buttons => _buttons.stream;

  /// A seek from the media flyout's scrubber.
  Stream<Duration> get seeks => _seeks.stream;

  /// An exact volume (0–1) from the notch player's slider (macOS).
  Stream<double> get volumes => _volumes.stream;

  /// `toggle`, `next` or `previous` from the tray menu.
  Stream<String> get trayCommands => _tray.stream;

  final _menu = StreamController<String>.broadcast();

  /// Menu bar clicks by action name (macOS), e.g. `next` or `queue`.
  Stream<String> get menuCommands => _menu.stream;

  /// Command-line arguments of this launch, before the session exists.
  void setLaunchArguments(Iterable<String> arguments) {
    _pending = parseLaunchArguments(arguments);
  }

  Future<Object?> _onCall(MethodCall call) async {
    switch (call.method) {
      case 'button':
        _buttons.add(call.arguments as String);
      case 'seek':
        _seeks.add(Duration(milliseconds: (call.arguments as num).toInt()));
      case 'tray':
        _tray.add(call.arguments as String);
      case 'volume':
        _volumes.add((call.arguments as num).toDouble().clamp(0.0, 1.0));
      case 'potoken':
        // Events from the hidden WebView2 (JSON text from the runner).
        try {
          final event = jsonDecode(call.arguments as String);
          if (event is Map) _webview.add(Map<String, Object?>.from(event));
        } catch (_) {}
      case 'menu':
        _menu.add(call.arguments as String);
      case 'fullscreen':
        fullScreen.value = call.arguments == true;
      case 'launch':
        for (final command
            in parseLaunchArguments((call.arguments as String).split('\n'))) {
          _commands.add(command);
        }
    }
    return null;
  }

  /// `--open=search` and `--command=shuffleLiked` as widget commands.
  static List<WidgetCommand> parseLaunchArguments(Iterable<String> arguments) {
    final commands = <WidgetCommand>[];
    for (final argument in arguments) {
      if (argument.startsWith('--open=')) {
        final target = argument.substring('--open='.length);
        if (target.isNotEmpty)
          commands.add(WidgetCommand('open', {'target': target}));
      } else if (argument.startsWith('--command=')) {
        final type = argument.substring('--command='.length);
        if (type.isNotEmpty) commands.add(WidgetCommand(type));
      }
    }
    return commands;
  }

  Future<void> _invoke(String method, Map<String, Object?> arguments) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // Not running inside the Windows runner (tests).
    } on PlatformException {
      // The shell can refuse metadata; playback is unaffected.
    }
  }

  /// The current song for the media flyout and the tray tooltip.
  Future<void> media(Map<String, Object?> info) => _invoke('media', info);

  Future<void> tray({required bool visible, required bool closeToTray}) =>
      _invoke('tray', {'visible': visible, 'closeToTray': closeToTray});

  /// Shows or hides the notch player (macOS, docs/MACOS_NOTCH.md).
  /// [anyScreen] also draws it on screens without a notch.
  Future<void> notch({required bool enabled, required bool anyScreen}) =>
      _invoke('notch', {'enabled': enabled, 'anyScreen': anyScreen});

  /// Opens an `https:` page in a new tab. Only the browser's host has it.
  Future<void> openUrl(String url) => _invoke('openUrl', {'url': url});

  Future<void> toggleFullscreen() => _invoke('toggleFullscreen', const {});

  Future<void> setDarkTitleBar(bool dark) => _invoke('dark', {'dark': dark});

  /// Events from the hidden WebView2 that mints PoTokens: `ready` (with the
  /// user agent), `message` (a `PoTokenBridge` call), `error` and `dead`.
  Stream<Map<String, Object?>> get webviewEvents => _webview.stream;

  /// Drives that WebView2: `load` (html), `eval` (script) or `close`.
  Future<void> webview(String op,
          [Map<String, Object?> arguments = const {}]) =>
      _invoke('potoken', {'op': op, ...arguments});

  /// Taskbar jump list tasks (play mix, shuffle liked, search...).
  Future<void> jumpList(bool enabled) =>
      _invoke('jumpList', {'enabled': enabled});

  Future<void> quit() => _invoke('quit', const {});

  // --- WidgetBridge: launch arguments only; there are no widgets ----------

  @override
  Stream<WidgetCommand> get commands => _commands.stream;

  @override
  Future<void> update(Map<String, Object?> snapshot) async {}

  @override
  Future<List<WidgetCommand>> takePending() async {
    final pending = _pending;
    _pending = const [];
    return pending;
  }

  @override
  Future<bool> pin(String widget) async => false;
}

/// Per-user folders on desktop, from the environment the OS provides. The
/// conventional folder that exists decides, not a platform check:
/// `%LOCALAPPDATA%` on Windows, `~/Library/Application Support` on macOS,
/// the XDG data folder elsewhere.
class DesktopPaths {
  const DesktopPaths._();

  static String home([Map<String, String>? environment]) {
    final env = environment ?? io.Platform.environment;
    return env['USERPROFILE'] ??
        env['HOME'] ??
        (environment == null ? sandboxHome() : null) ??
        '.';
  }

  /// The app's container when the process has no environment: Dart on iOS
  /// sees none and runs in `/`, but its temporary folder is always
  /// `<container>/tmp`.
  static String? sandboxHome() {
    try {
      final temp = io.Directory.systemTemp;
      final parent = temp.parent.path;
      return temp.path.endsWith('${io.Platform.pathSeparator}tmp') &&
              parent != io.Platform.pathSeparator
          ? parent
          : null;
    } catch (_) {
      return null;
    }
  }

  /// Rebuildable app data (sidecar cache, update downloads).
  static String appData(
      [Map<String, String>? environment,
      bool Function(String path)? directoryExists]) {
    final env = environment ?? io.Platform.environment;
    final exists = directoryExists ?? (path) => io.Directory(path).existsSync();
    final sep = io.Platform.pathSeparator;
    final local = env['LOCALAPPDATA'];
    if (local != null && local.isNotEmpty) return '$local${sep}ARIA';
    final user =
        env['HOME'] ?? (environment == null ? sandboxHome() : null);
    if (user != null && user.isNotEmpty) {
      final support = '$user${sep}Library${sep}Application Support';
      if (exists(support)) return '$support${sep}ARIA';
      final xdg = env['XDG_DATA_HOME'];
      return xdg != null && xdg.isNotEmpty
          ? '$xdg${sep}aria'
          : '$user$sep.local${sep}share${sep}aria';
    }
    return '${env['TEMP'] ?? '.'}${sep}ARIA';
  }
}

/// Keeps the top of the window free for the macOS title bar and its traffic
/// lights ([Feature.nativeTitleBar]): every route, dialog and overlay starts
/// [height] below the top, so no control ever sits where the title bar takes
/// the clicks (it drags and zooms the window instead). The band is painted
/// with the theme surface, and with the rail colour on the left when the wide
/// desktop shell shows the rail. Full screen hides the title bar and the band.
class MacTitleBand extends StatelessWidget {
  const MacTitleBand({super.key, required this.child});
  final Widget child;

  /// The standard macOS title bar height.
  static const height = 28.0;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
      valueListenable: DesktopPlatform.instance.fullScreen,
      builder: (context, fullScreen, child) {
        if (fullScreen) return child!;
        final scheme = Theme.of(context).colorScheme;
        final wideShell = DesktopTokens.enabled &&
            Features.current.has(Feature.desktopShell) &&
            MediaQuery.sizeOf(context).width >= 760;
        return ColoredBox(
            color: scheme.surface,
            child: Column(children: [
              SizedBox(
                  height: height,
                  child: Row(children: [
                    if (wideShell)
                      SizedBox(
                          width: DesktopTokens.of(context).railWidth,
                          child: ColoredBox(
                              color: scheme.surfaceContainerLowest)),
                  ])),
              Expanded(child: child!),
            ]));
      },
      child: child);
}
