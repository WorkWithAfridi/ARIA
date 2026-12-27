part of '../../app/app.dart';

/// True when desktop shortcuts use ⌘ rather than Ctrl
/// ([Feature.commandKeyShortcuts], macOS).
bool get commandKeyShortcuts =>
    Features.current.has(Feature.commandKeyShortcuts);

/// [key] with the primary shortcut modifier: ⌘ on macOS, Ctrl elsewhere.
SingleActivator primaryShortcut(LogicalKeyboardKey key,
        {bool shift = false, bool alt = false}) =>
    SingleActivator(key,
        control: !commandKeyShortcuts,
        meta: commandKeyShortcuts,
        shift: shift,
        alt: alt);

/// Whether the primary modifier is held, e.g. to pick several rows with a
/// click (on macOS Ctrl+click is a right click, so ⌘ picks instead).
bool get primaryModifierPressed {
  final keyboard = HardwareKeyboard.instance;
  return commandKeyShortcuts
      ? keyboard.isMetaPressed
      : keyboard.isControlPressed;
}

/// A shortcut label written for Windows (`Ctrl+S`, `Alt+←`, `F11`) in the
/// platform's notation: `⌘S`, `⌥←`, `⌃⌘F` on macOS.
String shortcutLabel(String label) {
  if (!commandKeyShortcuts) return label;
  return label
      .replaceAll('Ctrl+Shift+R', '⇧⌘R')
      .replaceAll('Ctrl+Q', '⌥⌘U')
      .replaceAll('Alt+←', '⌘[')
      .replaceAll('F11', '⌃⌘F')
      .replaceAll('Ctrl+', '⌘')
      .replaceAll('Ctrl ', '⌘')
      .replaceAll('Shift+', '⇧');
}

/// Keyboard control for the desktop shell. Bindings without a modifier are
/// ignored while a text field has focus, so typing never triggers playback.
/// On macOS the same actions are in the menu bar; a menu click arrives as a
/// [DesktopPlatform.menuCommands] name and runs the matching action here.
class DesktopShortcuts extends StatefulWidget {
  const DesktopShortcuts(
      {super.key,
      required this.s,
      required this.navigatorKey,
      required this.child});
  final MusicSession s;
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  State<DesktopShortcuts> createState() => _DesktopShortcutsState();
}

class _DesktopShortcutsState extends State<DesktopShortcuts> {
  StreamSubscription<String>? _menu;

  MusicSession get s => widget.s;
  GlobalKey<NavigatorState> get navigatorKey => widget.navigatorKey;

  static bool get _typing => isTextFieldFocused;

  @override
  void initState() {
    super.initState();
    if (Features.current.has(Feature.nativeTitleBar)) {
      _menu = DesktopPlatform.instance.menuCommands
          .listen((name) => _actions()[name]?.call());
    }
  }

  @override
  void dispose() {
    unawaited(_menu?.cancel());
    super.dispose();
  }

  void _showHelp() {
    final context = navigatorKey.currentContext;
    if (context != null) showShortcutHelp(context);
  }

  void _tab(int tab) {
    navigatorKey.currentState?.popUntil((r) => r.isFirst);
    s.selectTab(tab);
  }

  /// F5: refresh Home when it is the page in front.
  void _refresh() {
    final navigator = navigatorKey.currentState;
    if (s.tab == NavigationViewModel.home && !(navigator?.canPop() ?? false)) {
      unawaited(s.refreshHome());
    }
  }

  void _seekBy(int seconds) {
    if (s.busy) return;
    s.seek((s.position + seconds).clamp(0, s.duration));
  }

  void _togglePlayer() {
    final navigator = navigatorKey.currentState;
    if (navigator == null) return;
    if (navigator.canPop()) {
      navigator.maybePop();
    } else if (s.hasCurrent) {
      openPlayer(navigator.context, s);
    }
  }

