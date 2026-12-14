import Flutter
import UIKit
import AVFoundation

/// Phone speaker / wired or Bluetooth headphone routing for WebRTC playout.
///
/// Halo glasses audio uses BLE + LC3 outside `AVAudioSession`. Session category,
/// mode, and `setActive` are configured in Dart (`audio_session` + LiveKit); this
/// plugin only calls `overrideOutputAudioPort`, per Apple's routing APIs.
public class AudioManagementPlugin: NSObject, FlutterPlugin {
    private var channel: FlutterMethodChannel?

    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(
            name: "xyz.brilliant.noa/audio_management",
            binaryMessenger: registrar.messenger()
        )
        let instance = AudioManagementPlugin()
        instance.channel = channel
        registrar.addMethodCallDelegate(instance, channel: channel)

        NotificationCenter.default.addObserver(
            instance,
            selector: #selector(handleRouteChange),
            name: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance()
        )
        // Thermal state is logged with every TTS sentence so slow speech
        // (garbled audio when the phone is hot or backgrounded) can be tied
        // to throttling rather than guessed.
        NotificationCenter.default.addObserver(
            instance,
            selector: #selector(handleThermalStateChange),
            name: ProcessInfo.thermalStateDidChangeNotification,
            object: nil
        )
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "setAudioDevice":
            handleSetAudioDevice(call, result: result)
        case "getCurrentAudioDevice":
            handleGetCurrentAudioDevice(result: result)
        case "getAvailableAudioDevices":
            handleGetAvailableAudioDevices(result: result)
        case "preventBluetoothScoMode":
            result(true)
        case "isBluetoothA2dpConnected":
            result(isBluetoothAudioRouteActive())
        case "optimizeForBluetoothHeadphones":
            result(true)
        case "getThermalState":
            result(thermalStateName(ProcessInfo.processInfo.thermalState))
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    private func thermalStateName(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal:
            return "nominal"
        case .fair:
            return "fair"
        case .serious:
            return "serious"
        case .critical:
            return "critical"
        @unknown default:
            return "unknown"
        }
    }

    @objc private func handleThermalStateChange(notification: Notification) {
        let state = thermalStateName(ProcessInfo.processInfo.thermalState)
        // Delivered on a system thread; the channel must be used on main.
        DispatchQueue.main.async { [weak self] in
            self?.channel?.invokeMethod("onThermalStateChanged", arguments: ["state": state])
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func handleSetAudioDevice(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let args = call.arguments as? [String: Any],
              let deviceType = args["deviceType"] as? String else {
            result(FlutterError(code: "INVALID_ARGUMENTS", message: "Missing deviceType", details: nil))
            return
        }

        let session = AVAudioSession.sharedInstance()
        do {
            switch deviceType {
            case "speaker":
                try session.overrideOutputAudioPort(.speaker)
                result(true)
            case "bluetooth", "headphones", "auto":
                try session.overrideOutputAudioPort(.none)
                result(true)
            case "none":
                result(true)
            default:
                result(false)
            }
        } catch {
            NoaLog.debug("AudioManagementPlugin error: \(error.localizedDescription)")
            result(false)
        }
    }

    private func handleGetCurrentAudioDevice(result: @escaping FlutterResult) {
        let route = AVAudioSession.sharedInstance().currentRoute
        if let output = route.outputs.first {
            result(deviceDict(for: output))
        } else {
            result(nil)
        }
    }

    private func handleGetAvailableAudioDevices(result: @escaping FlutterResult) {
        handleGetCurrentAudioDevice(result: result)
    }

    private func isBluetoothAudioRouteActive() -> Bool {
        AVAudioSession.sharedInstance().currentRoute.outputs.contains {
            switch $0.portType {
            case .bluetoothA2DP, .bluetoothHFP, .bluetoothLE:
                return true
            default:
                return false
            }
        }
    }

    private func mapPortType(_ portType: AVAudioSession.Port) -> String {
        switch portType {
        case .builtInSpeaker: return "speaker"
        case .builtInReceiver: return "receiver"
        case .bluetoothA2DP, .bluetoothHFP, .bluetoothLE: return "bluetooth"
        case .headphones, .headsetMic: return "wired_headset"
        default: return "unknown"
        }
    }

    private func deviceDict(for output: AVAudioSessionPortDescription) -> [String: Any] {
        return [
            "name": output.portName,
            "type": mapPortType(output.portType),
            "id": 0,
            "isActive": true,
            "address": "ios_system_route",
        ]
    }

    /// Wired or Bluetooth headphones in the system audio route (not built-in speaker).
    private func isWiredOrBluetoothHeadphoneRoute(_ port: AVAudioSession.Port) -> Bool {
        switch port {
        case .bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .headphones, .headsetMic:
            return true
        default:
            return false
        }
    }

    @objc private func handleRouteChange(notification: Notification) {
        guard let userInfo = notification.userInfo,
              let reasonValue = userInfo[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue) else {
            return
        }

        let method: String
        let arguments: [String: Any]
        switch reason {
        case .newDeviceAvailable:
            guard let output = AVAudioSession.sharedInstance().currentRoute.outputs.first,
                  isWiredOrBluetoothHeadphoneRoute(output.portType) else {
                return
            }
            method = "onBluetoothDeviceConnected"
            arguments = deviceDict(for: output)
        case .oldDeviceUnavailable:
            guard let previous = userInfo[AVAudioSessionRouteChangePreviousRouteKey]
                    as? AVAudioSessionRouteDescription,
                  let output = previous.outputs.first,
                  isWiredOrBluetoothHeadphoneRoute(output.portType) else {
                return
            }
            method = "onBluetoothDeviceDisconnected"
            arguments = deviceDict(for: output)
        default:
            return
        }

        // `routeChangeNotification` is documented to arrive on a system thread.
        DispatchQueue.main.async { [weak self] in
            self?.channel?.invokeMethod(method, arguments: arguments)
        }
    }
}
