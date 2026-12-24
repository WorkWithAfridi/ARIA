import MediaPlayer
import UIKit

/// The lock screen, Control Center and headset/Bluetooth controls, from the
/// `media` updates Dart sends (song, play state, transport, position). Dart
/// sends on change and on seeks, never per tick; iOS extrapolates the position
/// from the elapsed time and the rate. Adapted from
/// `macos/Runner/NowPlayingController.swift` (UIImage, no `playbackState`).
final class NowPlayingController {
  private let send: (String, Any?) -> Void
  private var installed = false
  private var playing = false
  private var artworkURL = ""
  private var artwork: MPMediaItemArtwork?
  private var artworkTask: URLSessionDataTask?

  init(send: @escaping (String, Any?) -> Void) {
    self.send = send
  }

  func update(_ args: [String: Any]) {
    installCommands()
    let center = MPNowPlayingInfoCenter.default()
    let commands = MPRemoteCommandCenter.shared()
    guard args["hasTrack"] as? Bool == true else {
      center.nowPlayingInfo = nil
      playing = false
      return
    }
    playing = args["playing"] as? Bool ?? false
    let durationMs = (args["durationMs"] as? NSNumber)?.doubleValue ?? 0
    let positionMs = (args["positionMs"] as? NSNumber)?.doubleValue ?? 0
    var info: [String: Any] = [
      MPMediaItemPropertyTitle: args["title"] as? String ?? "",
      MPMediaItemPropertyArtist: args["artist"] as? String ?? "",
      MPNowPlayingInfoPropertyElapsedPlaybackTime: positionMs / 1000,
      MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0,
      MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
      MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
    ]
    if let album = args["album"] as? String, !album.isEmpty {
      info[MPMediaItemPropertyAlbumTitle] = album
    }
    if durationMs > 0 { info[MPMediaItemPropertyPlaybackDuration] = durationMs / 1000 }
    let url = args["artwork"] as? String ?? ""
    if url != artworkURL {
      artworkURL = url
      artwork = nil
      loadArtwork(url)
    }
    if let artwork = artwork { info[MPMediaItemPropertyArtwork] = artwork }
    center.nowPlayingInfo = info
    commands.nextTrackCommand.isEnabled = args["canNext"] as? Bool ?? false
    commands.previousTrackCommand.isEnabled = args["canPrevious"] as? Bool ?? false
  }

  private func installCommands() {
    guard !installed else { return }
    installed = true
    let commands = MPRemoteCommandCenter.shared()
    commands.playCommand.addTarget { [weak self] _ in
      self?.send("button", "play"); return .success
    }
    commands.pauseCommand.addTarget { [weak self] _ in
      self?.send("button", "pause"); return .success
    }
    commands.togglePlayPauseCommand.addTarget { [weak self] _ in
      guard let self = self else { return .commandFailed }
      self.send("button", self.playing ? "pause" : "play")
      return .success
    }
    commands.nextTrackCommand.addTarget { [weak self] _ in
      self?.send("button", "next"); return .success
    }
    commands.previousTrackCommand.addTarget { [weak self] _ in
      self?.send("button", "previous"); return .success
    }
    commands.changePlaybackPositionCommand.addTarget { [weak self] event in
      guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
      self?.send("seek", Int(event.positionTime * 1000))
      return .success
    }
  }

  /// Artwork is fetched once per song and added to the info when it lands.
  private func loadArtwork(_ url: String) {
    artworkTask?.cancel()
    artworkTask = nil
    guard let remote = URL(string: url), remote.scheme == "https" || remote.scheme == "http" else {
      return
    }
    let task = URLSession.shared.dataTask(with: remote) { [weak self] data, _, _ in
      guard let data = data, let image = UIImage(data: data) else { return }
      DispatchQueue.main.async {
        guard let self = self, self.artworkURL == url else { return }
        let art = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        self.artwork = art
        let center = MPNowPlayingInfoCenter.default()
        var info = center.nowPlayingInfo ?? [:]
        guard !info.isEmpty else { return }
        info[MPMediaItemPropertyArtwork] = art
        center.nowPlayingInfo = info
      }
    }
    artworkTask = task
    task.resume()
  }
}
