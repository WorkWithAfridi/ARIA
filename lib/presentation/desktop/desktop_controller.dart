part of '../../app/app.dart';

enum DesktopPanel { queue, lyrics }

/// Desktop-only view state: the side panel and the output volume. Remembered
/// between launches under its own preferences key so the main snapshot and
/// the phone layout never see it.
class DesktopController extends ChangeNotifier {
  DesktopController._();
  static final DesktopController instance = DesktopController._();

  static const _key = 'stillwave.desktop';

  bool panelOpen = true;
  DesktopPanel panel = DesktopPanel.queue;
  double volume = 1;
  bool muted = false;

  /// Closing the window keeps the music playing from the tray.
  bool closeToTray = true;
  bool _loaded = false;
  VolumeAudioEngine? _engine;

  double get effectiveVolume => muted ? 0 : volume;

  /// Restores the saved state and attaches to the session's engine.
  /// [dockable] is whether the window is wide enough to dock the panel; the
  /// first launch opens it only then.
  Future<void> attach(MusicSession session, {bool dockable = true}) async {
    final engine = session._engine;
    _engine = engine is VolumeAudioEngine ? engine : null;
    if (!_loaded) {
      _loaded = true;
      try {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString(_key);
        if (raw == null) panelOpen = dockable;
        if (raw != null) {
          final map = jsonDecode(raw) as Map<String, Object?>;
          panelOpen = map['panelOpen'] as bool? ?? panelOpen;
          panel = DesktopPanel.values
                  .where((p) => p.name == map['panel'])
                  .firstOrNull ??
              panel;
          volume = ((map['volume'] as num?)?.toDouble() ?? volume).clamp(0, 1);
          muted = map['muted'] as bool? ?? false;
          closeToTray = map['closeToTray'] as bool? ?? true;
        }
      } catch (_) {
        // Defaults are fine.
      }
      notifyListeners();
    }
    await _engine?.setVolume(effectiveVolume);
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          _key,
          jsonEncode({
            'panelOpen': panelOpen,
            'panel': panel.name,
            'volume': volume,
            'muted': muted,
            'closeToTray': closeToTray,
          }));
    } catch (_) {}
  }

  void _changed() {
    notifyListeners();
    unawaited(_save());
  }

  /// Opens [target], or closes the panel when it is already showing.
  void togglePanel(DesktopPanel target) {
    if (panelOpen && panel == target) {
      panelOpen = false;
    } else {
      panelOpen = true;
      panel = target;
    }
    _changed();
  }

  void closePanel() {
    if (!panelOpen) return;
    panelOpen = false;
    _changed();
  }

  void setVolume(double value) {
    volume = value.clamp(0.0, 1.0);
    if (volume > 0) muted = false;
    unawaited(_engine?.setVolume(effectiveVolume));
    _changed();
  }

  void setCloseToTray(bool value) {
    if (closeToTray == value) return;
    closeToTray = value;
    _changed();
  }

  void nudgeVolume(double delta) => setVolume(effectiveVolume + delta);

  void toggleMute() {
    muted = !muted;
    unawaited(_engine?.setVolume(effectiveVolume));
    _changed();
  }
}
