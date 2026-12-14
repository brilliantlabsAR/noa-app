import Foundation

import CoreBluetooth

import Flutter



class FrameBluetoothManager: NSObject {

    static let shared = FrameBluetoothManager()

    static let restorationIdentifier = "xyz.brilliant.noa.central"

    

    private var centralManager: CBCentralManager?

    private var restoredPeripherals: [CBPeripheral] = []

    private var framePeripheral: CBPeripheral?

    private var methodChannel: FlutterMethodChannel?

    

    // Service UUIDs for Frame device

    let frameServiceUUID = CBUUID(string: "7A230001-5475-A6A4-654C-8431F6AD49C4")

    let txCharacteristicUUID = CBUUID(string: "7A230002-5475-A6A4-654C-8431F6AD49C4")

    let rxCharacteristicUUID = CBUUID(string: "7A230003-5475-A6A4-654C-8431F6AD49C4")

    

    private var txCharacteristic: CBCharacteristic?

    private var rxCharacteristic: CBCharacteristic?



    // Pending permission result - used to wait for delegate callback after requesting permission

    private var pendingPermissionResult: FlutterResult?



    override init() {

        super.init()

        // Do not create CBCentralManager here — wait for [configure] + Flutter init.

    }



    /// Check if Bluetooth permission is already granted (without triggering prompt)

    private func isBluetoothAuthorized() -> Bool {

        if #available(iOS 13.0, *) {

            return CBManager.authorization == .allowedAlways

        } else {

            return true

        }

    }



    /// Create the CBCentralManager with state restoration (main queue only).
    ///
    /// Creating while authorization is `.notDetermined` is intentional: that is
    /// what triggers the system Bluetooth permission dialog. Skip only when the
    /// user already denied / restricted (cannot re-prompt).

    private func createCentralManager() {

        guard centralManager == nil else { return }

        if #available(iOS 13.0, *) {

            switch CBManager.authorization {

            case .denied, .restricted:

                NoaLog.debug("FrameBluetoothManager: Skipping CBCentralManager — Bluetooth \(CBManager.authorization.rawValue)")

                return

            case .allowedAlways, .notDetermined:

                break

            @unknown default:

                break

            }

        }

        centralManager = CBCentralManager(

            delegate: self,

            queue: .main,

            options: [

                CBCentralManagerOptionRestoreIdentifierKey: FrameBluetoothManager.restorationIdentifier,

                CBCentralManagerOptionShowPowerAlertKey: true

            ]

        )

        NoaLog.debug("FrameBluetoothManager: CBCentralManager created on main queue")

    }



    /// Called from Flutter after Bluetooth permission has been granted

    func initializeAfterPermission() {

        NoaLog.debug("FrameBluetoothManager: initializeAfterPermission called")

        createCentralManager()

    }

    

    func configure(with messenger: FlutterBinaryMessenger) {

        methodChannel = FlutterMethodChannel(

            name: "xyz.brilliant.noa/frame_bluetooth",

            binaryMessenger: messenger

        )

        

        methodChannel?.setMethodCallHandler { [weak self] call, result in

            self?.handleMethodCall(call, result: result)

        }



        // Do NOT create CBCentralManager here — wait until Flutter calls

        // initializeBluetooth after the Dart isolate is ready (avoids DartWorker crashes).

    }



    /// Platform channel callbacks must run on the main thread.

    private func invokeFlutter(_ method: String, arguments: Any?) {
        if Thread.isMainThread {
            methodChannel?.invokeMethod(method, arguments: arguments)
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.methodChannel?.invokeMethod(method, arguments: arguments)
            }
        }
    }

    private func resolvePendingPermission(_ statusString: String) {
        if Thread.isMainThread {
            finishPendingPermission(statusString)
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.finishPendingPermission(statusString)
            }
        }
    }

    private func finishPendingPermission(_ statusString: String) {
        guard let pending = pendingPermissionResult else {
            return
        }
        pendingPermissionResult = nil
        pending(statusString)
    }

    

    private func handleMethodCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {

        switch call.method {

        case "connectToPeripheral":

            if let args = call.arguments as? [String: Any],

               let uuid = args["uuid"] as? String,

               let peripheralUUID = UUID(uuidString: uuid) {

                connectToPeripheral(with: peripheralUUID)

                result(true)

            } else {

                result(FlutterError(code: "INVALID_ARGS", 

                                   message: "Invalid peripheral UUID", 

                                   details: nil))

            }

            

        case "disconnectPeripheral":

            if let peripheral = framePeripheral {

                centralManager?.cancelPeripheralConnection(peripheral)

                result(true)

            } else {

                result(false)

            }

            

        case "sendData":

            if let args = call.arguments as? [String: Any],

               let data = args["data"] as? FlutterStandardTypedData {

                sendData(data.data)

                result(true)

            } else {

                result(false)

            }



        case "initializeBluetooth":

            if isBluetoothAuthorized() {

                NoaLog.debug("FrameBluetoothManager: Already authorized, returning immediately")

                initializeAfterPermission()

                result("granted")

            } else if #available(iOS 13.0, *),

                      (CBManager.authorization == .denied || CBManager.authorization == .restricted) {

                // Already decided — creating a manager will not re-prompt.
                let statusString = CBManager.authorization == .restricted ? "restricted" : "denied"

                NoaLog.debug("FrameBluetoothManager: Bluetooth already \(statusString), not prompting")

                result(statusString)

            } else {

                // `.notDetermined` (or pre-iOS 13): create manager to show the system dialog.
                NoaLog.debug("FrameBluetoothManager: Not authorized, waiting for permission dialog")

                pendingPermissionResult = result

                initializeAfterPermission()



                DispatchQueue.main.asyncAfter(deadline: .now() + 30.0) { [weak self] in

                    guard let self = self else { return }

                    if self.pendingPermissionResult != nil {

                        if #available(iOS 13.0, *) {

                            let status = CBManager.authorization

                            self.resolvePendingPermission(status == .allowedAlways ? "granted" : "denied")

                        } else {

                            self.resolvePendingPermission("granted")

                        }

                    }

                }

            }



        case "checkBluetoothPermission":

            if #available(iOS 13.0, *) {

                let status = CBManager.authorization

                switch status {

                case .allowedAlways:

                    result("granted")

                case .denied:

                    result("denied")

                case .restricted:

                    result("restricted")

                case .notDetermined:

                    result("notDetermined")

                @unknown default:

                    result("notDetermined")

                }

            } else {

                result("granted")

            }



        default:

            result(FlutterMethodNotImplemented)

        }

    }

    

    private func connectToPeripheral(with uuid: UUID) {

        if let peripheral = framePeripheral, peripheral.identifier == uuid {

            if peripheral.state == .connected {

                NoaLog.debug("FrameBluetoothManager: Already connected to \(uuid)")

                return

            }

        }

        

        let peripherals = centralManager?.retrievePeripherals(withIdentifiers: [uuid]) ?? []

        if let peripheral = peripherals.first {

            framePeripheral = peripheral

            peripheral.delegate = self

            centralManager?.connect(peripheral, options: nil)

        } else {

            NoaLog.debug("FrameBluetoothManager: Peripheral \(uuid) not found")

        }

    }

    

    private func sendData(_ data: Data) {

        guard let peripheral = framePeripheral,

              let tx = txCharacteristic else {

            NoaLog.debug("FrameBluetoothManager: Cannot send data - not connected")

            return

        }

        

        peripheral.writeValue(data, for: tx, type: .withResponse)

    }

}



