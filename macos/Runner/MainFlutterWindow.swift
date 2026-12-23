import Cocoa
import FlutterMacOS

/// The one Stillwave window. The Flutter content runs under a transparent
/// title bar, so the traffic lights sit over the app's own top bar (the
/// desktop shell leaves room for them). Size and position are remembered.
class MainFlutterWindow: NSWindow, NSWindowDelegate {
  private(set) var host: StillwaveHost?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    titleVisibility = .hidden
    titlebarAppearsTransparent = true
    styleMask.insert(.fullSizeContentView)
    isMovableByWindowBackground = false
    minSize = NSSize(width: 520, height: 600)
    collectionBehavior.insert(.fullScreenPrimary)
    // Dark by default, like the app; Dart updates it with the theme.
    appearance = NSAppearance(named: .darkAqua)
    backgroundColor = NSColor(red: 0x14 / 255, green: 0x16 / 255, blue: 0x17 / 255, alpha: 1)
    if !setFrameUsingName("StillwaveMain") {
      setContentSize(NSSize(width: 1280, height: 800))
      center()
    }
    setFrameAutosaveName("StillwaveMain")
    delegate = self

    RegisterGeneratedPlugins(registry: flutterViewController)
    host = StillwaveHost(messenger: flutterViewController.engine.binaryMessenger, window: self)

    super.awakeFromNib()
    // After the nib's own menu bar is in place.
    DispatchQueue.main.async { StillwaveMenu.install() }
  }

  /// The title bar disappears in full screen; the app drops its title band.
  func windowDidEnterFullScreen(_ notification: Notification) {
    host?.fullScreenChanged(true)
  }

  func windowDidExitFullScreen(_ notification: Notification) {
    host?.fullScreenChanged(false)
  }

  /// Closing hides the window and playback continues (Dock click reopens),
  /// unless the "keep playing when closed" setting is off.
  func windowShouldClose(_ sender: NSWindow) -> Bool {
    if host?.keepRunningWhenClosed ?? true {
      orderOut(nil)
      return false
    }
    NSApp.terminate(nil)
    return false
  }
}
