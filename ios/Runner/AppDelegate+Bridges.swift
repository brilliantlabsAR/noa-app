import Flutter
import UIKit

// Small native bridges the engine registers at start: background task,
// storage space, heading, Low Power Mode, echo canceller, Halo audio pacer.

extension AppDelegate {
  // MARK: - AEC Bridge

  /// Lets Dart ask iOS for a little background time around short work that
  /// must finish once started. The token refresh uses it: the server rotates
  /// the refresh token on receipt, so a suspend that drops the response
  /// leaves the app holding a dead token and signs the user out.
  func setupBackgroundTaskChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "xyz.brilliant.noa/background_task",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      let args = call.arguments as? [String: Any]
      switch call.method {
      case "begin":
        let name = args?["name"] as? String ?? "noa-background-task"
        self.nextDartBackgroundTaskToken += 1
        let token = self.nextDartBackgroundTaskToken
        let id = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
          self?.endDartBackgroundTask(token)
        }
        if id == .invalid {
          result(nil)
          return
        }
        self.dartBackgroundTasks[token] = id
        result(token)
      case "end":
        if let token = args?["token"] as? Int {
          self.endDartBackgroundTask(token)
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func endDartBackgroundTask(_ token: Int) {
    guard let id = dartBackgroundTasks.removeValue(forKey: token) else {
      return
    }
    UIApplication.shared.endBackgroundTask(id)
  }

  func setupStorageSpaceBridge(messenger: FlutterBinaryMessenger) {
    guard storageSpaceBridge == nil else { return }
    let bridge = StorageSpaceBridge()
    bridge.register(with: messenger)
    storageSpaceBridge = bridge
  }

  func setupOnDeviceTranslationBridge(messenger: FlutterBinaryMessenger) {
    guard onDeviceTranslationBridge == nil else { return }
    let bridge = OnDeviceTranslationBridge()
    bridge.register(with: messenger)
    onDeviceTranslationBridge = bridge
  }

  func setupHeadingMonitor(messenger: FlutterBinaryMessenger) {
    guard headingMonitor == nil else { return }
    let monitor = HeadingMonitor()
    monitor.register(with: messenger)
    headingMonitor = monitor
  }

  func setupPowerSaveMonitor(messenger: FlutterBinaryMessenger) {
    guard powerSaveMonitor == nil else { return }
    let monitor = PowerSaveMonitor()
    monitor.register(with: messenger)
    powerSaveMonitor = monitor
  }

  func setupAecBridge(messenger: FlutterBinaryMessenger) {
    guard aecBridge == nil else { return }
    let bridge = AecBridge()
    bridge.register(with: messenger)
    aecBridge = bridge
  }

  func setupHaloAudioTxPacer(messenger: FlutterBinaryMessenger) {
    guard haloAudioTxPacer == nil else { return }
    let pacer = HaloAudioTxPacer()
    pacer.register(with: messenger)
    haloAudioTxPacer = pacer
  }
}
