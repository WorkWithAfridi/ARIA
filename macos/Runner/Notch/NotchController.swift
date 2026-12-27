import AppKit
import Combine
import SwiftUI

/// The borderless panel over the notch. It never activates ARIA, sits above
/// the menu bar on every Space and stays out of ⌘` and Mission Control. It
/// is not a full-screen auxiliary, so it does not draw over other apps'
/// full-screen windows (docs/MACOS_NOTCH.md §3.3).
final class NotchPanel: NSPanel {
  init() {
    super.init(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: true)
    isFloatingPanel = true
    level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
    collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false
    isMovable = false
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
    animationBehavior = .none
    title = "ARIA notch player"
  }

  /// Key only while expanded, so Escape and the sliders work; it never
  /// becomes the main window.
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }

  /// Borderless windows are kept below the menu bar by default; this one
  /// belongs on top of it.
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }
}

/// Clicks reach the SwiftUI controls on the first try, even while another
/// app is active.
private final class NotchHostingView<Content: View>: NSHostingView<Content> {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Owns the notch player: shows it when the setting is on, a song is loaded
/// and a notch (or a drawn one) exists; sizes the panel to the shape; closes
/// the expanded player on outside clicks; shows the peek on song changes.
final class NotchController {
  private let model = NotchModel()
  private let send: (String, Any?) -> Void
  private let show: (String?) -> Void
  private var panel: NotchPanel?
  private var enabled = false
  private var anyScreen = false
  private var geometry: NotchGeometry?
  private var observers: [(NotificationCenter, NSObjectProtocol)] = []
  private var monitors: [Any] = []
  private var modeSink: AnyCancellable?
  private var peekWork: DispatchWorkItem?
  private var shrinkWork: DispatchWorkItem?

  /// `ARIA_FAKE_NOTCH=1` draws a notch on any screen, for Macs without one.
  private let fakeNotch = ProcessInfo.processInfo.environment["ARIA_FAKE_NOTCH"] == "1"

