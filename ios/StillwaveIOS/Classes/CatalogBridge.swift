import Flutter
import Foundation
import StillwaveCore

/// `stillwave/catalog` on iOS: every call goes to the shared Kotlin core
/// (native/core, compiled with Kotlin/Native into StillwaveCore.xcframework).
/// Arguments and replies cross as JSON text, the same value mapping the
/// desktop sidecar uses, so the Dart `CatalogPlatform` is unchanged.
final class CatalogBridge {
  private let channel: FlutterMethodChannel
  private let core = StillwaveIosCore()

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "stillwave/catalog", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  deinit {
    core.close()
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments: String?
    if let value = call.arguments, !(value is NSNull) {
      guard JSONSerialization.isValidJSONObject(value),
            let data = try? JSONSerialization.data(withJSONObject: value),
            let text = String(data: data, encoding: .utf8) else {
        result(FlutterError(code: "invalid_arguments", message: "Arguments are not JSON values.", details: nil))
        return
      }
      arguments = text
    } else {
      arguments = nil
    }
    core.call(method: call.method, argumentsJson: arguments) { json, code, message in
      // The core replies on the main thread (Dispatchers.Main).
      if let code = code {
        if code == StillwaveIosCore.companion.NOT_IMPLEMENTED {
          result(FlutterMethodNotImplemented)
        } else {
          result(FlutterError(code: code, message: message, details: nil))
        }
        return
      }
      guard let json = json, let data = json.data(using: .utf8) else {
        result(nil)
        return
      }
      do {
        let value = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        result(value is NSNull ? nil : value)
      } catch {
        result(FlutterError(code: "invalid_reply", message: error.localizedDescription, details: nil))
      }
    }
  }
}
