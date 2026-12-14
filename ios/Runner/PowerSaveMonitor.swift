import Flutter
import Foundation

/// Publishes Low Power Mode on/off to Flutter: the current state when Dart
/// starts listening, then every change. Reading it needs no permission and is
/// not a required-reason API.
final class PowerSaveMonitor: NSObject, FlutterStreamHandler {
  static let eventChannelName = "xyz.brilliant.noa/power_save_events"

  private var channel: FlutterEventChannel?
  private var eventSink: FlutterEventSink?
  private var observer: NSObjectProtocol?

  func register(with messenger: FlutterBinaryMessenger) {
    let ch = FlutterEventChannel(name: Self.eventChannelName, binaryMessenger: messenger)
    ch.setStreamHandler(self)
    channel = ch
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    eventSink = events
    // A Dart hot restart listens again without cancelling first.
    removeObserver()
    observer = NotificationCenter.default.addObserver(
      forName: .NSProcessInfoPowerStateDidChange,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.publish()
    }
    publish()
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    removeObserver()
    return nil
  }

  private func removeObserver() {
    if let observer {
      NotificationCenter.default.removeObserver(observer)
    }
    observer = nil
  }

  /// The notification can arrive on any thread; Flutter events go out on main.
  private func publish() {
    let on = ProcessInfo.processInfo.isLowPowerModeEnabled
    let send: () -> Void = { [weak self] in
      self?.eventSink?(["lowPower": on])
    }
    if Thread.isMainThread {
      send()
    } else {
      DispatchQueue.main.async { send() }
    }
  }
}
