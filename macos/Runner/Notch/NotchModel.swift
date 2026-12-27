import AppKit
import SwiftUI

/// What the notch player shows, from the `media` updates Dart sends
/// (docs/MACOS_NOTCH.md §5). Dart owns playback; this only mirrors it and
/// extrapolates the position between updates.
final class NotchModel: ObservableObject {
  enum Mode: Equatable { case compact, peek, expanded }

  @Published private(set) var hasTrack = false
  @Published private(set) var title = ""
  @Published private(set) var artist = ""
  @Published private(set) var album = ""
  @Published private(set) var artwork: NSImage?
  @Published private(set) var playing = false
  @Published private(set) var canNext = false
  @Published private(set) var canPrevious = false
  @Published private(set) var durationMs: Double = 0
  @Published private(set) var shuffle = false
  /// `off`, `all` or `one`.
  @Published private(set) var repeatMode = "off"
  @Published private(set) var liked = false
  @Published var volume: Double = 1

  @Published var mode: Mode = .compact
  @Published var hovering = false
  /// Whether the notch is camera hardware; a drawn notch shows the title.
  @Published var hardware = true
  @Published var notchSize = CGSize(width: 200, height: 32)
  @Published var reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

  /// Commands back to Dart over `aria/desktop` (`button`, `seek`, `menu`,
  /// `volume`), and host actions (`show`, `collapse`).
  var send: (String, Any?) -> Void = { _, _ in }
  /// Called when the song changes while compact, to show the peek.
  var onSongChange: () -> Void = {}

  private var positionMs: Double = 0
  private var positionAt = Date()
  private var songId = ""
  private var artworkURL = ""
  private var artworkTask: URLSessionDataTask?

  /// The position now, extrapolated from the last update.
  func position(at date: Date = Date()) -> Double {
    guard playing else { return positionMs }
    let elapsed = date.timeIntervalSince(positionAt) * 1000
    let value = positionMs + elapsed
    return durationMs > 0 ? min(value, durationMs) : value
  }

  func update(_ args: [String: Any]) {
    let has = args["hasTrack"] as? Bool ?? false
    hasTrack = has
    guard has else {
      playing = false
      songId = ""
      return
    }
    let id = args["songId"] as? String ?? ""
    let changed = !songId.isEmpty && id != songId
    songId = id
    title = args["title"] as? String ?? ""
    artist = args["artist"] as? String ?? ""
    album = args["album"] as? String ?? ""
    playing = args["playing"] as? Bool ?? false
    canNext = args["canNext"] as? Bool ?? false
    canPrevious = args["canPrevious"] as? Bool ?? false
    positionMs = (args["positionMs"] as? NSNumber)?.doubleValue ?? 0
    positionAt = Date()
    durationMs = (args["durationMs"] as? NSNumber)?.doubleValue ?? 0
    shuffle = args["shuffle"] as? Bool ?? false
    repeatMode = args["repeat"] as? String ?? "off"
    liked = args["liked"] as? Bool ?? false
    if let value = (args["volume"] as? NSNumber)?.doubleValue { volume = value }
    let url = args["artwork"] as? String ?? ""
    if url != artworkURL {
      artworkURL = url
      artwork = nil
      loadArtwork(url)
    }
    if changed { onSongChange() }
  }

  // MARK: Commands

  func togglePlay() { send("button", playing ? "pause" : "play") }
  func next() { send("button", "next") }
  func previous() { send("button", "previous") }

  func seek(to fraction: Double) {
    guard durationMs > 0 else { return }
    let target = max(0, min(1, fraction)) * durationMs
    positionMs = target
    positionAt = Date()
    objectWillChange.send()
    send("seek", Int(target))
  }

  private var lastVolumeSend = Date.distantPast

  /// Sets the slider value at once and sends it at most every 50 ms;
  /// [final] always sends.
  func setVolume(_ value: Double, final: Bool = false) {
    volume = max(0, min(1, value))
    let now = Date()
    guard final || now.timeIntervalSince(lastVolumeSend) > 0.05 else { return }
    lastVolumeSend = now
    send("volume", volume)
  }

  /// A menu action in the app (`shuffle`, `repeat`, `like`, `search`…).
  func action(_ name: String) { send("menu", name) }

  /// Shows the main window, then runs [name] there when given.
  func open(_ name: String? = nil) { send("show", name) }

  // MARK: Artwork

  private func loadArtwork(_ url: String) {
    artworkTask?.cancel()
    artworkTask = nil
    guard let remote = URL(string: url) else { return }
    if remote.isFileURL {
      // Local library covers.
      artwork = NSImage(contentsOf: remote)
      return
    }
    guard remote.scheme == "https" || remote.scheme == "http" else { return }
    let task = URLSession.shared.dataTask(with: remote) { [weak self] data, _, _ in
      guard let data = data, let image = NSImage(data: data) else { return }
      DispatchQueue.main.async {
        guard let self = self, self.artworkURL == url else { return }
        self.artwork = image
      }
    }
    artworkTask = task
    task.resume()
  }
}