  /// [send] reaches Dart; [show] brings the main window forward and runs an
  /// optional menu action there.
  init(send: @escaping (String, Any?) -> Void, show: @escaping (String?) -> Void) {
    self.send = send
    self.show = show
    model.send = { [weak self] method, value in
      guard let self = self else { return }
      if method == "show" {
        self.model.mode = .compact
        self.show(value as? String)
      } else {
        self.send(method, value)
      }
    }
    model.onSongChange = { [weak self] in self?.peek() }
    modeSink = model.$mode.removeDuplicates().dropFirst().sink { [weak self] mode in
      self?.modeWillChange(to: mode)
    }
    observe(NotificationCenter.default, NSApplication.didChangeScreenParametersNotification) {
      [weak self] in self?.refresh()
    }
    observe(
      NSWorkspace.shared.notificationCenter,
      NSWorkspace.accessibilityDisplayOptionsDidChangeNotification
    ) { [weak self] in
      self?.model.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
  }

  deinit {
    for (center, token) in observers { center.removeObserver(token) }
    removeMonitors()
  }

  // MARK: From the host

  /// The Desktop settings (`notch` from Dart).
  func configure(enabled: Bool, anyScreen: Bool) {
    self.enabled = enabled
    self.anyScreen = anyScreen
    refresh()
  }

  /// A `media` update.
  func update(_ args: [String: Any]) {
    let had = model.hasTrack
    model.update(args)
    if had != model.hasTrack || panel?.isVisible != true { refresh() }
  }

  // MARK: Showing and sizing

  private func refresh() {
    guard enabled, model.hasTrack, let geometry = resolveGeometry() else {
      hide()
      return
    }
    let moved = geometry != self.geometry
    self.geometry = geometry
    model.hardware = geometry.hardware
    model.notchSize = geometry.notch.size
    let panel = self.panel ?? makePanel()
    if moved || !panel.isVisible { setFrame(for: model.mode) }
    if !panel.isVisible { panel.orderFrontRegardless() }
    #if DEBUG
      snapshotIfAsked()
    #endif
  }

  /// The built-in display's notch, or a drawn one on the primary screen
  /// when allowed.
  private func resolveGeometry() -> NotchGeometry? {
    for screen in NSScreen.screens {
      if let notch = NotchGeometry.resolve(NotchGeometry.Screen(screen), anyScreen: false) {
        return notch
      }
    }
    guard anyScreen || fakeNotch, let primary = NSScreen.screens.first else { return nil }
    return NotchGeometry.resolve(NotchGeometry.Screen(primary), anyScreen: true)
  }

  private func makePanel() -> NotchPanel {
    let panel = NotchPanel()
    let host = NotchHostingView(rootView: NotchRootView(model: model))
    host.wantsLayer = true
    host.layer?.backgroundColor = NSColor.clear.cgColor
    panel.contentView = host
    observe(NotificationCenter.default, NSWindow.didResignKeyNotification, object: panel) {
      [weak self] in self?.collapse()
    }
    self.panel = panel
    return panel
  }

  private func hide() {
    peekWork?.cancel()
    shrinkWork?.cancel()
    removeMonitors()
    if model.mode != .compact { model.mode = .compact }
    panel?.orderOut(nil)
  }

  /// Room around the shape: hover growth when compact, the shadow when
  /// expanded. Kept small, since the panel takes the clicks it covers.
  private func margin(for mode: NotchModel.Mode) -> CGFloat {
    switch mode {
    case .compact: return 10
    case .peek: return 4
    case .expanded: return 20
    }
  }

  private func size(for mode: NotchModel.Mode, _ geometry: NotchGeometry) -> CGSize {
    switch mode {
    case .compact: return geometry.compactSize
    case .peek: return geometry.peekSize
    case .expanded: return geometry.expandedSize
    }
  }

  private func setFrame(for mode: NotchModel.Mode) {
    guard let panel = panel, let geometry = geometry else { return }
    panel.setFrame(
      geometry.frame(for: size(for: mode, geometry), margin: margin(for: mode)), display: true)
  }

  /// Grows the panel before the shape animates out to it; shrinks it after
  /// the shape has animated back in.
  private func modeWillChange(to mode: NotchModel.Mode) {
    guard let geometry = geometry else { return }
    shrinkWork?.cancel()
    let current = panel?.frame.size ?? .zero
    let target = geometry.frame(for: size(for: mode, geometry), margin: margin(for: mode)).size
    if target.width >= current.width && target.height >= current.height {
      setFrame(for: mode)
    } else {
      let work = DispatchWorkItem { [weak self] in
        self?.setFrame(for: mode)
        self?.returnKey()
      }
      shrinkWork = work
      DispatchQueue.main.asyncAfter(
        deadline: .now() + StudioStyle.seconds(StudioStyle.motionPlayer) + 0.05, execute: work)
    }
    if mode == .expanded {
      peekWork?.cancel()
      panel?.makeKey()
      installMonitors()
    } else {
      removeMonitors()
    }
  }

  /// Hands keyboard focus back to the app that had it: ordering a key
  /// non-activating panel out returns key status to the active app.
  private func returnKey() {
    guard let panel = panel, panel.isKeyWindow, model.mode != .expanded else { return }
    panel.orderOut(nil)
    panel.orderFrontRegardless()
  }

  private func collapse() {
    if model.mode == .expanded { model.mode = .compact }
  }

  /// A short look at the new song under the notch, then back to compact.
  private func peek() {
    guard model.mode == .compact, panel?.isVisible == true else { return }
    model.mode = .peek
    peekWork?.cancel()
    let work = DispatchWorkItem { [weak self] in
      guard let self = self, self.model.mode == .peek else { return }
      self.model.mode = .compact
    }
    peekWork = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
  }

  // MARK: Debug snapshots

  #if DEBUG
    /// `ARIA_NOTCH_SNAPSHOT=<folder>` writes compact, peek and expanded PNGs
    /// of the panel's own content once it shows (debug builds only), on a
    /// transparent background. `ARIA_NOTCH_SNAPSHOT_AFTER=<seconds>` waits
    /// that long first, for a song already under way. Agents lack Screen
    /// Recording permission; this needs none.
    private var snapshotted = false

    private func snapshotIfAsked() {
      guard !snapshotted, let folder = ProcessInfo.processInfo.environment["ARIA_NOTCH_SNAPSHOT"]
      else { return }
      snapshotted = true
      let after = Double(ProcessInfo.processInfo.environment["ARIA_NOTCH_SNAPSHOT_AFTER"] ?? "") ?? 0
      let steps: [(Double, NotchModel.Mode?, String?)] = [
        (1.0, nil, "compact"), (1.2, .peek, nil), (2.0, nil, "peek"),
        (2.2, .expanded, nil), (3.2, nil, "expanded"), (3.4, .compact, nil),
      ]
      for (delay, mode, name) in steps {
        DispatchQueue.main.asyncAfter(deadline: .now() + after + delay) { [weak self] in
          guard let self = self else { return }
          if let mode = mode { self.model.mode = mode }
          if let name = name {
            Task { @MainActor in self.writeSnapshot(to: "\(folder)/notch-\(name).png") }
          }
        }
      }
    }

    /// Renders the SwiftUI view offscreen at the panel's size, so the
    /// result does not depend on the window server compositing (a sleeping
    /// display leaves window captures stale).
    @MainActor private func writeSnapshot(to path: String) {
      guard #available(macOS 13.0, *), let size = panel?.frame.size else { return }
      let renderer = ImageRenderer(
        content: NotchRootView(model: model)
          .frame(width: size.width, height: size.height))
      renderer.scale = 2
      renderer.isOpaque = false
      guard let image = renderer.cgImage else { return }
      let rep = NSBitmapImageRep(cgImage: image)
      try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
  #endif

  // MARK: Outside clicks

  private func installMonitors() {
    guard monitors.isEmpty else { return }
    // Clicks in other apps (observing mouse clicks needs no permission).
    if let global = NSEvent.addGlobalMonitorForEvents(
      matching: [.leftMouseDown, .rightMouseDown],
      handler: { [weak self] _ in self?.collapse() })
    {
      monitors.append(global)
    }
    // Clicks in ARIA's own windows.
    if let local = NSEvent.addLocalMonitorForEvents(
      matching: [.leftMouseDown, .rightMouseDown],
      handler: { [weak self] event in
        if event.window !== self?.panel { self?.collapse() }
        return event
      })
    {
      monitors.append(local)
    }
  }

  private func removeMonitors() {
    for monitor in monitors { NSEvent.removeMonitor(monitor) }
    monitors.removeAll()
  }

  private func observe(
    _ center: NotificationCenter, _ name: Notification.Name, object: AnyObject? = nil,
    _ handler: @escaping () -> Void
  ) {
    let token = center.addObserver(forName: name, object: object, queue: .main) { _ in handler() }
    observers.append((center, token))
  }
}