// MARK: - CBCentralManagerDelegate

extension FrameBluetoothManager: CBCentralManagerDelegate {

    func centralManagerDidUpdateState(_ central: CBCentralManager) {

        NoaLog.debug("FrameBluetoothManager: Bluetooth state changed to \(central.state.rawValue)")



        if pendingPermissionResult != nil {

            if #available(iOS 13.0, *) {

                let status = CBManager.authorization

                let statusString = status == .allowedAlways ? "granted" : "denied"

                NoaLog.debug("FrameBluetoothManager: Resolving pending permission with status: \(statusString)")

                resolvePendingPermission(statusString)

            } else {

                resolvePendingPermission("granted")

            }

        }



        invokeFlutter("onBluetoothStateChanged", arguments: [

            "state": central.state.rawValue

        ])

    }

    

    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String : Any]) {

        NoaLog.debug("FrameBluetoothManager: Will restore state")

        

        if let peripherals = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] {

            NoaLog.debug("FrameBluetoothManager: Restoring \(peripherals.count) peripherals")

            restoredPeripherals = peripherals

            

            for peripheral in peripherals {

                peripheral.delegate = self

                

                let deviceName = peripheral.name?.lowercased() ?? ""

                if deviceName.contains("frame") || deviceName.contains("halo") {

                    framePeripheral = peripheral

                    

                    let deviceType = deviceName.contains("halo") ? "halo" : "frame"

                    let displayName = peripheral.name ?? (deviceType == "halo" ? "Halo" : "Frame")

                    

                    NoaLog.debug("FrameBluetoothManager: Found \(deviceType) device to restore: \(peripheral.identifier)")

                    

                    invokeFlutter("onPeripheralRestored", arguments: [

                        "uuid": peripheral.identifier.uuidString,

                        "name": displayName,

                        "type": deviceType,

                        "state": peripheral.state.rawValue

                    ])

                    

                    if peripheral.state == .disconnected {

                        guard self.isBluetoothAuthorized() else {

                            NoaLog.debug("FrameBluetoothManager: Skipping restore reconnect — Bluetooth not authorized")

                            break

                        }

                        NoaLog.debug("FrameBluetoothManager: Reconnecting to restored peripheral")

                        central.connect(peripheral, options: nil)

                    } else if peripheral.state == .connected {

                        peripheral.discoverServices([frameServiceUUID])

                    }

                }

            }

        }

    }

    

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {

        NoaLog.debug("FrameBluetoothManager: Connected to \(peripheral.identifier)")

        

        invokeFlutter("onPeripheralConnected", arguments: [

            "uuid": peripheral.identifier.uuidString,

            "name": peripheral.name ?? "Unknown"

        ])

        

        peripheral.discoverServices([frameServiceUUID])

    }

    

    func centralManager(_ central: CBCentralManager, 

                       didDisconnectPeripheral peripheral: CBPeripheral, 

                       error: Error?) {

        NoaLog.debug("FrameBluetoothManager: Disconnected from \(peripheral.identifier), error: \(error?.localizedDescription ?? "none")")

        

        invokeFlutter("onPeripheralDisconnected", arguments: [

            "uuid": peripheral.identifier.uuidString,

            "error": error?.localizedDescription

        ])

        

        if UIApplication.shared.applicationState == .background {

            guard isBluetoothAuthorized() else {

                NoaLog.debug("FrameBluetoothManager: Skipping background reconnect — Bluetooth not authorized")

                return

            }

            NoaLog.debug("FrameBluetoothManager: Auto-reconnecting in background")

            central.connect(peripheral, options: nil)

        }

    }

    

    func centralManager(_ central: CBCentralManager, 

                       didFailToConnect peripheral: CBPeripheral, 

                       error: Error?) {

        NoaLog.debug("FrameBluetoothManager: Failed to connect to \(peripheral.identifier), error: \(error?.localizedDescription ?? "unknown")")

        

        invokeFlutter("onConnectionFailed", arguments: [

            "uuid": peripheral.identifier.uuidString,

            "error": error?.localizedDescription ?? "Unknown error"

        ])

    }

}



