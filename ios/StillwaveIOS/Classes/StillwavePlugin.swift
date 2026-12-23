import Flutter
import UIKit

/// Registers Stillwave's iOS host channels with the Flutter engine:
///
/// - `stillwave/catalog`: the shared Kotlin core ([CatalogBridge]), the same
///   channel and methods as Android's `CatalogBridge.kt`.
/// - `stillwave/desktop`: the subset of the desktop host contract iOS needs
///   (`media` → Now Playing; `button`/`seek` ← remote commands), so the Dart
///   client `DesktopPlatform` and `WindowsIntegration` are shared.
public final class StillwavePlugin: NSObject {
  private static var instances: [StillwavePlugin] = []

  private let catalog: CatalogBridge
  private let host: StillwaveHost

  private init(messenger: FlutterBinaryMessenger) {
    catalog = CatalogBridge(messenger: messenger)
    host = StillwaveHost(messenger: messenger)
    super.init()
  }

  /// Call once per engine, after the generated plugins are registered.
  public static func register(with registrar: FlutterPluginRegistrar) {
    AudioSessionController.shared.configure()
    instances.append(StillwavePlugin(messenger: registrar.messenger()))
  }
}
