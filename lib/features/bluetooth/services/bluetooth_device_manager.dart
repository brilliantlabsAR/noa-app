import 'dart:async';
import 'dart:io';

import 'package:flutter_blue_plus/flutter_blue_plus.dart'
    hide BluetoothConnectionState;
import 'package:brilliant_ble/brilliant_bluetooth.dart';
import 'package:brilliant_ble/brilliant_device.dart';
import 'package:brilliant_ble/brilliant_scanned_device.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/bluetooth_constants.dart';
import 'package:noa/core/constants/device_constants.dart';
import 'package:noa/features/bluetooth/services/bluetooth_state.dart';
import 'package:noa/models/device_history.dart';
import 'package:noa/core/utils/user_prefs.dart';

final _log = Logger('BluetoothDeviceManager');

/// Manages system-level device discovery and pairing detection.
///
/// This service handles discovering Frame/Halo devices that are already
/// connected or paired at the system level (iOS/Android Bluetooth settings).
/// It uses Flutter Blue Plus's three key APIs:
/// - connectedDevices: Devices with active GATT connections
/// - systemDevices: Devices connected to system by any app (iOS critical)
/// - bondedDevices: Android bonded/paired devices
///
/// This manager is designed to be non-blocking and focused solely on
/// system-level device discovery, not connection management.
class BluetoothDeviceManager {
  /// Check if a specific device is already connected at the system level.
  ///
  /// This method checks three sources in order:
  /// 1. FlutterBluePlus.connectedDevices - Active GATT connections
  /// 2. FlutterBluePlus.systemDevices - System-connected devices (iOS)
  /// 3. FlutterBluePlus.bondedDevices - Android bonded devices (if applicable)
  ///
  /// The method wraps successful discoveries with BrilliantBluetooth.enableServices()
  /// to make them ready for use.
  ///
  /// [deviceId] The remote ID of the device to check
  /// [autoConnect] Whether to automatically connect if found (default: true)
  /// [onDeviceFound] Callback invoked when device is found and connected
  ///
  /// Returns true if device was found (and connected if autoConnect=true)
  static Future<bool> checkForSystemConnectedDevice(
    String deviceId, {
    bool autoConnect = true,
    Future<void> Function(BrilliantDevice, String)? onDeviceFound,
  }) async {
    if (deviceId.isEmpty) {
      _log.fine('Empty device ID, skipping system device check');
      return false;
    }

    try {
      _log.fine('Checking for system-connected device: $deviceId');

      // Check 1: Flutter Blue Plus connected devices (active GATT connections)
      final connectedDevices = FlutterBluePlus.connectedDevices;
      for (final device in connectedDevices) {
        if (device.remoteId.toString() == deviceId) {
          _log.info('Found device in connectedDevices: ${device.remoteId}');

          // Verify Frame services are present
          try {
            final services = await device.discoverServices().timeout(
              BluetoothConstants.quickServiceDiscoveryTimeout,
            );
            final hasFrameService = services.any(
              (s) => s.serviceUuid == DeviceServiceUuids.frameServiceGuid,
            );

            if (hasFrameService) {
              _log.info('Verified Frame services present on device');

              if (!autoConnect) {
                _log.info(
                  'Auto-connect disabled, device found but not connecting',
                );
                return true;
              }

              // Enable services and notify caller
              final connectedDevice = await BrilliantBluetooth.enableServices(
                device,
              );

              if (onDeviceFound != null) {
                await onDeviceFound(connectedDevice, deviceId);
              }

              _log.info('System-connected device restored successfully');
              return true;
            }
          } catch (e) {
            _log.fine(
              'Error verifying services for device ${device.remoteId}: $e',
            );
          }
        }
      }

      // Check 2: Flutter Blue Plus system devices (critical for iOS)
      _log.fine('Checking system devices for: $deviceId');
      final systemDevices = await FlutterBluePlus.systemDevices([
        DeviceServiceUuids.frameServiceGuid,
      ]).timeout(BluetoothConstants.serviceDiscoveryTimeout);

      for (final device in systemDevices) {
        if (device.remoteId.toString() == deviceId) {
          _log.info('Found device in systemDevices: ${device.remoteId}');

          if (!autoConnect) {
            _log.info(
              'Auto-connect disabled, system device found but not connecting',
            );
            return true;
          }

          // Connect to system device
          try {
            try {
              await device
                  .connect(timeout: BluetoothConstants.connectionTimeout)
                  .timeout(BluetoothConstants.connectionTimeout);
            } on TimeoutException {
              await device.disconnect();
              _log.warning('System device connect timed out');
              return false;
            }

            final connectedDevice = await BrilliantBluetooth.enableServices(
              device,
            );

            if (onDeviceFound != null) {
              await onDeviceFound(connectedDevice, deviceId);
            }

            _log.info('System device connected successfully');
            return true;
          } catch (e) {
            _log.warning(
              'Error connecting to system device ${device.remoteId}: $e',
            );
          }
        }
      }

      // Check 3: Android bonded devices (if applicable)
      if (Platform.isAndroid) {
        _log.fine('Checking bonded devices for: $deviceId');
        final bondedDevices = await FlutterBluePlus.bondedDevices.timeout(
          const Duration(seconds: 3),
        );

        for (final device in bondedDevices) {
          if (device.remoteId.toString() == deviceId) {
            _log.info('Found device in bondedDevices: ${device.remoteId}');

            if (!autoConnect) {
              _log.info(
                'Auto-connect disabled, bonded device found but not connecting',
              );
              return true;
            }

            // Attempt connection to bonded device
            try {
              try {
                await device
                    .connect(timeout: BluetoothConstants.connectionTimeout)
                    .timeout(BluetoothConstants.connectionTimeout);
              } on TimeoutException {
                await device.disconnect();
                _log.warning('Bonded device connect timed out');
                return false;
              }

              // Verify Frame services
              final services = await device.discoverServices().timeout(
                BluetoothConstants.serviceDiscoveryTimeout,
              );
              final hasFrameService = services.any(
                (s) => s.serviceUuid == DeviceServiceUuids.frameServiceGuid,
              );

              if (hasFrameService) {
                final connectedDevice = await BrilliantBluetooth.enableServices(
                  device,
                );

                if (onDeviceFound != null) {
                  await onDeviceFound(connectedDevice, deviceId);
                }

                _log.info('Bonded device connected successfully');
                return true;
              } else {
                _log.info(
                  'Bonded device ${device.remoteId} is not a Frame device',
                );
                await device.disconnect();
              }
            } catch (e) {
              _log.warning(
                'Error connecting to bonded device ${device.remoteId}: $e',
              );
            }
          }
        }
      }

      _log.fine('Device $deviceId not found in any system sources');
      return false;
    } catch (e) {
      _log.warning('Error checking for system-connected device: $e');
      return false;
    }
  }