// MARK: - CBPeripheralDelegate

extension FrameBluetoothManager: CBPeripheralDelegate {

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {

        guard error == nil, let services = peripheral.services else {

            NoaLog.debug("FrameBluetoothManager: Service discovery failed: \(error?.localizedDescription ?? "unknown")")

            return

        }

        

        for service in services {

            if service.uuid == frameServiceUUID {

                NoaLog.debug("FrameBluetoothManager: Found Frame service")

                peripheral.discoverCharacteristics(

                    [txCharacteristicUUID, rxCharacteristicUUID], 

                    for: service

                )

            }

        }

    }

    

    func peripheral(_ peripheral: CBPeripheral, 

                   didDiscoverCharacteristicsFor service: CBService, 

                   error: Error?) {

        guard error == nil, let characteristics = service.characteristics else {

            NoaLog.debug("FrameBluetoothManager: Characteristic discovery failed: \(error?.localizedDescription ?? "unknown")")

            return

        }

        

        for characteristic in characteristics {

            if characteristic.uuid == txCharacteristicUUID {

                txCharacteristic = characteristic

                NoaLog.debug("FrameBluetoothManager: Found TX characteristic")

            } else if characteristic.uuid == rxCharacteristicUUID {

                rxCharacteristic = characteristic

                NoaLog.debug("FrameBluetoothManager: Found RX characteristic")

                peripheral.setNotifyValue(true, for: characteristic)

            }

        }

        

        if txCharacteristic != nil && rxCharacteristic != nil {

            NoaLog.debug("FrameBluetoothManager: All characteristics ready")

            invokeFlutter("onPeripheralReady", arguments: [

                "uuid": peripheral.identifier.uuidString

            ])

        }

    }

    

    func peripheral(_ peripheral: CBPeripheral, 

                   didUpdateValueFor characteristic: CBCharacteristic, 

                   error: Error?) {

        guard error == nil, let data = characteristic.value else { return }

        

        invokeFlutter("onDataReceived", arguments: [

            "uuid": peripheral.identifier.uuidString,

            "data": FlutterStandardTypedData(bytes: data)

        ])

    }

    

    func peripheral(_ peripheral: CBPeripheral, 

                   didUpdateNotificationStateFor characteristic: CBCharacteristic, 

                   error: Error?) {

        if error != nil {

            NoaLog.debug("FrameBluetoothManager: Failed to update notification state: \(error!.localizedDescription)")

        } else {

            NoaLog.debug("FrameBluetoothManager: Notification state updated for \(characteristic.uuid): \(characteristic.isNotifying)")

        }

    }

}

