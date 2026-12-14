import CoreLocation
import Flutter
import UIKit

/// Publishes the phone's compass heading to Flutter while Dart listens.
///
/// `CLLocationManager` heading updates with a 1 degree filter, started on
/// `onListen` and stopped on `onCancel`. Heading needs no location
/// permission. Each event is `{magnetic, true, accuracy}` in degrees, already
/// turned for the current interface orientation:
/// - `true`: `trueHeading`, or null while Core Location has no location to
///   correct with (Dart then falls back to `magnetic`).
/// - `accuracy`: `headingAccuracy`. Samples with no valid accuracy are dropped.
///
/// A phone without a magnetometer gets one `UNAVAILABLE` error event.
final class HeadingMonitor: NSObject, FlutterStreamHandler, CLLocationManagerDelegate {
  static let eventChannelName = "xyz.brilliant.noa/heading_events"

  private var channel: FlutterEventChannel?
  private var eventSink: FlutterEventSink?
  private var manager: CLLocationManager?

  func register(with messenger: FlutterBinaryMessenger) {
    let ch = FlutterEventChannel(name: Self.eventChannelName, binaryMessenger: messenger)
    ch.setStreamHandler(self)
    channel = ch
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    // A Dart hot restart listens again without cancelling first.
    stopUpdates()
    eventSink = events
    guard CLLocationManager.headingAvailable() else {
      NoaLog.debug("[HeadingMonitor] heading not available on this device")
      events(
        FlutterError(code: "UNAVAILABLE", message: "No heading sensor on this phone", details: nil)
      )
      return nil
    }
    let m = CLLocationManager()
    m.delegate = self
    m.headingFilter = 1
    m.startUpdatingHeading()
    manager = m
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    stopUpdates()
    eventSink = nil
    return nil
  }

  private func stopUpdates() {
    manager?.stopUpdatingHeading()
    manager?.delegate = nil
    manager = nil
  }

  func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
    guard let sink = eventSink, newHeading.headingAccuracy > 0 else {
      return
    }
    let offset = Self.orientationOffset()
    // Wrapped to [0, 360): Dart reads a negative true heading as invalid,
    // and a landscape offset of -90 would otherwise make valid values negative.
    let trueHeading: Any =
      newHeading.trueHeading >= 0
      ? (newHeading.trueHeading + offset + 360).truncatingRemainder(dividingBy: 360)
      : NSNull()
    sink([
      "magnetic": newHeading.magneticHeading + offset,
      "true": trueHeading,
      "accuracy": newHeading.headingAccuracy,
    ])
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    // Heading failures (magnetic interference) are transient; updates resume
    // on their own, and Dart retries when samples stop.
    NoaLog.debug("[HeadingMonitor] heading error: \(error.localizedDescription)")
  }

  /// Core Location reports heading for the top of the phone in portrait.
  /// Turn it to the top of the screen for the current interface orientation.
  private static func orientationOffset() -> Double {
    let scene = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .first
    switch scene?.interfaceOrientation {
    case .portraitUpsideDown:
      return 180
    case .landscapeRight:
      return 90
    case .landscapeLeft:
      return -90
    default:
      return 0
    }
  }
}