  /// Detect if any Frame/Halo devices are paired at the system level.
  ///
  /// This is a UI-triggered method that delegates to either the connect-capable
  /// scanForSystemPairedDevices() or a detect-only detection path.
  ///
  /// [autoConnect] Whether to automatically connect if devices are found
  ///
  /// Returns true if any Frame/Halo devices were found
  static Future<bool> detectSystemPairedDevices({
    bool autoConnect = true,
  }) async {
    _log.info(
      'UI requested system-paired device detection, autoConnect: $autoConnect',
    );

    if (autoConnect) {
      // Delegate to the connect-capable path for unified behavior
      return await scanForSystemPairedDevices(autoConnect: true);
    }

    // Detect-only path (inlined from BluetoothPlatformService)
    try {
      _log.info(
        "Detecting system-connected Frame/Halo devices (no auto-connect)",
      );

      // First check if we already have active GATT connections to Frame devices
      final connectedDevices = FlutterBluePlus.connectedDevices;
      for (final device in connectedDevices) {
        try {
          final services = await device.discoverServices().timeout(
            BluetoothConstants.quickServiceDiscoveryTimeout,
          );
          final hasFrameService = services.any(
            (s) => s.serviceUuid == DeviceServiceUuids.frameServiceGuid,
          );

          if (hasFrameService) {
            _log.info(
              "Found already connected Frame device: ${device.advName} (${device.remoteId})",
            );
            return true; // Found but don't auto-connect
          }
        } catch (e) {
          _log.fine("Error checking connected device ${device.remoteId}: $e");
        }
      }

      // Check for system devices (devices connected to system by any app)
      _log.info("Checking for system-connected Frame devices");

      try {
        // Use systemDevices to find devices connected to system
        // On iOS, we need to provide service UUIDs; on Android it's ignored
        final systemDevices = await FlutterBluePlus.systemDevices([
          DeviceServiceUuids.frameServiceGuid,
        ]).timeout(BluetoothConstants.serviceDiscoveryTimeout);

        _log.info(
          "Found ${systemDevices.length} system devices with Frame service",
        );

        if (systemDevices.isNotEmpty) {
          for (final device in systemDevices) {
            _log.info(
              "System Frame device detected: ${device.advName} (${device.remoteId})",
            );
          }
          return true; // Found devices but don't auto-connect
        }

        if (systemDevices.isEmpty) {
          _log.info(
            "No Frame devices found in system devices, trying fallback scan",
          );

          // Fallback: try a quick scan for advertising Frame devices
          return await _fallbackDetectAdvertisingGlasses();
        }
      } catch (e) {
        _log.warning("Error checking system devices: $e, trying fallback scan");
        return await _fallbackDetectAdvertisingGlasses();
      }

      _log.info("No Frame devices found in system devices or scan");
      return false;
    } catch (e) {
      _log.warning("Error in detectSystemPairedDevices: $e");
      return false;
    }
  }

