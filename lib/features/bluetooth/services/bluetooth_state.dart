import 'package:brilliant_ble/brilliant_device.dart';
import 'package:brilliant_ble/brilliant_scanned_device.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'bluetooth_state.freezed.dart';

/// Simple class to represent a script file for upload
class ScriptFile {
  final String filename;
  final String content;
  final String? assetPath;

  ScriptFile({required this.filename, required this.content, this.assetPath});

  int get size => content.length;
}

/// Connection states for the unified Bluetooth controller
enum BluetoothConnectionState {
  /// No device has ever been connected
  disconnected,

  /// A device was previously connected but is now offline
  offline,

  /// Device is sleeping (went to sleep naturally after 15-18s of inactivity)
  /// This is NORMAL behavior and not an error - device can be woken by tap
  sleeping,

  /// Currently scanning for devices
  scanning,

  /// Connecting to a device
  connecting,

  /// Connected and checking device status
  checking,

  /// Connected and ready
  connected,

  /// Connected but uploading scripts/firmware
  uploading,

  /// Connected but updating firmware via DFU
  firmwareUpdating,

  /// Error state
  error,

  /// Device might have been reset/unpaired - needs manual recovery
  deviceReset,
}

/// Unified Bluetooth controller state
@freezed
sealed class BluetoothControllerState with _$BluetoothControllerState {
  const factory BluetoothControllerState({
    @Default(BluetoothConnectionState.disconnected)
    BluetoothConnectionState connectionState,
    BrilliantDevice? connectedDevice,
    BrilliantScannedDevice? selectedDevice,
    @Default([]) List<BrilliantScannedDevice> discoveredDevices,
    @Default("") String deviceName,
    @Default("") String pairedDeviceId,
    @Default(false) bool isScanning,
    @Default(0.0) double uploadProgress,
    @Default(null) String? errorMessage,
    @Default(null) DateTime? lastConnectionTime,
    @Default(null) DateTime? lastActivityTime,
    @Default(false) bool isAutoReconnecting,
    @Default(0) int reconnectAttempts,
    @Default(5000) int currentMTU,
    @Default(false) bool userInitiatedDisconnect,
    @Default(true) bool autoReconnectEnabled,
    @Default(0) int consecutiveFailures,
    @Default(null) DateTime? lastFailureTime,
    @Default(false) bool suspectedDeviceReset,
    @Default(0.0) double firmwareUpdateProgress,
    @Default(null) String? currentFirmwarePhase,
    @Default(false) bool isDfuTransition,
    @Default(null) String? originalDeviceId,
    @Default(null) String? originalDeviceName,
    @Default(null) String? dfuDeviceId,
    @Default(false) bool scanningForDfu,
    @Default(null) DateTime? connectionStartTime,
    @Default(15) int connectionTimeoutSeconds,
  }) = _BluetoothControllerState;
}