  /// Every modified-key action by name; the names are the macOS menu's.
  Map<String, VoidCallback> _actions() {
    final desktop = desktopController;
    return {
      'playPause': () {
        if (!s.busy) s.toggle();
      },
      'next': () => s.next(),
      'previous': () => s.next(-1),
      'volumeUp': () => desktop.nudgeVolume(.05),
      'volumeDown': () => desktop.nudgeVolume(-.05),
      'shuffle': () => s.setShuffle(!s.shuffle),
      'repeat': s.cycleRepeat,
      'like': () {
        if (s.hasCurrent) s.like(s.current);
      },
      'home': () => _tab(NavigationViewModel.home),
      'search': () {
        _tab(NavigationViewModel.search);
        if (_compact) DesktopSearch.instance.requestFocus();
      },
      'library': () => _tab(NavigationViewModel.library),
      'explore': () => _tab(NavigationViewModel.explore),
      'player': _togglePlayer,
      'queue': () => desktop.togglePanel(DesktopPanel.queue),
      'lyrics': () => desktop.togglePanel(DesktopPanel.lyrics),
      // The notch player opens these; they never close the panel.
      'showQueue': () => desktop.selectPanel(DesktopPanel.queue),
      'showLyrics': () => desktop.selectPanel(DesktopPanel.lyrics),
      // docs/LYRICS.md: shift the playing song's lyrics by 0.1 s.
      'lyricsEarlier': () => _nudgeLyrics(-100),
      'lyricsLater': () => _nudgeLyrics(100),
      'lyricsReset': () => _nudgeLyrics(0),
      'shortcuts': _showHelp,
      'back': () => navigatorKey.currentState?.maybePop(),
      'refresh': _refresh,
    };
  }

  @override
  Widget build(BuildContext context) {
    final a = _actions();
    final mac = commandKeyShortcuts;
    return CallbackShortcuts(
        bindings: {
          primaryShortcut(LogicalKeyboardKey.arrowUp): a['volumeUp']!,
          primaryShortcut(LogicalKeyboardKey.arrowDown): a['volumeDown']!,
          primaryShortcut(LogicalKeyboardKey.keyS): a['shuffle']!,
          primaryShortcut(LogicalKeyboardKey.keyR): a['repeat']!,
          primaryShortcut(LogicalKeyboardKey.keyL): a['like']!,
          primaryShortcut(LogicalKeyboardKey.digit1): a['home']!,
          primaryShortcut(LogicalKeyboardKey.digit2): () =>
              _tab(NavigationViewModel.search),
          primaryShortcut(LogicalKeyboardKey.digit3): a['library']!,
          primaryShortcut(LogicalKeyboardKey.digit4): a['explore']!,
          primaryShortcut(LogicalKeyboardKey.keyF): a['search']!,
          primaryShortcut(LogicalKeyboardKey.keyP): a['player']!,
          // ⌘Q quits on macOS, so the queue moves to ⌥⌘U (as in Music).
          if (mac)
            primaryShortcut(LogicalKeyboardKey.keyU, alt: true): a['queue']!
          else
            primaryShortcut(LogicalKeyboardKey.keyQ): a['queue']!,
          primaryShortcut(LogicalKeyboardKey.keyY): a['lyrics']!,
          const SingleActivator(LogicalKeyboardKey.bracketLeft, alt: true):
              a['lyricsEarlier']!,
          const SingleActivator(LogicalKeyboardKey.bracketRight, alt: true):
              a['lyricsLater']!,
          const SingleActivator(LogicalKeyboardKey.digit0, alt: true):
              a['lyricsReset']!,
          primaryShortcut(LogicalKeyboardKey.slash): a['shortcuts']!,
          if (mac)
            primaryShortcut(LogicalKeyboardKey.bracketLeft): a['back']!
          else
            const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true):
                a['back']!,
          // macOS has ⌃⌘F in the View menu; the system handles it.
          if (Features.current.has(Feature.desktopPlayer) && !mac)
            const SingleActivator(LogicalKeyboardKey.f11,
                    includeRepeats: false):
                () => unawaited(DesktopPlatform.instance.toggleFullscreen()),
          const SingleActivator(LogicalKeyboardKey.f5): _refresh,
          primaryShortcut(LogicalKeyboardKey.keyR, shift: true): _refresh,
        },
        child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: _plainKey,
            child: widget.child));
  }

  /// Shifts the playing song's lyrics; zero resets them.
  void _nudgeLyrics(int milliseconds) {
    if (!s.hasCurrent) return;
    final key = s.lyricsTimingKey(s.current);
    if (milliseconds == 0) {
      s.lyricsTiming.reset(key);
    } else {
      s.lyricsTiming.nudge(key, milliseconds);
    }
  }

  /// True while Explore is the page in front.
  bool get _onExplore =>
      Features.current.has(Feature.desktopExplore) &&
      s.tab == NavigationViewModel.explore &&
      !(navigatorKey.currentState?.canPop() ?? false);

  /// Keys with no modifier. They act only when no text field has focus, and
  /// they are *ignored* then (not swallowed), so typing a space or an M in
  /// search still types it.
  KeyEventResult _plainKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (_typing) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final keyboard = HardwareKeyboard.instance;
    final shift = keyboard.isShiftPressed;
    final modified = keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed;
    if (modified) return KeyEventResult.ignored;
    final desktop = desktopController;

    if (_onExplore && !shift) {
      final explore = s.explore;
      if (key == LogicalKeyboardKey.arrowDown ||
          key == LogicalKeyboardKey.keyJ ||
          key == LogicalKeyboardKey.pageDown) {
        unawaited(explore.step(1));
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowUp ||
          key == LogicalKeyboardKey.keyK ||
          key == LogicalKeyboardKey.pageUp) {
        unawaited(explore.step(-1));
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.space) {
        unawaited(explore.togglePlay());
        return KeyEventResult.handled;
      }
    }
    if (key == LogicalKeyboardKey.escape &&
        !shift &&
        Features.current.has(Feature.desktopPlayer)) {
      // Esc backs out of the page in front: the player, an artist page, a
      // dialog or a menu.
      final navigator = navigatorKey.currentState;
      if (navigator != null && navigator.canPop()) {
        unawaited(navigator.maybePop());
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.space && !shift) {
      if (!s.busy) s.toggle();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyM && !shift) {
      desktop.toggleMute();
      return KeyEventResult.handled;
    }
    if (shift && key == LogicalKeyboardKey.arrowRight) {
      _seekBy(5);
      return KeyEventResult.handled;
    }
    if (shift && key == LogicalKeyboardKey.arrowLeft) {
      _seekBy(-5);
      return KeyEventResult.handled;
    }
    if (shift && key == LogicalKeyboardKey.slash) {
      _showHelp();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }
}

