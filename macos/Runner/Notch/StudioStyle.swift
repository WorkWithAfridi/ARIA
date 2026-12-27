import AppKit
import SwiftUI

/// ZORA Studio tokens for the native notch player (docs/MACOS_NOTCH.md
/// NI-D3). The values mirror `lib/core/theme/studio_tokens.dart`;
/// `test/notch_tokens_test.dart` fails if they drift. The notch is always
/// Obsidian, because it merges with the black camera housing (NI-D4).
enum StudioStyle {
  // Obsidian roles (StudioPalette).
  static let canvas = hex(0x080808)
  static let surface = hex(0x121212)
  static let interactive = hex(0x242424)
  static let interactiveHigh = hex(0x2E2E2E)
  static let foreground = hex(0xF5F5F5)
  static let secondary = hex(0xA3A3A3)
  static let muted = hex(0x8A8A8A)
  static let border = hex(0x292929)
  static let placeholder = hex(0x1E1E1E)

  /// The shape itself: pure black, like the hardware notch.
  static let notch = hex(0x000000)

  // Space.
  static let s4: CGFloat = 4
  static let s8: CGFloat = 8
  static let s12: CGFloat = 12
  static let s16: CGFloat = 16
  static let s20: CGFloat = 20
  static let s24: CGFloat = 24

  // Radii.
  static let radiusCompact: CGFloat = 8
  static let radiusControl: CGFloat = 12
  static let radiusCard: CGFloat = 16
  static let radiusSheet: CGFloat = 24

  // StudioMotion, in milliseconds.
  static let motionPress = 100
  static let motionState = 180
  static let motionNavigation = 250
  static let motionPlayer = 350

  static func seconds(_ milliseconds: Int) -> Double { Double(milliseconds) / 1000 }

  /// Studio easing curves (enter, exit, standard) as SwiftUI animations.
  static func enter(_ milliseconds: Int) -> Animation {
    .timingCurve(0, 0, 0.2, 1, duration: seconds(milliseconds))
  }

  static func exit(_ milliseconds: Int) -> Animation {
    .timingCurve(0.4, 0, 1, 1, duration: seconds(milliseconds))
  }

  static func standard(_ milliseconds: Int) -> Animation {
    .timingCurve(0.4, 0, 0.2, 1, duration: seconds(milliseconds))
  }

  private static func hex(_ value: UInt32) -> Color {
    Color(
      .sRGB,
      red: Double((value >> 16) & 0xFF) / 255,
      green: Double((value >> 8) & 0xFF) / 255,
      blue: Double(value & 0xFF) / 255,
      opacity: 1)
  }

  // MARK: Type

  /// Manrope for titles, Inter for everything else, read from the Flutter
  /// assets in the app bundle. Falls back to the system font.
  static func display(_ size: CGFloat, weight: CGFloat = 600) -> Font {
    font("Manrope", size: size, weight: weight)
  }

  static func body(_ size: CGFloat, weight: CGFloat = 400) -> Font {
    font("Inter", size: size, weight: weight)
  }

  /// Inter with tabular figures, for times.
  static func figures(_ size: CGFloat) -> Font {
    guard registerFonts(), let base = nsFont("Inter", size: size, weight: 400) else {
      return .system(size: size).monospacedDigit()
    }
    let tabular: [NSFontDescriptor.FeatureKey: Int] = [
      .typeIdentifier: kNumberSpacingType,
      .selectorIdentifier: kMonospacedNumbersSelector,
    ]
    let descriptor = base.fontDescriptor.addingAttributes([.featureSettings: [tabular]])
    return Font(NSFont(descriptor: descriptor, size: size) ?? base)
  }

  private static func font(_ family: String, size: CGFloat, weight: CGFloat) -> Font {
    guard registerFonts(), let font = nsFont(family, size: size, weight: weight) else {
      return .system(size: size, weight: weight >= 600 ? .semibold : .regular)
    }
    return Font(font)
  }

  /// A variable font instance at [weight] on the `wght` axis.
  private static func nsFont(_ family: String, size: CGFloat, weight: CGFloat) -> NSFont? {
    let wght = NSNumber(value: 0x7767_6874)  // 'wght'
    let descriptor = NSFontDescriptor(fontAttributes: [
      .family: family,
      .variation: [wght: NSNumber(value: Double(weight))],
    ])
    guard let font = NSFont(descriptor: descriptor, size: size), font.familyName == family else {
      return nil
    }
    return font
  }

  private static var registered: Bool?

  /// Registers Manrope and Inter for this process once.
  @discardableResult
  static func registerFonts() -> Bool {
    if let registered = registered { return registered }
    let assets = Bundle.main.bundleURL
      .appendingPathComponent("Contents/Frameworks/App.framework/Resources/flutter_assets/assets/fonts")
    var ok = false
    for name in ["ManropeVariable.ttf", "InterVariable.ttf"] {
      let url = assets.appendingPathComponent(name)
      guard FileManager.default.fileExists(atPath: url.path) else { continue }
      var error: Unmanaged<CFError>?
      if CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) {
        ok = true
      } else if NSFont(name: name.hasPrefix("Inter") ? "Inter" : "Manrope", size: 12) != nil {
        ok = true  // Already registered (or installed).
      }
    }
    registered = ok
    return ok
  }
}
