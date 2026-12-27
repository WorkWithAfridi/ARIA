import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../app/contracts/settings_store.dart';
import '../../core/platform/features.dart';
import '../../domain/domain.dart';

enum DesktopPanel { nowPlaying, queue, lyrics }

/// Desktop-only view state: the side panel and the output volume. Remembered
/// between launches under its own preferences key so the main snapshot and
/// the phone layout never see it.
class DesktopController extends ChangeNotifier {
  DesktopController({required SettingsStore store}) : _store = store;

  final SettingsStore _store;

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

  /// The notch player shows on a MacBook notch (Feature.notchPlayer).
  bool notchPlayer = true;

  /// The notch player also shows on screens without a notch, drawn as a
  /// notch at the top centre of the main screen.
  bool notchAnyScreen = false;

  /// The saved output device id; `auto` follows the system default.
  String audioDevice = 'auto';

  /// WASAPI exclusive mode (desktopDsp): bit-perfect output, other apps muted.
  bool exclusiveAudio = false;
  ExclusiveAudioEngine? _exclusiveEngine;
  bool _loaded = false;
  VolumeAudioEngine? _engine;
  AudioDeviceAudioEngine? _devices;
  StreamSubscription<void>? _deviceSubscription;
  String? _pendingDevice;

  double get effectiveVolume => muted ? 0 : volume;

  /// Restores the saved state and attaches to the session's engine.
  /// [dockable] is whether the window is wide enough to dock the panel; the
  /// first launch opens it only then.
  Future<void> attach(AudioEngine? engine, {bool dockable = true}) async {
    _engine = engine is VolumeAudioEngine ? engine : null;
    _devices = engine is AudioDeviceAudioEngine ? engine : null;
    _exclusiveEngine = engine is ExclusiveAudioEngine ? engine : null;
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
      if (_pendingDevice == null && engine.selectedAudioDevice != audioDevice) {
        audioDevice = _devices!.selectedAudioDevice;
        unawaited(_save());
      }
      notifyListeners();
    });
    if (!_loaded) {
      _loaded = true;
      try {
        final raw = await _store.read();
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
          notchPlayer = map['notchPlayer'] as bool? ?? true;
          notchAnyScreen = map['notchAnyScreen'] as bool? ?? false;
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
      await _exclusiveEngine?.setExclusive(true);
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
      await _store.write(jsonEncode({
        'panelOpen': panelOpen,
        'panel': panel.name,
        'volume': volume,
        'muted': muted,
        'closeToTray': closeToTray,
        'notchPlayer': notchPlayer,
        'notchAnyScreen': notchAnyScreen,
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
      _exclusiveEngine != null && Features.current.has(Feature.desktopDsp);

  void setExclusiveAudio(bool value) {
    if (exclusiveAudio == value) return;
    exclusiveAudio = value;
    unawaited(_exclusiveEngine?.setExclusive(value));
    _changed();
  }

  void setCloseToTray(bool value) {
    if (closeToTray == value) return;
    closeToTray = value;
    _changed();
  }

  void setNotchPlayer(bool value) {
    if (notchPlayer == value) return;
    notchPlayer = value;
    _changed();
  }

  void setNotchAnyScreen(bool value) {
    if (notchAnyScreen == value) return;
    notchAnyScreen = value;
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
