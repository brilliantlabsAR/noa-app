import Foundation
import CoreBluetooth
import Flutter

/// Handles Core Bluetooth state restoration for maintaining connections
/// when the app is suspended or terminated
class BluetoothStateRestoration: NSObject {
    
    static let shared = BluetoothStateRestoration()
    
    // Restoration identifier for Core Bluetooth
    static let restorationIdentifier = "xyz.brilliant.noa.bluetooth"
    
    // Keys for saving/restoring state
    private let connectedPeripheralKey = "ConnectedFramePeripheral"
    private let peripheralNameKey = "FramePeripheralName"
    
    // Reference to Flutter method channel for communication
    private var methodChannel: FlutterMethodChannel?
    
    // Saved peripheral for reconnection
    private var savedPeripheralIdentifier: UUID?
    
    override init() {
        super.init()
        loadSavedPeripheralIdentifier()
    }
    
    /// Configure the method channel for Flutter communication
    func configure(with messenger: FlutterBinaryMessenger) {
        methodChannel = FlutterMethodChannel(
            name: "xyz.brilliant.noa/bluetooth_restoration",
            binaryMessenger: messenger
        )
        
        methodChannel?.setMethodCallHandler { [weak self] call, result in
            self?.handleMethodCall(call, result: result)
        }
    }
    
    /// Handle method calls from Flutter
    private func handleMethodCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "savePeripheralIdentifier":
            if let args = call.arguments as? [String: Any],
               let uuidString = args["uuid"] as? String,
               let uuid = UUID(uuidString: uuidString) {
                savePeripheralIdentifier(uuid, name: args["name"] as? String)
                result(true)
            } else {
                result(FlutterError(code: "INVALID_ARGS", 
                                   message: "Invalid peripheral identifier", 
                                   details: nil))
            }
            
        case "getSavedPeripheralIdentifier":
            if let uuid = savedPeripheralIdentifier {
                result([
                    "uuid": uuid.uuidString,
                    "name": UserDefaults.standard.string(forKey: peripheralNameKey)
                ])
            } else {
                result(nil)
            }
            
        case "clearSavedPeripheral":
            clearSavedPeripheral()
            result(true)
            
        default:
            result(FlutterMethodNotImplemented)
        }
    }
    
    /// Save peripheral identifier for state restoration
    func savePeripheralIdentifier(_ uuid: UUID, name: String?) {
        savedPeripheralIdentifier = uuid
        UserDefaults.standard.set(uuid.uuidString, forKey: connectedPeripheralKey)
        if let name = name {
            UserDefaults.standard.set(name, forKey: peripheralNameKey)
        }
        UserDefaults.standard.synchronize()
        
        NoaLog.debug("BluetoothStateRestoration: Saved peripheral \(uuid.uuidString) for restoration")
    }
    
    /// Load saved peripheral identifier from UserDefaults
    private func loadSavedPeripheralIdentifier() {
        if let uuidString = UserDefaults.standard.string(forKey: connectedPeripheralKey),
           let uuid = UUID(uuidString: uuidString) {
            savedPeripheralIdentifier = uuid
            NoaLog.debug("BluetoothStateRestoration: Loaded saved peripheral \(uuid.uuidString)")
        }
    }
    
    /// Clear saved peripheral information
    func clearSavedPeripheral() {
        savedPeripheralIdentifier = nil
        UserDefaults.standard.removeObject(forKey: connectedPeripheralKey)
        UserDefaults.standard.removeObject(forKey: peripheralNameKey)
        UserDefaults.standard.synchronize()
        
        NoaLog.debug("BluetoothStateRestoration: Cleared saved peripheral")
    }
    
    private func invokeFlutter(_ method: String, arguments: Any?) {
        if Thread.isMainThread {
            methodChannel?.invokeMethod(method, arguments: arguments)
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.methodChannel?.invokeMethod(method, arguments: arguments)
            }
        }
    }

    /// Handle state restoration from Core Bluetooth
    func handleStateRestoration(peripherals: [CBPeripheral]) {
        NoaLog.debug("BluetoothStateRestoration: Restoring with \(peripherals.count) peripherals")
        
        // Notify Flutter about restored peripherals
        for peripheral in peripherals {
            NoaLog.debug("BluetoothStateRestoration: Restoring peripheral \(peripheral.identifier) state \(peripheral.state.rawValue)")
            
            invokeFlutter("onPeripheralRestored", arguments: [
                "uuid": peripheral.identifier.uuidString,
                "name": peripheral.name ?? "Unknown",
                "state": peripheral.state.rawValue
            ])
            
            // If this is our saved Frame device, attempt to reconnect
            if peripheral.identifier == savedPeripheralIdentifier {
                NoaLog.debug("BluetoothStateRestoration: Found saved Frame device \(peripheral.identifier), triggering reconnection")
                
                // Give Flutter time to initialize before triggering reconnection
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                    self?.invokeFlutter("onSavedPeripheralFound", arguments: [
                        "uuid": peripheral.identifier.uuidString,
                        "name": peripheral.name ?? "Frame",
                        "state": peripheral.state.rawValue
                    ])
                }
            }
        }
        
        // If no saved peripheral found but we have one saved, it may have been reset
        if savedPeripheralIdentifier != nil && !peripherals.contains(where: { $0.identifier == savedPeripheralIdentifier }) {
            NoaLog.debug("BluetoothStateRestoration: Saved peripheral not found in restored peripherals - may have been reset")
            invokeFlutter("onSavedPeripheralMissing", arguments: [
                "uuid": savedPeripheralIdentifier?.uuidString ?? "",
                "message": "Saved Frame device not found - it may have been reset or unpaired"
            ])
        }
    }
    
    /// Called when the app is about to terminate - save any critical state
    func saveStateBeforeTermination() {
        // The peripheral identifier is already saved when connected
        // This method is here for any additional state that needs saving
        NoaLog.debug("BluetoothStateRestoration: App terminating, state saved")
    }
}