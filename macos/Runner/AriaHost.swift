import Cocoa
import FlutterMacOS

/// The macOS side of the `aria/desktop` channel. Same methods and
/// arguments as `windows/runner/aria_host.cpp`, so the Dart client
/// (`DesktopPlatform`) is shared:
///
/// - Dart → host: `media`, `tray`, `toggleFullscreen`, `dark`, `jumpList`,
///   `pickFile`, `potoken`, `reveal`, `quit`, `notch` (macOS only).
/// - Host → Dart: `button`, `seek`, `tray`, `potoken`, `launch`,
///   `fullscreen`, `menu` and `volume` (macOS only).
final class AriaHost: NSObject {
  static private(set) var shared: AriaHost?

  private let channel: FlutterMethodChannel
  private weak var window: NSWindow?
  private lazy var nowPlaying = NowPlayingController { [weak self] method, value in
    self?.channel.invokeMethod(method, arguments: value)
  }
  private var browser: PoTokenWebView?
  /// The notch player (docs/MACOS_NOTCH.md), made on the first `notch`.
  private var notch: NotchController?

  /// Closing the window hides it and playback continues (the desktop
  /// "close to tray" setting); off means closing the window quits.
  private(set) var keepRunningWhenClosed = true
  private(set) var hasTrack = false
  private(set) var playing = false
  private(set) var canNext = false
  private(set) var canPrevious = false

  init(messenger: FlutterBinaryMessenger, window: NSWindow) {
    channel = FlutterMethodChannel(name: "aria/desktop", binaryMessenger: messenger)
    self.window = window
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    AriaHost.shared = self
  }

  // MARK: Dart → host

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "media":
      hasTrack = args["hasTrack"] as? Bool ?? false
      playing = args["playing"] as? Bool ?? false
      canNext = args["canNext"] as? Bool ?? false
      canPrevious = args["canPrevious"] as? Bool ?? false
      nowPlaying.update(args)
      notch?.update(args)
      result(nil)
    case "notch":
      let enabled = args["enabled"] as? Bool ?? false
      if enabled && notch == nil {
        notch = NotchController(
          send: { [weak self] method, value in self?.channel.invokeMethod(method, arguments: value) },
          show: { [weak self] action in self?.showWindow(then: action) })
      }
      notch?.configure(enabled: enabled, anyScreen: args["anyScreen"] as? Bool ?? false)
      result(nil)
    case "tray":
      keepRunningWhenClosed = args["closeToTray"] as? Bool ?? true
      result(nil)
    case "toggleFullscreen":
      window?.toggleFullScreen(nil)
      result(nil)
    case "dark":
      // Keeps the title bar and traffic lights readable on the app theme.
      let dark = args["dark"] as? Bool ?? true
      window?.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
      result(nil)
    case "jumpList":
      // The Dock menu (AppDelegate) is always there; nothing to register.
      result(nil)
    case "pickFile":
      pickFile(
        save: args["save"] as? Bool ?? false, folder: args["folder"] as? Bool ?? false,
        name: args["name"] as? String ?? "", result: result)
    case "potoken":
      potoken(args)
      result(nil)
    case "reveal":
      if let path = args["path"] as? String, !path.isEmpty {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
      }
      result(nil)
    case "quit":
      NSApp.terminate(nil)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// A backup file path from the system panel, or nil when cancelled.
  /// `folder` picks a music folder for the local library (docs/AUDIO_HIFI.md
  /// H4b). The app is not sandboxed, so the path stays readable later
  /// without a security-scoped bookmark.
  private func pickFile(save: Bool, folder: Bool, name: String, result: @escaping FlutterResult) {
    let finish: (URL?) -> Void = { url in result(url?.path) }
    if folder {
      let panel = NSOpenPanel()
      panel.canChooseDirectories = true
      panel.canChooseFiles = false
      panel.allowsMultipleSelection = false
      panel.prompt = "Add folder"
      present(panel) { $0 == .OK ? finish(panel.url) : finish(nil) }
    } else if save {
      let panel = NSSavePanel()
      panel.nameFieldStringValue = name.isEmpty ? "aria-backup.json" : name
      panel.allowedContentTypes = [.json]
      panel.canCreateDirectories = true
      present(panel) { $0 == .OK ? finish(panel.url) : finish(nil) }
    } else {
      let panel = NSOpenPanel()
      panel.allowedContentTypes = [.json]
      panel.allowsMultipleSelection = false
      panel.canChooseDirectories = false
      present(panel) { $0 == .OK ? finish(panel.url) : finish(nil) }
    }
  }

  private func present(_ panel: NSSavePanel, done: @escaping (NSApplication.ModalResponse) -> Void) {
    if let window = window, window.isVisible {
      panel.beginSheetModal(for: window, completionHandler: done)
    } else {
      done(panel.runModal())
    }
  }

  /// Drives the hidden browser that mints PoTokens (see PoTokenWebView).
  private func potoken(_ args: [String: Any]) {
    switch args["op"] as? String {
    case "load":
      let html = args["html"] as? String ?? ""
      if browser == nil {
        browser = PoTokenWebView { [weak self] json in
          self?.channel.invokeMethod("potoken", arguments: json)
        }
      }
      browser?.load(html: html)
    case "eval":
      browser?.eval(args["script"] as? String ?? "")
    case "close":
      browser?.close()
      browser = nil
    default:
      break
    }
  }

  // MARK: Host → Dart

  /// A Dock or menu command, delivered like a Windows launch argument
  /// (`--command=playMix`, `--open=search`).
  func launch(_ argument: String) {
    channel.invokeMethod("launch", arguments: argument)
  }

  func button(_ name: String) {
    channel.invokeMethod("button", arguments: name)
  }

  /// A menu bar click by action name (`next`, `queue`…).
  func menu(_ action: String) {
    channel.invokeMethod("menu", arguments: action)
  }

  func fullScreenChanged(_ fullScreen: Bool) {
    channel.invokeMethod("fullscreen", arguments: fullScreen)
  }

  /// Brings the main window forward, then runs a menu [action] once the
  /// window is key (the notch player's shortcuts).
  func showWindow(then action: String? = nil) {
    window?.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    guard let action = action else { return }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.menu(action) }
  }

  func toggle() {
    channel.invokeMethod("tray", arguments: "toggle")
  }
}