  /// Scan for system-paired Frame/Halo devices and optionally connect.
  ///
  /// This method performs a comprehensive search for Frame devices:
  /// 1. Check connectedDevices for active GATT connections
  /// 2. Check systemDevices for system-level connections (iOS critical)
  /// 3. Fall back to active scanning if needed
  ///
  /// On iOS, systemDevices is critical because iOS automatically maintains
  /// connections to previously paired peripherals.
  ///
  /// [autoConnect] Whether to automatically connect to found devices
  /// [onDeviceFound] Callback for when device is found and connected
  /// [onStateUpdate] Callback for connection state updates
  /// [onDevicesUpdate] Callback for discovered devices list updates
  ///
  /// Returns true if a Frame device was found (and connected if autoConnect=true)
  static Future<bool> scanForSystemPairedDevices({
    bool autoConnect = true,
    Future<void> Function(BrilliantDevice, String)? onDeviceFound,
    Function(BluetoothConnectionState)? onStateUpdate,
    Function(List<BrilliantScannedDevice>)? onDevicesUpdate,
  }) async {
    try {
      _log.info('Checking for system-connected Frame/Halo devices');

      // Step 1: Check if we already have active GATT connections to Frame devices
      final connectedDevices = FlutterBluePlus.connectedDevices;
      for (final device in connectedDevices) {
        try {
          final services = await device.discoverServices().timeout(
            BluetoothConstants.quickServiceDiscoveryTimeout,
          );
          final hasFrameService = services.any(
            (s) => s.serviceUuid == DeviceServiceUuids.frameServiceGuid,
          );

          if (hasFrameService) {
            _log.info(
              'Found already connected Frame device: ${device.advName} (${device.remoteId})',
            );

            if (!autoConnect) {
              _log.info(
                'Auto-connect disabled, Frame device found but not connecting',
              );
              return true; // Found device but don't connect
            }

            // Wrap in BrilliantDevice and update state
            final connectedDevice = await BrilliantBluetooth.enableServices(
              device,
            );

            if (onDeviceFound != null) {
              await onDeviceFound(connectedDevice, device.remoteId.toString());
            }

            return true;
          }
        } catch (e) {
          _log.fine('Error checking connected device ${device.remoteId}: $e');
        }
      }

      // Step 2: Check for system devices (devices connected to system by any app)
      _log.info('Checking for system-connected Frame devices');

      try {
        // Use systemDevices to find devices connected to system
        // On iOS, we need to provide service UUIDs; on Android it's ignored
        final systemDevices = await FlutterBluePlus.systemDevices([
          DeviceServiceUuids.frameServiceGuid,
        ]).timeout(BluetoothConstants.serviceDiscoveryTimeout);

        _log.info(
          'Found ${systemDevices.length} system devices with Frame service',
        );

        for (final device in systemDevices) {
          _log.info(
            'System device found: ${device.advName} (${device.remoteId})',
          );

          try {
            // Connect our app to this system device
            await device
                .connect(timeout: BluetoothConstants.connectionTimeout)
                .timeout(BluetoothConstants.connectionTimeout);
            _log.info('Connected to system device ${device.remoteId}');

            // Verify it's actually a Frame device by checking services
            final services = await device.discoverServices().timeout(
              BluetoothConstants.serviceDiscoveryTimeout,
            );
            final hasFrameService = services.any(
              (s) => s.serviceUuid == DeviceServiceUuids.frameServiceGuid,
            );

            if (hasFrameService) {
              _log.info(
                'Verified system device ${device.remoteId} is a Frame device!',
              );

              if (!autoConnect) {
                _log.info(
                  'Auto-connect disabled, system Frame device found but not connecting',
                );
                await device.disconnect(); // Disconnect since we connected for verification
                return true; // Found device but don't connect
              }

              // Wrap in BrilliantDevice and save
              final connectedDevice = await BrilliantBluetooth.enableServices(
                device,
              );

              if (onDeviceFound != null) {
                await onDeviceFound(
                  connectedDevice,
                  device.remoteId.toString(),
                );
              }

              return true;
            } else {
              _log.info(
                'System device ${device.remoteId} is not a Frame device, disconnecting',
              );
              await device.disconnect();
            }
          } catch (e) {
            _log.warning(
              'Error connecting to system device ${device.remoteId}: $e',
            );
          }
        }

        if (systemDevices.isEmpty) {
          _log.info(
            'No Frame devices found in system devices, trying fallback scan',
          );

          // Step 3: Fallback to active scanning
          return await _fallbackScanForAdvertisingGlasses(
            autoConnect: autoConnect,
            onDeviceFound: onDeviceFound,
            onStateUpdate: onStateUpdate,
            onDevicesUpdate: onDevicesUpdate,
          );
        }
      } catch (e) {
        _log.warning('Error checking system devices: $e, trying fallback scan');
        return await _fallbackScanForAdvertisingGlasses(
          autoConnect: autoConnect,
          onDeviceFound: onDeviceFound,
          onStateUpdate: onStateUpdate,
          onDevicesUpdate: onDevicesUpdate,
        );
      }

      _log.info('No Frame devices found in system devices or scan');
      return false;
    } catch (error) {
      _log.warning('Error scanning for system-paired devices: $error');
      return false;
    }
  }

