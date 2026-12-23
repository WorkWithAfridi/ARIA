import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  private var mainWindow: NSWindow? {
    NSApp.windows.first { $0 is MainFlutterWindow }
  }

  /// The window hides on close; the app quits from the menu, ⌘Q or the Dock.
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    false
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    true
  }

  /// A Dock click with the window hidden brings it back.
  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag { showWindow() }
    return true
  }

  /// Playback controls and the same shortcuts as the Windows jump list.
  override func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
    let menu = NSMenu()
    menu.autoenablesItems = false
    let host = StillwaveHost.shared
    if host?.hasTrack == true {
      menu.addItem(item(host?.playing == true ? "Pause" : "Play", #selector(dockToggle)))
      let next = item("Next", #selector(dockNext))
      next.isEnabled = host?.canNext == true
      menu.addItem(next)
      let previous = item("Previous", #selector(dockPrevious))
      previous.isEnabled = host?.canPrevious == true
      menu.addItem(previous)
      menu.addItem(.separator())
    }
    menu.addItem(item("Play your mix", #selector(dockCommand(_:)), "--command=playMix"))
    menu.addItem(item("Shuffle liked songs", #selector(dockCommand(_:)), "--command=shuffleLiked"))
    menu.addItem(item("Search", #selector(dockCommand(_:)), "--open=search"))
    menu.addItem(item("Explore", #selector(dockCommand(_:)), "--open=explore"))
    menu.addItem(item("Downloads", #selector(dockCommand(_:)), "--open=downloads"))
    return menu
  }

  private func item(_ title: String, _ action: Selector, _ argument: String? = nil) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
    item.target = self
    item.representedObject = argument
    item.isEnabled = true
    return item
  }

  @objc private func dockToggle() { StillwaveHost.shared?.toggle() }
  @objc private func dockNext() { StillwaveHost.shared?.button("next") }
  @objc private func dockPrevious() { StillwaveHost.shared?.button("previous") }

  @objc private func dockCommand(_ sender: NSMenuItem) {
    guard let argument = sender.representedObject as? String else { return }
    if argument.hasPrefix("--open=") { showWindow() }
    StillwaveHost.shared?.launch(argument)
  }

  private func showWindow() {
    mainWindow?.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }
}
