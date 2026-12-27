import AppKit

/// Where the notch player goes, in screen coordinates (docs/MACOS_NOTCH.md
/// §2.1). Pure functions over a screen's metrics so they can be checked
/// without a notched Mac.
struct NotchGeometry: Equatable {
  /// The camera housing, or the drawn stand-in on a screen without one.
  /// Its top edge is the top of the screen.
  let notch: CGRect
  /// Whether [notch] is real hardware. A drawn notch has room for text.
  let hardware: Bool

  /// The metrics a screen reports.
  struct Screen: Equatable {
    var frame: CGRect
    var visibleFrame: CGRect
    var safeAreaTop: CGFloat
    var auxiliaryLeft: CGRect?
    var auxiliaryRight: CGRect?
  }

  /// The width of the drawn notch on a screen without one.
  static let drawnWidth: CGFloat = 200

  /// Each side of the compact island past the notch.
  static let wing: CGFloat = 36

  /// The expanded player below the notch band.
  static let expandedBody = CGSize(width: 620, height: 128)
  static let peekWidth: CGFloat = 380
  static let peekExtra: CGFloat = 34

  /// The hardware notch, or nil when [screen] has none.
  static func hardwareNotch(_ screen: Screen) -> CGRect? {
    guard screen.safeAreaTop > 0, let left = screen.auxiliaryLeft, let right = screen.auxiliaryRight
    else { return nil }
    let width = screen.frame.width - left.width - right.width
    guard width > 0 else { return nil }
    return CGRect(
      // From widths only: the auxiliary rects' origin space is not
      // documented, the screen frame's is.
      x: screen.frame.minX + left.width, y: screen.frame.maxY - screen.safeAreaTop,
      width: width, height: screen.safeAreaTop)
  }

  /// A drawn notch at the top centre, as tall as the menu bar.
  static func drawnNotch(_ screen: Screen) -> CGRect {
    let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
    let height = menuBar > 0 ? menuBar : 24
    return CGRect(
      x: screen.frame.midX - drawnWidth / 2, y: screen.frame.maxY - height,
      width: drawnWidth, height: height)
  }

  /// The notch for [screen]; a drawn one only when [anyScreen] allows it.
  static func resolve(_ screen: Screen, anyScreen: Bool) -> NotchGeometry? {
    if let notch = hardwareNotch(screen) { return NotchGeometry(notch: notch, hardware: true) }
    return anyScreen ? NotchGeometry(notch: drawnNotch(screen), hardware: false) : nil
  }

  // MARK: Shapes per state, top-centred on the notch

  static func compactSize(_ notch: CGSize) -> CGSize {
    CGSize(width: notch.width + 2 * wing, height: notch.height)
  }

  static func peekSize(_ notch: CGSize) -> CGSize {
    CGSize(width: max(peekWidth, compactSize(notch).width), height: notch.height + peekExtra)
  }

  static func expandedSize(_ notch: CGSize) -> CGSize {
    CGSize(
      width: max(expandedBody.width, notch.width + 2 * 180),
      height: notch.height + expandedBody.height)
  }

  var compactSize: CGSize { Self.compactSize(notch.size) }
  var peekSize: CGSize { Self.peekSize(notch.size) }
  var expandedSize: CGSize { Self.expandedSize(notch.size) }

  /// The window frame for a shape of [size], with [margin] of transparent
  /// room on the sides and bottom (hover growth, shadow).
  func frame(for size: CGSize, margin: CGFloat) -> CGRect {
    CGRect(
      x: notch.midX - size.width / 2 - margin, y: notch.maxY - size.height - margin,
      width: size.width + 2 * margin, height: size.height + margin)
  }
}

extension NotchGeometry.Screen {
  init(_ screen: NSScreen) {
    var left: CGRect?
    var right: CGRect?
    var top: CGFloat = 0
    if #available(macOS 12.0, *) {
      left = screen.auxiliaryTopLeftArea
      right = screen.auxiliaryTopRightArea
      top = screen.safeAreaInsets.top
    }
    self.init(
      frame: screen.frame, visibleFrame: screen.visibleFrame, safeAreaTop: top,
      auxiliaryLeft: left, auxiliaryRight: right)
  }
}
