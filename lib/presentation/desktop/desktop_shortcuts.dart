part of '../../app/app.dart';

/// Keyboard control for the desktop shell. Bindings without a modifier are
/// ignored while a text field has focus, so typing never triggers playback.
class DesktopShortcuts extends StatelessWidget {
  const DesktopShortcuts(
      {super.key,
      required this.s,
      required this.navigatorKey,
      required this.child});
  final MusicSession s;
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  static bool get _typing => isTextFieldFocused;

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

  @override
  Widget build(BuildContext context) {
    final desktop = DesktopController.instance;
    return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowUp, control: true):
              () => desktop.nudgeVolume(.05),
          const SingleActivator(LogicalKeyboardKey.arrowDown, control: true):
              () => desktop.nudgeVolume(-.05),
          const SingleActivator(LogicalKeyboardKey.keyS, control: true): () =>
              s.setShuffle(!s.shuffle),
          const SingleActivator(LogicalKeyboardKey.keyR, control: true):
              s.cycleRepeat,
          const SingleActivator(LogicalKeyboardKey.keyL, control: true): () {
            if (s.hasCurrent) s.like(s.current);
          },
          const SingleActivator(LogicalKeyboardKey.digit1, control: true): () =>
              _tab(NavigationViewModel.home),
          const SingleActivator(LogicalKeyboardKey.digit2, control: true): () =>
              _tab(NavigationViewModel.search),
          const SingleActivator(LogicalKeyboardKey.digit3, control: true): () =>
              _tab(NavigationViewModel.library),
          const SingleActivator(LogicalKeyboardKey.digit4, control: true): () =>
              _tab(NavigationViewModel.explore),
          const SingleActivator(LogicalKeyboardKey.keyF, control: true): () {
            _tab(NavigationViewModel.search);
            if (_compact) DesktopSearch.instance.requestFocus();
          },
          const SingleActivator(LogicalKeyboardKey.keyP, control: true):
              _togglePlayer,
          const SingleActivator(LogicalKeyboardKey.keyQ, control: true): () =>
              desktop.togglePanel(DesktopPanel.queue),
          const SingleActivator(LogicalKeyboardKey.keyY, control: true): () =>
              desktop.togglePanel(DesktopPanel.lyrics),
          const SingleActivator(LogicalKeyboardKey.slash, control: true): () =>
              _showHelp(),
          const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): () =>
              navigatorKey.currentState?.maybePop(),
          if (Features.current.has(Feature.desktopPlayer))
            const SingleActivator(LogicalKeyboardKey.f11,
                    includeRepeats: false):
                () => unawaited(DesktopPlatform.instance.toggleFullscreen()),
          const SingleActivator(LogicalKeyboardKey.f5): _refresh,
          const SingleActivator(LogicalKeyboardKey.keyR,
              control: true, shift: true): _refresh,
        },
        child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: _plainKey,
            child: child));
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
    final desktop = DesktopController.instance;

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
const desktopShortcutHelp = <(String, String)>[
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
  ('Alt+← / Esc', 'Back, or close the player'),
  ('F5', 'Refresh Home'),
  ('F11', 'Toggle full screen'),
  ('↓ / J / PageDown', 'Explore: next song'),
  ('↑ / K / PageUp', 'Explore: previous song'),
  ('Space (in Explore)', 'Play or pause the clip'),
  ('? or Ctrl+/', 'This list'),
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
    unawaited(DesktopController.instance.attach(widget.s,
        dockable: MediaQuery.sizeOf(context).width >= desktopDockWidth));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The shortcut list as a dialog.
void showShortcutHelp(BuildContext context) => showDialog<void>(
    context: context,
    builder: (c) => AppDialog(
            title: const Text('Keyboard shortcuts'),
            content: SizedBox(
                width: 420,
                child: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final row in desktopShortcutHelp)
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(children: [
                          Expanded(child: Text(row.$2)),
                          Text(row.$1, style: Theme.of(c).textTheme.labelLarge),
                        ])),
                ]))),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(c), child: const Text('Close'))
            ]));

/// Settings that only exist on desktop.
class DesktopSettingsSection extends StatelessWidget {
  const DesktopSettingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final desktop = DesktopController.instance;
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
                        'Closing the window hides Stillwave in the tray. Quit from the tray menu.'),
                    value: desktop.closeToTray,
                    onChanged: desktop.setCloseToTray),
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
                        'Send audio straight to the device, skipping the Windows mixer. Other apps go silent while Stillwave plays.'),
                    value: desktop.exclusiveAudio,
                    onChanged: desktop.setExclusiveAudio),
              if (Features.current.has(Feature.desktopShell))
                ListTile(
                    leading: const PhosphorAssetIcon(name: 'list-plus'),
                    title: const Text('Keyboard shortcuts'),
                    subtitle:
                        const Text('Space, Ctrl+arrows, Ctrl+1–4 and more'),
                    onTap: () => showShortcutHelp(context)),
            ]));
  }
}