  /// Fallback detect for Frame devices (detect-only, no connection).
  ///
  /// This performs an active BLE scan to find advertising Frame devices without
  /// connecting to them. Used by detectSystemPairedDevices when system APIs
  /// don't find any devices.
  ///
  /// Returns true if any Frame device was found
  static Future<bool> _fallbackDetectAdvertisingGlasses() async {
    _log.info(
      'Starting fallback detect for advertising Frame devices (no auto-connect)',
    );

    try {
      const scanTimeout = BluetoothConstants.fallbackScanTimeout;
      final completer = Completer<bool>();
      Timer? timeoutTimer;
      StreamSubscription<BrilliantScannedDevice>? scanSub;

      // Set up timeout
      timeoutTimer = Timer(scanTimeout, () {
        _log.info("Fallback detect timeout reached");
        if (!completer.isCompleted) {
          completer.complete(false);
        }
      });

      try {
        // Start scanning for Frame devices
        final scanStream = BrilliantBluetooth.scan();

        scanSub = scanStream.listen(
          (scannedDevice) {
            if (_isBrilliantGlasses(scannedDevice)) {
              _log.info(
                "Found Frame device during fallback detect: ${scannedDevice.device.advName} (${scannedDevice.device.remoteId})",
              );
              if (!completer.isCompleted) {
                completer.complete(true); // Found but don't connect
              }
            }
          },
          onError: (error) {
            _log.warning("Error during fallback detect scan: $error");
            if (!completer.isCompleted) {
              completer.complete(false);
            }
          },
          onDone: () {
            _log.info("Fallback detect scan completed");
            if (!completer.isCompleted) {
              completer.complete(false);
            }
          },
        );

        final result = await completer.future;
        return result;
      } finally {
        // Cleanup
        timeoutTimer.cancel();
        scanSub?.cancel();
        try {
          await BrilliantBluetooth.stopScan();
        } catch (e) {
          _log.fine("Error stopping scan (may be expected): $e");
        }
      }
    } catch (e) {
      _log.warning("Error in fallback detect: $e");
      return false;
    }
  }

