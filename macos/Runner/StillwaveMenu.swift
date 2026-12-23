import Cocoa

/// The menu bar: the standard app, Edit, View and Window menus, plus Controls
/// and Go with the app's shortcuts (docs/MACOS.md D6).
///
/// A ⌘ key reaches Flutter first. The app's own shortcuts run there, so
/// those items here only show their keys and act when clicked; a click sends
/// the item's action name to Dart (`menu`). Keys Flutter leaves alone (⌘Q,
/// ⌘H, ⌘M, ⌘W, ⌘, and ⌃⌘F) fall through to these items and the system.
enum StillwaveMenu {
  static func install() {
    let bar = NSMenu()
    bar.addItem(submenu(appMenu()))
    bar.addItem(submenu(editMenu()))
    bar.addItem(submenu(viewMenu()))
    bar.addItem(submenu(controlsMenu()))
    bar.addItem(submenu(goMenu()))
    let window = windowMenu()
    bar.addItem(submenu(window))
    let help = helpMenu()
    bar.addItem(submenu(help))
    NSApp.mainMenu = bar
    NSApp.windowsMenu = window
    NSApp.helpMenu = help
  }

  private static let name = "Stillwave"
  private static let target = MenuTarget()

  private static func submenu(_ menu: NSMenu) -> NSMenuItem {
    let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
    item.submenu = menu
    return item
  }

  private static func system(
    _ title: String, _ action: Selector?, _ key: String = "",
    _ modifiers: NSEvent.ModifierFlags = .command
  ) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
    item.keyEquivalentModifierMask = modifiers
    return item
  }

  /// An item that sends [action] to Dart when clicked.
  private static func app(
    _ title: String, _ action: String, _ key: String = "",
    _ modifiers: NSEvent.ModifierFlags = .command
  ) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: #selector(MenuTarget.send(_:)), keyEquivalent: key)
    item.keyEquivalentModifierMask = modifiers
    item.target = target
    item.representedObject = action
    return item
  }

  private static func key(_ special: Int) -> String {
    String(Character(UnicodeScalar(special)!))
  }

  private static func appMenu() -> NSMenu {
    let menu = NSMenu(title: name)
    menu.addItem(system("About \(name)", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""))
    menu.addItem(.separator())
    let settings = NSMenuItem(title: "Settings…", action: #selector(MenuTarget.settings), keyEquivalent: ",")
    settings.target = target
    menu.addItem(settings)
    menu.addItem(.separator())
    let services = NSMenuItem(title: "Services", action: nil, keyEquivalent: "")
    let servicesMenu = NSMenu(title: "Services")
    services.submenu = servicesMenu
    NSApp.servicesMenu = servicesMenu
    menu.addItem(services)
    menu.addItem(.separator())
    menu.addItem(system("Hide \(name)", #selector(NSApplication.hide(_:)), "h"))
    menu.addItem(system("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]))
    menu.addItem(system("Show All", #selector(NSApplication.unhideAllApplications(_:))))
    menu.addItem(.separator())
    menu.addItem(system("Quit \(name)", #selector(NSApplication.terminate(_:)), "q"))
    return menu
  }

  /// Text fields in Flutter take these through the responder chain.
  private static func editMenu() -> NSMenu {
    let menu = NSMenu(title: "Edit")
    menu.addItem(system("Undo", Selector(("undo:")), "z"))
    menu.addItem(system("Redo", Selector(("redo:")), "z", [.command, .shift]))
    menu.addItem(.separator())
    menu.addItem(system("Cut", #selector(NSText.cut(_:)), "x"))
    menu.addItem(system("Copy", #selector(NSText.copy(_:)), "c"))
    menu.addItem(system("Paste", #selector(NSText.paste(_:)), "v"))
    menu.addItem(system("Select All", #selector(NSText.selectAll(_:)), "a"))
    return menu
  }

  private static func viewMenu() -> NSMenu {
    let menu = NSMenu(title: "View")
    menu.addItem(app("Refresh Home", "refresh", "r", [.command, .shift]))
    menu.addItem(.separator())
    menu.addItem(system("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]))
    return menu
  }

  private static func controlsMenu() -> NSMenu {
    let menu = NSMenu(title: "Controls")
    // Space plays and pauses in the app; a menu key would steal it from
    // text fields, so this item has none.
    menu.addItem(app("Play or Pause", "playPause"))
    menu.addItem(app("Next", "next", key(NSRightArrowFunctionKey)))
    menu.addItem(app("Previous", "previous", key(NSLeftArrowFunctionKey)))
    menu.addItem(.separator())
    menu.addItem(app("Shuffle", "shuffle", "s"))
    menu.addItem(app("Repeat", "repeat", "r"))
    menu.addItem(.separator())
    menu.addItem(app("Increase Volume", "volumeUp", key(NSUpArrowFunctionKey)))
    menu.addItem(app("Decrease Volume", "volumeDown", key(NSDownArrowFunctionKey)))
    menu.addItem(.separator())
    menu.addItem(app("Like Song", "like", "l"))
    return menu
  }

  private static func goMenu() -> NSMenu {
    let menu = NSMenu(title: "Go")
    menu.addItem(app("Back", "back", "["))
    menu.addItem(.separator())
    menu.addItem(app("Home", "home", "1"))
    menu.addItem(app("Search", "search", "2"))
    menu.addItem(app("Library", "library", "3"))
    menu.addItem(app("Explore", "explore", "4"))
    menu.addItem(.separator())
    menu.addItem(app("Find", "search", "f"))
    menu.addItem(app("Player", "player", "p"))
    menu.addItem(app("Queue", "queue", "u", [.command, .option]))
    menu.addItem(app("Lyrics", "lyrics", "y"))
    return menu
  }

  private static func windowMenu() -> NSMenu {
    let menu = NSMenu(title: "Window")
    menu.addItem(system("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"))
    menu.addItem(system("Zoom", #selector(NSWindow.performZoom(_:))))
    menu.addItem(system("Close", #selector(NSWindow.performClose(_:)), "w"))
    menu.addItem(.separator())
    menu.addItem(system("Bring All to Front", #selector(NSApplication.arrangeInFront(_:))))
    return menu
  }

  private static func helpMenu() -> NSMenu {
    let menu = NSMenu(title: "Help")
    menu.addItem(app("Keyboard Shortcuts", "shortcuts", "/"))
    return menu
  }
}

/// Receives the app items' clicks.
private final class MenuTarget: NSObject {
  @objc func send(_ sender: NSMenuItem) {
    guard let action = sender.representedObject as? String else { return }
    showWindow()
    StillwaveHost.shared?.menu(action)
  }

  @objc func settings() {
    showWindow()
    StillwaveHost.shared?.launch("--open=settings")
  }

  private func showWindow() {
    guard let window = NSApp.windows.first(where: { $0 is MainFlutterWindow }) else { return }
    if !window.isVisible { window.makeKeyAndOrderFront(nil) }
  }
}
