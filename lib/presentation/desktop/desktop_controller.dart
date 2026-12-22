part of '../../app/app.dart';

enum DesktopPanel { nowPlaying, queue, lyrics }

/// Desktop-only view state: the side panel and the output volume. Remembered
/// between launches under its own preferences key so the main snapshot and
/// the phone layout never see it.
class DesktopController extends ChangeNotifier {
  DesktopController._();
  static final DesktopController instance = DesktopController._();

  static const _key = 'stillwave.desktop';

  bool panelOpen = true;

  /// Which part of the panel was asked for: the top, or the lyrics or queue
  /// section to scroll to. All three share one column.
  DesktopPanel panel = DesktopPanel.nowPlaying;

  /// Counts requests to open or jump, so the panel scrolls once per click and
  /// not on every volume change.
  int reveals = 0;
  double volume = 1;
  bool muted = false;

  /// Closing the window keeps the music playing from the tray.
  bool closeToTray = true;

  /// The saved output device id; `auto` follows the system default.
  String audioDevice = 'auto';

  /// WASAPI exclusive mode (desktopDsp): bit-perfect output, other apps muted.
  bool exclusiveAudio = false;
  MpvAudioEngine? _mpv;
  bool _loaded = false;
  VolumeAudioEngine? _engine;
  AudioDeviceAudioEngine? _devices;
  StreamSubscription<void>? _deviceSubscription;
  String? _pendingDevice;

  double get effectiveVolume => muted ? 0 : volume;

  /// Restores the saved state and attaches to the session's engine.
  /// [dockable] is whether the window is wide enough to dock the panel; the
  /// first launch opens it only then.
  Future<void> attach(MusicSession session, {bool dockable = true}) async {
    final engine = session._engine;
    _engine = engine is VolumeAudioEngine ? engine : null;
    _devices = engine is AudioDeviceAudioEngine ? engine : null;
    _mpv = engine is MpvAudioEngine ? engine : null;
    await _deviceSubscription?.cancel();
    _deviceSubscription = _devices?.audioDeviceChanges.listen((_) {
      final engine = _devices!;
      // The saved device may show up after launch (Bluetooth reconnecting).
      if (_pendingDevice != null &&
          engine.audioDevices.any((d) => d.id == _pendingDevice)) {
        final id = _pendingDevice!;
        _pendingDevice = null;
        unawaited(engine.selectAudioDevice(id));
        return;
      }
      // Keep what the engine settled on (it falls back when a device goes).
      if (_pendingDevice == null &&
          engine.selectedAudioDevice != audioDevice) {
        audioDevice = _devices!.selectedAudioDevice;
        unawaited(_save());
      }
      notifyListeners();
    });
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
          audioDevice = map['audioDevice'] as String? ?? 'auto';
          exclusiveAudio = map['exclusiveAudio'] as bool? ?? false;
        }
      } catch (_) {
        // Defaults are fine.
      }
      notifyListeners();
    }
    await _engine?.setVolume(effectiveVolume);
    if (exclusiveAudio && Features.current.has(Feature.desktopDsp)) {
      await _mpv?.setExclusive(true);
    }
    final picker = _devices;
    if (picker != null && audioDevice != 'auto') {
      if (picker.audioDevices.any((d) => d.id == audioDevice)) {
        await picker.selectAudioDevice(audioDevice);
      } else {
        _pendingDevice = audioDevice;
      }
    }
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
            'audioDevice': audioDevice,
            'exclusiveAudio': exclusiveAudio,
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
      reveals++;
    }
    _changed();
  }

  /// Switches the open panel to [target] (the panel's own tabs).
  void selectPanel(DesktopPanel target) {
    if (panelOpen && panel == target) return;
    panelOpen = true;
    panel = target;
    reveals++;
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

  /// Whether this engine can take the device exclusively.
  bool get canUseExclusive =>
      _mpv != null && Features.current.has(Feature.desktopDsp);

  void setExclusiveAudio(bool value) {
    if (exclusiveAudio == value) return;
    exclusiveAudio = value;
    unawaited(_mpv?.setExclusive(value));
    _changed();
  }

  void setCloseToTray(bool value) {
    if (closeToTray == value) return;
    closeToTray = value;
    _changed();
  }

  /// Devices to offer, or empty when the engine cannot switch output.
  List<AudioDeviceChoice> get devices => _devices?.audioDevices ?? const [];

  Future<void> selectAudioDevice(String id) async {
    final engine = _devices;
    if (engine == null) return;
    _pendingDevice = null;
    await engine.selectAudioDevice(id);
    audioDevice = engine.selectedAudioDevice;
    _changed();
  }

  void nudgeVolume(double delta) => setVolume(effectiveVolume + delta);

  void toggleMute() {
    muted = !muted;
    unawaited(_engine?.setVolume(effectiveVolume));
    _changed();
  }
}