  /// Fallback scan for advertising Frame devices when system APIs don't find any.
  ///
  /// This performs an active BLE scan to find advertising Frame devices. It's
  /// used when systemDevices doesn't return any results (e.g., device is not
  /// currently connected at system level but is advertising).
  ///
  /// [autoConnect] Whether to automatically connect to found devices
  /// [onDeviceFound] Callback for when device is found and connected
  /// [onStateUpdate] Callback for connection state updates
  /// [onDevicesUpdate] Callback for discovered devices list updates
  ///
  /// Returns true if a Frame device was found and connected
  static Future<bool> _fallbackScanForAdvertisingGlasses({
    bool autoConnect = true,
    Future<void> Function(BrilliantDevice, String)? onDeviceFound,
    Function(BluetoothConnectionState)? onStateUpdate,
    Function(List<BrilliantScannedDevice>)? onDevicesUpdate,
  }) async {
    _log.info('Starting fallback scan for advertising Frame devices');

    try {
      const scanTimeout = BluetoothConstants.fallbackScanTimeout;
      final completer = Completer<BrilliantScannedDevice?>();
      StreamSubscription? scanSub;
      Timer? scanTimer;
      final discoveredDevices = <BrilliantScannedDevice>[];

      // Set up scan timeout
      scanTimer = Timer(scanTimeout, () {
        if (!completer.isCompleted) {
          completer.complete(null);
        }
      });

      // Update UI state if callback provided
      onStateUpdate?.call(BluetoothConnectionState.scanning);

      // Start scanning
      scanSub = BrilliantBluetooth.scan().listen(
        (device) {
          // Update discovered devices list if UI updates are enabled
          if (onDevicesUpdate != null) {
            final existingIndex = discoveredDevices.indexWhere(
              (d) => d.device.remoteId == device.device.remoteId,
            );

            if (existingIndex >= 0) {
              discoveredDevices[existingIndex] = device;
            } else {
              discoveredDevices.add(device);
            }

            onDevicesUpdate(List.from(discoveredDevices));
          }

          // Check if this is a Frame device
          if (_isBrilliantGlasses(device)) {
            _log.info("Found Frame device: ${device.device.advName}");
            if (!completer.isCompleted) {
              completer.complete(device);
            }
          }
        },
        onError: (error) {
          _log.warning("Scan error: $error");
          onStateUpdate?.call(BluetoothConnectionState.error);
          if (!completer.isCompleted) {
            completer.complete(null);
          }
        },
        onDone: () {
          _log.fine("Scan stream completed");
        },
        cancelOnError: true,
      );

      final found = await completer.future;

      // Clean up
      scanTimer.cancel();
      await scanSub.cancel();
      try {
        await BrilliantBluetooth.stopScan();
      } catch (e) {
        _log.fine("Error stopping scan (may be expected): $e");
      }

      if (found == null) {
        return false;
      }

      final deviceId = found.device.remoteId.toString();
      final isSystemPaired = await isDeviceSystemPaired(deviceId);

      if (isSystemPaired) {
        if (!autoConnect) {
          return true;
        }

        _log.info('Found system-paired Frame device: $deviceId');

        if (onDeviceFound != null) {
          try {
            // Connect to the device
            try {
              await found.device
                  .connect(timeout: BluetoothConstants.connectionTimeout)
                  .timeout(BluetoothConstants.connectionTimeout);

              final connectedDevice = await BrilliantBluetooth.enableServices(
                found.device,
              );

              await onDeviceFound(connectedDevice, deviceId);
              return true;
            } on TimeoutException {
              await found.device.disconnect();
              _log.warning('Connect to scanned Frame device timed out');
              // UI can retry here
              return false;
            }
          } catch (e) {
            _log.warning(
              'Failed to connect to scanned Frame device $deviceId: $e',
            );
          }
        }
      }

      return false;
    } catch (e) {
      _log.warning("Error in fallback scan: $e");
      return false;
    }
  }

