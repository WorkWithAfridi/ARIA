import Flutter
import UIKit

/// The iOS side of the `stillwave/desktop` channel. Same method names and
/// arguments as `macos/Runner/StillwaveHost.swift`, so the Dart client
/// (`DesktopPlatform`) is shared. iOS implements only `media`; the window,
/// tray and file methods have no iOS meaning and are reported as not
/// implemented, which the Dart client ignores.
///
/// - Dart → host: `media`.
/// - Host → Dart: `button` (`play`, `pause`, `next`, `previous`), `seek` (ms).
final class StillwaveHost {
  private let channel: FlutterMethodChannel
  private lazy var nowPlaying = NowPlayingController { [weak self] method, value in
    self?.channel.invokeMethod(method, arguments: value)
  }

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "stillwave/desktop", binaryMessenger: messenger)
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
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
