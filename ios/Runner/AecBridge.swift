import Flutter
import Foundation

/// Thin AEC preference channel.
/// Phone / glassless: platform builtin AEC (record echoCancel + voiceChat).
/// Halo: firmware AEC.
final class AecBridge: NSObject {
  static let channelName = "xyz.brilliant.noa/aec_bridge"

  private var channel: FlutterMethodChannel?
  private var aecMode = "off"

  func register(with messenger: FlutterBinaryMessenger) {
    let ch = FlutterMethodChannel(name: Self.channelName, binaryMessenger: messenger)
    channel = ch
    ch.setMethodCallHandler { [weak self] call, result in
      self?.onMethodCall(call, result: result)
    }
  }

  func unregister() {
    channel?.setMethodCallHandler(nil)
    channel = nil
  }

  private func onMethodCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "setAecMode":
      setAecMode(call.arguments)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func setAecMode(_ args: Any?) {
    let mode: String
    if let s = args as? String {
      mode = s
    } else if let map = args as? [String: Any], let m = map["mode"] as? String {
      mode = m
    } else {
      mode = "off"
    }
    aecMode = mode
    NoaLog.debug("[AecBridge] setAecMode mode=\(aecMode)")
  }
}
