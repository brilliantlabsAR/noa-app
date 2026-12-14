import Flutter
import Foundation

/// Free storage for on-device model downloads.
///
/// `freeBytes`: `volumeAvailableCapacityForImportantUsage` (space iOS can
/// free up counts) for what the user needs now; with `opportunistic: true`,
/// `volumeAvailableCapacityForOpportunisticUsage` for optional background
/// downloads. Nil when it cannot be read.
///
/// Required-reason API (disk space, E174.1 in PrivacyInfo.xcprivacy): the
/// value is only used on the phone to decide and show the message; it must
/// never be sent off the device.
///
/// `openManageStorage`: iOS has no public link to iPhone Storage, so it
/// returns false and the app says where to go instead.
final class StorageSpaceBridge: NSObject {
  static let channelName = "xyz.brilliant.noa/storage_space"

  private var channel: FlutterMethodChannel?

  func register(with messenger: FlutterBinaryMessenger) {
    let ch = FlutterMethodChannel(name: Self.channelName, binaryMessenger: messenger)
    channel = ch
    ch.setMethodCallHandler { [weak self] call, result in
      self?.onMethodCall(call, result: result)
    }
  }

  private func onMethodCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "freeBytes":
      let args = call.arguments as? [String: Any]
      let opportunistic = (args?["opportunistic"] as? Bool) ?? false
      // Off the main thread: the volume query can be slow on a full phone.
      DispatchQueue.global(qos: .userInitiated).async {
        let bytes = Self.freeBytes(opportunistic: opportunistic)
        DispatchQueue.main.async { result(bytes) }
      }
    case "openManageStorage":
      result(false)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func freeBytes(opportunistic: Bool) -> NSNumber? {
    let url = URL(fileURLWithPath: NSHomeDirectory())
    let key: URLResourceKey =
      opportunistic
      ? .volumeAvailableCapacityForOpportunisticUsageKey
      : .volumeAvailableCapacityForImportantUsageKey
    guard let values = try? url.resourceValues(forKeys: [key]) else {
      return nil
    }
    let bytes =
      opportunistic
      ? values.volumeAvailableCapacityForOpportunisticUsage
      : values.volumeAvailableCapacityForImportantUsage
    guard let bytes else {
      return nil
    }
    return NSNumber(value: bytes)
  }
}
