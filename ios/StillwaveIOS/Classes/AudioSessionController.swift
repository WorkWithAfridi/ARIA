import AVFoundation
import Foundation

/// The app's `AVAudioSession`: the `.playback` category (plays with the silent
/// switch on, on the lock screen and in the background, with the `audio`
/// background mode), activation while music plays, and recovery from
/// interruptions, route changes and media services resets.
///
/// Dart owns the play state. Events that should change it (a phone call,
/// unplugged headphones) are sent as the same `button` commands the lock
/// screen sends, through [onCommand].
final class AudioSessionController {
  static let shared = AudioSessionController()

  /// `play` or `pause`, delivered on the main thread.
  var onCommand: ((String) -> Void)?

  private var configured = false
  private var playing = false
  /// Set when an interruption paused music that was playing.
  private var pausedByInterruption = false

  private init() {}

  func configure() {
    guard !configured else { return }
    configured = true
    applyCategory()
    let center = NotificationCenter.default
    let session = AVAudioSession.sharedInstance()
    center.addObserver(self, selector: #selector(interrupted(_:)),
                       name: AVAudioSession.interruptionNotification, object: session)
    center.addObserver(self, selector: #selector(routeChanged(_:)),
                       name: AVAudioSession.routeChangeNotification, object: session)
    center.addObserver(self, selector: #selector(servicesReset(_:)),
                       name: AVAudioSession.mediaServicesWereResetNotification, object: session)
  }

  /// Setting the category does not interrupt other apps; activating does, so
  /// that waits for the first play.
  private func applyCategory() {
    do {
      try AVAudioSession.sharedInstance().setCategory(
        .playback, mode: .default, policy: .longFormAudio, options: [])
    } catch {
      NSLog("Stillwave: audio session category failed: \(error)")
    }
  }

  /// Dart reported the play state (each `media` update).
  func playbackChanged(playing: Bool) {
    guard playing != self.playing else { return }
    self.playing = playing
    if playing {
      pausedByInterruption = false
      do {
        try AVAudioSession.sharedInstance().setActive(true)
      } catch {
        NSLog("Stillwave: audio session activation failed: \(error)")
      }
    }
    // The session stays active while paused so the lock screen controls and
    // the Now Playing entry remain; iOS deactivates it if another app plays.
  }

  @objc private func interrupted(_ note: Notification) {
    guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
          let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
    switch type {
    case .began:
      // The system has already silenced us; tell Dart so its state matches.
      if playing {
        pausedByInterruption = true
        send("pause")
      }
    case .ended:
      let optionsRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
      let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
      if pausedByInterruption && options.contains(.shouldResume) {
        pausedByInterruption = false
        send("play")
      }
    @unknown default:
      break
    }
  }

  @objc private func routeChanged(_ note: Notification) {
    guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
          let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
    // Headphones unplugged or Bluetooth gone: never carry on out loud.
    if reason == .oldDeviceUnavailable && playing {
      send("pause")
    }
  }

  @objc private func servicesReset(_ note: Notification) {
    // Every session object is invalid now; set ours up again.
    applyCategory()
    if playing {
      try? AVAudioSession.sharedInstance().setActive(true)
    }
  }

  private func send(_ button: String) {
    if Thread.isMainThread {
      onCommand?(button)
    } else {
      DispatchQueue.main.async { [weak self] in self?.onCommand?(button) }
    }
  }
}
