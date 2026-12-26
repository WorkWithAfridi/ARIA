import Flutter
import UIKit

/// Registers ARIA's iOS host channels with the Flutter engine:
///
/// - `aria/catalog`: the shared Kotlin core ([CatalogBridge]), the same
///   channel and methods as Android's `CatalogBridge.kt`.
/// - `aria/desktop`: the subset of the desktop host contract iOS needs
///   (`media` → Now Playing; `button`/`seek` ← remote commands), so the Dart
///   client `DesktopPlatform` and `WindowsIntegration` are shared.
/// - `aria/downloads`: background transfers ([DownloadController]).
public final class AriaPlugin: NSObject {
  private static var instances: [AriaPlugin] = []

  private let catalog: CatalogBridge
  private let host: AriaHost

  private init(messenger: FlutterBinaryMessenger) {
    catalog = CatalogBridge(messenger: messenger)
    host = AriaHost(messenger: messenger)
    DownloadController.shared.attach(messenger: messenger)
    super.init()
  }

  /// Call once per engine, after the generated plugins are registered.
  public static func register(with registrar: FlutterPluginRegistrar) {
    AudioSessionController.shared.configure()
    instances.append(AriaPlugin(messenger: registrar.messenger()))
  }
}