  /// Check if a scanned device is a Frame/Halo device
  static bool _isBrilliantGlasses(BrilliantScannedDevice scannedDevice) {
    final deviceName = scannedDevice.device.advName.toLowerCase();
    final deviceId = scannedDevice.device.remoteId.toString();

    _log.fine(
      "Checking if device is Frame/Halo: name='$deviceName', id='$deviceId'",
    );

    // Look for Frame/Halo in device name
    if (deviceName.contains('frame') || deviceName.contains('halo')) {
      _log.fine(
        "Device $deviceId identified as Frame/Halo by name: '$deviceName'",
      );
      return true;
    }

    _log.fine("Device $deviceId rejected - not a Frame/Halo device");
    return false;
  }

  /// Check if a device is paired at the system level (iOS/Android).
  ///
  /// Platform-specific behavior:
  /// - iOS: Always returns true (iOS doesn't expose bonding state, assumes available)
  /// - Android: Returns false (using FB+ only path, no CDM or bond state queries)
  ///
  /// This method is used to determine if a discovered device should be
  /// automatically connected or if pairing is required first.
  ///
  /// [deviceId] The remote ID of the device to check
  ///
  /// Returns true if device is system-paired (platform-dependent)
  static Future<bool> isDeviceSystemPaired(String deviceId) async {
    try {
      _log.info('Checking system pairing for device $deviceId');

      if (Platform.isIOS) {
        _log.info('iOS platform - assuming device $deviceId is available');
        return true;
      }

      // Android FB+ only path: do not query CDM or bond state here.
      _log.info(
        'Android FB+ only: treating device $deviceId as not system-paired',
      );
      return false;
    } catch (e) {
      _log.warning('Error checking if device $deviceId is system paired: $e');
      return false;
    }
  }

  /// Helper to save discovered Frame device to user preferences.
  ///
  /// This method saves the device ID and adds it to device history for
  /// future reference. It also enables auto-reconnect by default for newly
  /// discovered devices.
  ///
  /// [deviceId] The remote ID of the device
  /// [deviceName] The advertised name of the device
  static Future<void> saveDeviceToPreferences(
    String deviceId,
    String deviceName,
  ) async {
    try {
      _log.info('Saving device $deviceId to preferences');

      final userPrefs = UserPrefs();

      // Save to preferences for future use
      await userPrefs.savePairedDevice(deviceId);
      await userPrefs.addOrUpdateDevice(
        DeviceHistory(
          id: deviceId,
          name: deviceName,
          macAddress: deviceId,
          lastConnected: DateTime.now(),
        ),
      );

      // Enable auto-reconnect by default for newly found devices
      await userPrefs.setGlobalAutoReconnectEnabled(true);

      _log.info('Device $deviceId saved to preferences successfully');
    } catch (e) {
      _log.warning('Error saving device to preferences: $e');
    }
  }
}
