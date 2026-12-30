import UIKit
import Flutter
import CoreBluetooth
import UserNotifications
import AVFoundation
import TheStageCore
import flutter_foreground_task

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  
  // Keep a reference to the central manager for state restoration
  private var centralManager: CBCentralManager?

  var ttsEngine: AVAudioEngine?
  var ttsPlayer: AVAudioPlayerNode?
  var ttsSampleRate: Double = 16000
  var ttsStreamPrepared = false
  /// True when [ttsPlayer] lives on [PhoneVoiceEngine]'s shared VP engine
  /// (phone mic live) instead of the standalone TTS engine.
  var ttsOnSharedEngine = false
  /// A reply is playing (or queued) on the shared engine — a phone-mic stop
  /// must not stop that engine until it ends.
  var ttsSharedUtteranceActive = false
  var ttsBridgeChannel: FlutterMethodChannel?
  var aecBridge: AecBridge?
  var powerSaveMonitor: PowerSaveMonitor?
  var storageSpaceBridge: StorageSpaceBridge?
  var onDeviceTranslationBridge: OnDeviceTranslationBridge?
  var headingMonitor: HeadingMonitor?
  var haloAudioTxPacer: HaloAudioTxPacer?
  /// Cumulative TTS samples scheduled on AVAudioPlayerNode (phone speaker AEC head).
  var ttsScheduledFrames: Int64 = 0
  var duckCurrentGain: Float = 1.0
  var duckTargetGain: Float = 1.0
  var duckRampFramesRemaining: Int = 0
  var duckRampFramesTotal: Int = 1
  var duckStartGain: Float = 1.0
  /// TTS level on the shared VP engine (phone mic live). Loud TTS makes voice
  /// processing suppress the user's voice (device 14:18); quiet TTS barged
  /// cleanly (device 14:08).
  static let sharedEngineTtsGain: Float = 0.6
  /// Wall-clock ramp for [setTtsDuck]. The ramp used to advance only as TTS
  /// chunks were appended — NeuTTS finishes generating seconds before playback
  /// ends, so a restore to 1.0 after the last chunk never ran and the rest of
  /// the reply played at duck depth (silent reply, +75 tester report).
  var duckRampTimer: Timer?
  /// Silent local playback so lock-screen keeps Flutter/NeuTTS alive during Halo BLE TTS.
  var bleKeepAliveEngine: AVAudioEngine?
  var bleKeepAlivePlayer: AVAudioPlayerNode?
  var bleKeepAliveActive = false
  /// Dart holds the keep-alive: restart it after an interruption, an engine
  /// configuration change or a media-services reset until Dart stops it.
  /// Without this a phone call or Siri while locked left the engine stopped
  /// for good and iOS suspended the app.
  var bleKeepAliveWanted = false
  var bleKeepAliveSampleRate: Double = 16000
  /// Bumped on every start, so a delayed teardown only stops the engine it saw.
  var bleKeepAliveGeneration = 0
  /// Dart: TTS/agent audio is on Halo BLE LC3 (not speaker/AirPods).
  var haloBleAudioOutputActive = false
  /// Engine messenger, set in [didInitializeImplicitFlutterEngine]. With the
  /// UIScene lifecycle `window` stays nil, so it can't come from the root VC.
  private var flutterMessenger: FlutterBinaryMessenger?
  private var pendingBluetoothRestorationIdentifiers: [String]?
  /// Dart-requested background tasks (token refresh), by the token handed
  /// back to Dart. See [setupBackgroundTaskChannel].
  var dartBackgroundTasks: [Int: UIBackgroundTaskIdentifier] = [:]
  var nextDartBackgroundTaskToken = 0

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Plugins + channels are registered in didInitializeImplicitFlutterEngine
    // (UIScene lifecycle — required when built with the iOS 27 SDK).

    excludeMmkvFromBackup()
    excludeMapCacheFromBackup()

    // Model downloads from Hugging Face go on while the app is suspended. Set
    // before the first download and early: a transfer that ended while the
    // app was not running delivers its file as soon as the session exists.
    // A force quit still cancels them (iOS rule).
    TheStageAI.background_downloads = TSBackgroundDownloads(
      session_identifier: AppDelegate.modelDownloadSessionId,
      allows_cellular: true
    )

    // Foreground task plugin
    SwiftFlutterForegroundTaskPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    
    // Notification delegate
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self
    }

    // Bluetooth restoration — notify Flutter only after the app is foreground.
    if let centralManagerIdentifiers = launchOptions?[
      UIApplication.LaunchOptionsKey.bluetoothCentrals
    ] as? [String] {
      NoaLog.debug("AppDelegate: Launched for Bluetooth restoration: \(centralManagerIdentifiers)")
      pendingBluetoothRestorationIdentifiers = centralManagerIdentifiers
    }

    // Configure category only — do NOT setActive at cold start (steals
    // AirPods/podcast routing). Dart/LiveKit activate on first voice path.
    // Halo BLE LC3 TX does not use AVAudioSession.
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
      self?.configureBackgroundAudioSession(activate: false)
      self?.registerAudioInterruptionObserver()
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// Background URL session of the SDK's model downloads, the same on every
  /// launch so iOS can hand finished transfers back to it.
  private static let modelDownloadSessionId =
    "\(Bundle.main.bundleIdentifier ?? "xyz.brilliant.noa").model-downloads"

  override func application(
    _ application: UIApplication,
    handleEventsForBackgroundURLSession identifier: String,
    completionHandler: @escaping () -> Void
  ) {
    if identifier == AppDelegate.modelDownloadSessionId {
      TheStageAI.handleBackgroundURLSession(
        identifier: identifier, completionHandler: completionHandler
      )
      return
    }
    super.application(
      application,
      handleEventsForBackgroundURLSession: identifier,
      completionHandler: completionHandler
    )
  }

  /// Keeps MMKV (Documents/mmkv, the mmkv plugin's default root) out of
  /// iCloud and computer backups. Its key is device-only in the Keychain, so
  /// a restored copy could never be read anyway. Runs every launch; a failure
  /// (e.g. before first unlock) is retried next time.
  private func excludeMmkvFromBackup() {
    guard let documents = FileManager.default.urls(
      for: .documentDirectory, in: .userDomainMask
    ).first else {
      return
    }
    var dir = documents.appendingPathComponent("mmkv", isDirectory: true)
    do {
      try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try dir.setResourceValues(values)
    } catch {
      NoaLog.debug("AppDelegate: MMKV backup exclusion failed: \(error)")
    }
  }

  /// Keeps the map's tile cache (maplibre_native.db in Application Support,
  /// where the maplibre_native plugin puts it) out of iCloud and computer
  /// backups: the tiles download again. The file appears on the first map
  /// start, so this runs every launch and each time the app goes to the
  /// background; a missing file is skipped.
  func excludeMapCacheFromBackup() {
    guard let support = FileManager.default.urls(
      for: .applicationSupportDirectory, in: .userDomainMask
    ).first else {
      return
    }
    var file = support.appendingPathComponent("maplibre_native.db")
    guard FileManager.default.fileExists(atPath: file.path) else {
      return
    }
    do {
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try file.setResourceValues(values)
    } catch {
      NoaLog.debug("AppDelegate: map cache backup exclusion failed: \(error)")
    }
  }

  // MARK: - FlutterImplicitEngineDelegate

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AudioManagementPlugin") {
      AudioManagementPlugin.register(with: registrar)
    }

    let messenger = engineBridge.applicationRegistrar.messenger()
    flutterMessenger = messenger
    BluetoothStateRestoration.shared.configure(with: messenger)
    FrameBluetoothManager.shared.configure(with: messenger)
    setupTTSBridge(messenger: messenger)
    setupAecBridge(messenger: messenger)
    setupPowerSaveMonitor(messenger: messenger)
    setupStorageSpaceBridge(messenger: messenger)
    setupOnDeviceTranslationBridge(messenger: messenger)
    setupHeadingMonitor(messenger: messenger)
    setupPhoneVoiceEngine(messenger: messenger)
    setupHaloAudioTxPacer(messenger: messenger)
    setupBackgroundTaskChannel(messenger: messenger)
    NoaLog.debug("AppDelegate: Flutter channels configured successfully")
  }

  // MARK: - applicationDidBecomeActive

  /// Not called under the UIScene lifecycle — SceneDelegate forwards
  /// sceneDidBecomeActive to [deliverPendingBluetoothRestorationIfNeeded].
  override func applicationDidBecomeActive(_ application: UIApplication) {
    super.applicationDidBecomeActive(application)
    deliverPendingBluetoothRestorationIfNeeded()
  }

  func deliverPendingBluetoothRestorationIfNeeded() {
    guard UIApplication.shared.applicationState != .background else {
      return
    }
    guard let identifiers = pendingBluetoothRestorationIdentifiers else {
      return
    }
    pendingBluetoothRestorationIdentifiers = nil
    notifyBluetoothRestoration(identifiers: identifiers)
  }

  // MARK: - Helpers

  private func notifyBluetoothRestoration(identifiers: [String]) {
    guard let messenger = flutterMessenger else {
      NoaLog.debug("AppDelegate: Flutter engine not ready during BT restoration notify")
      return
    }
    let channel = FlutterMethodChannel(
      name: "xyz.brilliant.noa/app_lifecycle",
      binaryMessenger: messenger
    )
    DispatchQueue.main.async {
      channel.invokeMethod("onBluetoothRestoration", arguments: ["identifiers": identifiers])
    }
  }

  // MARK: - Lifecycle

  override func applicationWillTerminate(_ application: UIApplication) {
    NotificationCenter.default.removeObserver(self)
    aecBridge?.unregister()
    aecBridge = nil
    teardownAudioForPowerSave()
    BluetoothStateRestoration.shared.saveStateBeforeTermination()
    super.applicationWillTerminate(application)
  }
  
  override func applicationDidEnterBackground(_ application: UIApplication) {
    beginBluetoothGraceBackgroundTask(application)
    super.applicationDidEnterBackground(application)
  }

  /// Also called from SceneDelegate.sceneDidEnterBackground (UIScene lifecycle).
  func beginBluetoothGraceBackgroundTask(_ application: UIApplication) {
    // Request a brief background task to complete any ongoing Bluetooth operations
    var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    backgroundTask = application.beginBackgroundTask {
      application.endBackgroundTask(backgroundTask)
      backgroundTask = .invalid
    }
    
    DispatchQueue.global().async {
      Thread.sleep(forTimeInterval: 2.0)
      DispatchQueue.main.async {
        application.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
      }
    }
  }

  // MARK: - UNUserNotificationCenterDelegate
  /// Required for foreground notification display.
  /// Firebase does NOT show banners when the app is open — this opts in.
  @available(iOS 10.0, *)
  override func userNotificationCenter(
      _ center: UNUserNotificationCenter,
      willPresent notification: UNNotification,
      withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
      // Forward to FlutterFire / Firebase Messaging so Dart `onMessage` fires.
      super.userNotificationCenter(
          center,
          willPresent: notification,
          withCompletionHandler: completionHandler
      )
  }
}
