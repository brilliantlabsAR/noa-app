import Flutter
import UIKit

/// UIScene lifecycle (required when built with the iOS 27 SDK). UIKit stops
/// calling the app delegate's active/background callbacks, so forward the
/// ones AppDelegate relies on.
class SceneDelegate: FlutterSceneDelegate {
  override func sceneDidBecomeActive(_ scene: UIScene) {
    super.sceneDidBecomeActive(scene)
    (UIApplication.shared.delegate as? AppDelegate)?.deliverPendingBluetoothRestorationIfNeeded()
  }

  override func sceneDidEnterBackground(_ scene: UIScene) {
    super.sceneDidEnterBackground(scene)
    (UIApplication.shared.delegate as? AppDelegate)?.beginBluetoothGraceBackgroundTask(UIApplication.shared)
    (UIApplication.shared.delegate as? AppDelegate)?.excludeMapCacheFromBackup()
  }
}
