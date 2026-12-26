import Flutter
import UIKit

/// The iOS side of the `aria/desktop` channel. Same method names and
/// arguments as `macos/Runner/AriaHost.swift`, so the Dart client
/// (`DesktopPlatform`) is shared. iOS implements `media` and `reveal`; the
/// window, tray and other file methods have no iOS meaning and are reported
/// as not implemented, which the Dart client ignores.
///
/// - Dart → host: `media`, `reveal` (a downloaded file: the share sheet,
///   where Finder would show it on macOS).
/// - Host → Dart: `button` (`play`, `pause`, `next`, `previous`), `seek` (ms).
final class AriaHost {
  private let channel: FlutterMethodChannel
  private lazy var nowPlaying = NowPlayingController { [weak self] method, value in
    self?.channel.invokeMethod(method, arguments: value)
  }

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "aria/desktop", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    // Interruptions and unplugged headphones pause through the same path as
    // a lock screen tap, so Dart stays the one owner of the play state.
    AudioSessionController.shared.onCommand = { [weak self] button in
      self?.channel.invokeMethod("button", arguments: button)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "media":
      let hasTrack = args["hasTrack"] as? Bool ?? false
      let playing = hasTrack && (args["playing"] as? Bool ?? false)
      AudioSessionController.shared.playbackChanged(playing: playing)
      nowPlaying.update(args)
      result(nil)
    case "reveal":
      if let path = args["path"] as? String,
         FileManager.default.fileExists(atPath: path) {
        share(URL(fileURLWithPath: path))
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// The system share sheet for a file (save to Files, AirDrop, other apps).
  private func share(_ url: URL) {
    let window = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
    guard var top = window?.rootViewController else { return }
    while let presented = top.presentedViewController { top = presented }
    let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
    if let popover = sheet.popoverPresentationController {
      // iPad presents it as a popover, which needs an anchor.
      popover.sourceView = top.view
      popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY,
                                  width: 0, height: 0)
      popover.permittedArrowDirections = []
    }
    top.present(sheet, animated: true)
  }
}