/// Key label and what it does, for the help dialog and the docs.
const _shortcutHelp = <(String, String)>[
  ('Space', 'Play or pause'),
  ('Ctrl+→ / Ctrl+←', 'Next / previous song'),
  ('Shift+→ / Shift+←', 'Seek 5 seconds'),
  ('Ctrl+↑ / Ctrl+↓', 'Volume up / down'),
  ('M', 'Mute'),
  ('Ctrl+S / Ctrl+R', 'Shuffle / repeat'),
  ('Ctrl+L', 'Like the current song'),
  ('Ctrl+1 … Ctrl+4', 'Home, Search, Library, Explore'),
  ('Ctrl+F', 'Search'),
  ('Ctrl+P', 'Open or close the player'),
  ('Ctrl+Q / Ctrl+Y', 'Queue / lyrics panel'),
  ('Alt+[ / Alt+]', 'Lyrics 0.1 s earlier / later'),
  ('Alt+0', 'Reset the song’s lyrics timing'),
  ('Alt+← / Esc', 'Back, or close the player'),
  ('F5', 'Refresh Home'),
  ('F11', 'Toggle full screen'),
  ('↓ / J / PageDown', 'Explore: next song'),
  ('↑ / K / PageUp', 'Explore: previous song'),
  ('Space (in Explore)', 'Play or pause the clip'),
  ('? or Ctrl+/', 'This list'),
];

/// Key label and what it does, in the platform's notation.
List<(String, String)> get desktopShortcutHelp => [
      for (final (keys, action) in _shortcutHelp) (shortcutLabel(keys), action),
    ];

/// Keeps the volume and side panel state in step with the session.
class DesktopHost extends StatefulWidget {
  const DesktopHost({super.key, required this.s, required this.child});
  final MusicSession s;
  final Widget child;
  @override
  State<DesktopHost> createState() => _DesktopHostState();
}

class _DesktopHostState extends State<DesktopHost> {
  bool _attached = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_attached) return;
    _attached = true;
    unawaited(widget.s.attachDesktop(
        dockable: MediaQuery.sizeOf(context).width >= desktopDockWidth));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The shortcut list as a dialog.
void showShortcutHelp(BuildContext context) => showAppDialog<void>(
    context: context,
    builder: (c) => AppDialog(
        title: 'Keyboard shortcuts',
        width: 420,
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final row in desktopShortcutHelp)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.s4),
                child: Row(children: [
                  Expanded(
                      child: Text(row.$2,
                          style: Theme.of(c)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(color: c.studio.foreground))),
                  const SizedBox(width: Space.s12),
                  _ShortcutKeys(row.$1),
                ])),
        ]),
        secondary: DialogAction.close(c, label: 'Close')));

/// A shortcut ("Ctrl+P") as a quiet key cap.
class _ShortcutKeys extends StatelessWidget {
  const _ShortcutKeys(this.keys);
  final String keys;

  @override
  Widget build(BuildContext context) => DecoratedBox(
      decoration: BoxDecoration(
          color: context.studio.surfaceInteractive,
          borderRadius: BorderRadius.circular(Radii.compact)),
      child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: Space.s8, vertical: Space.s4),
          child: Text(keys,
              style: Theme.of(context)
                  .textTheme
                  .labelMedium
                  ?.copyWith(color: context.studio.foreground))));
}

/// Settings that only exist on desktop.
class DesktopSettingsSection extends StatelessWidget {
  const DesktopSettingsSection({super.key, this.s});

  /// The session, for settings it owns (Discord presence).
  final MusicSession? s;

  @override
  Widget build(BuildContext context) {
    final desktop = desktopController;
    return ListenableBuilder(
        listenable: desktop,
        builder: (context, _) =>
            _FlatSettingsSection(title: 'Desktop', children: [
              if (Features.current.has(Feature.trayPlayback))
                _SettingSwitch(
                    secondary: const PhosphorAssetIcon(name: 'minus-circle'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Keep playing when closed'),
                    subtitle: const Text(
                        'Closing the window hides ARIA in the tray. Quit from the tray menu.'),
                    value: desktop.closeToTray,
                    onChanged: desktop.setCloseToTray),
              if (Features.current.has(Feature.notchPlayer)) ...[
                _SettingSwitch(
                    secondary: const PhosphorAssetIcon(name: 'music-notes'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Player in the notch'),
                    subtitle: const Text(
                        'Show the playing song around the MacBook notch. Click it for controls.'),
                    value: desktop.notchPlayer,
                    onChanged: desktop.setNotchPlayer),
                if (desktop.notchPlayer)
                  _SettingSwitch(
                      secondary: const PhosphorAssetIcon(name: 'corners-out'),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Show on screens without a notch'),
                      subtitle: const Text(
                          'Draw the notch player at the top of the main screen.'),
                      value: desktop.notchAnyScreen,
                      onChanged: desktop.setNotchAnyScreen),
              ],
              if (desktop.devices.isNotEmpty)
                ListTile(
                    leading: const PhosphorAssetIcon(name: 'headphones'),
                    title: const Text('Audio output'),
                    subtitle: Text(desktop.devices
                        .firstWhere((d) => d.id == desktop.audioDevice,
                            orElse: () => AudioDeviceChoice.auto)
                        .label),
                    onTap: () => showOutputPicker(context)),
              if (desktop.canUseExclusive)
                _SettingSwitch(
                    secondary: const PhosphorAssetIcon(name: 'headphones'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Exclusive audio output'),
                    subtitle: const Text(
                        'Send audio straight to the device, skipping the Windows mixer. Other apps go silent while ARIA plays.'),
                    value: desktop.exclusiveAudio,
                    onChanged: desktop.setExclusiveAudio),
              if (s?.discordPresence case final DiscordPresence presence)
                ..._discordSettings(s!, presence),
              if (Features.current.has(Feature.desktopShell))
                ListTile(
                    leading: const PhosphorAssetIcon(name: 'list-plus'),
                    title: const Text('Keyboard shortcuts'),
                    subtitle:
                        Text(shortcutLabel('Space, Ctrl+arrows, Ctrl+1–4 and more')),
                    onTap: () => showShortcutHelp(context)),
            ]));
  }
}

/// "Show on Discord" and its privacy option (docs/DISCORD_PRESENCE.md).
List<Widget> _discordSettings(MusicSession s, DiscordPresence presence) {
  final prefs = s.preferences.state;
  return [
    ValueListenableBuilder(
        valueListenable: presence.status,
        builder: (context, status, _) => _SettingSwitch(
            secondary: const PhosphorAssetIcon(name: 'radio'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Show what I\'m listening to on Discord'),
            subtitle: Text(switch (status) {
              DiscordPresenceStatus.connected => 'Connected to Discord',
              DiscordPresenceStatus.waiting =>
                'Waiting for the Discord desktop app',
              DiscordPresenceStatus.off =>
                'Your Discord profile shows the song you\'re playing',
            }),
            value: prefs.discordPresence,
            onChanged: s.setDiscordPresence)),
    if (prefs.discordPresence)
      _SettingSwitch(
          secondary: const PhosphorAssetIcon(name: 'eye-slash'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Hide song titles on Discord'),
          subtitle: const Text('Show only "Listening to ARIA"'),
          value: prefs.discordHideTitles,
          onChanged: s.setDiscordHideTitles),
  ];
}
