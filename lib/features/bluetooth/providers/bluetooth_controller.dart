import 'dart:async';
import 'dart:io';

import 'package:brilliant_ble/brilliant_bluetooth.dart';
import 'package:brilliant_ble/brilliant_connection_state.dart';
import 'package:brilliant_ble/brilliant_device.dart';
import 'package:brilliant_ble/brilliant_dfu_device.dart';
import 'package:brilliant_ble/brilliant_scanned_device.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart'
    hide BluetoothConnectionState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:mcumgr_flutter/mcumgr_flutter.dart' as mcumgr;
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/constants/bluetooth_constants.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/state/app_state.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/utils/foreground_service.dart';
import 'package:noa/core/utils/halo_charging_probe_frames.dart';
import 'package:noa/core/utils/halo_ota_battery_gate.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/ai_models/ai_models.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_status_provider.dart';
import 'package:noa/features/bluetooth/services/bluetooth_device_manager.dart';
import 'package:noa/features/bluetooth/services/bluetooth_preferences.dart';
import 'package:noa/features/bluetooth/services/bluetooth_reconnector.dart';
import 'package:noa/features/bluetooth/services/bluetooth_scanner.dart';
import 'package:noa/features/bluetooth/services/bluetooth_state.dart';
import 'package:noa/features/bluetooth/services/platform/android_bt_manager.dart';
import 'package:noa/features/bluetooth/services/platform/ios_bt_manager.dart';
import 'package:noa/features/bluetooth/utils/connect_modal_display_policy.dart';
import 'package:noa/features/speaker_id/providers/speaker_enrollment_gate_provider.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:noa/services/ble_connection_sound_service.dart';
import 'package:noa/services/bluetooth_restoration_service.dart';
import 'package:noa/services/bluetooth_scanning_service.dart';
import 'package:noa/services/dfu_service.dart';
import 'package:noa/services/halo_charging_sleep.dart';
import 'package:noa/services/halo_firmware_updater.dart';
import 'package:noa/services/permission_service.dart';
import 'package:noa/services/standby_coordinator.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

// Export public types for consumers
export 'package:noa/features/bluetooth/services/bluetooth_state.dart';

part 'bluetooth_controller.g.dart';
part 'bt/bluetooth_operations_mixin.dart';
part 'bt/bluetooth_scan_mixin.dart';
part 'bt/bluetooth_connect_mixin.dart';
part 'bt/bluetooth_reconnect_mixin.dart';
part 'bt/bluetooth_device_mixin.dart';
part 'bt/bluetooth_link_setup_mixin.dart';
part 'bt/bluetooth_connection_state_mixin.dart';

final _log = Logger("BluetoothController");

/// Slim Bluetooth Controller - Orchestrates Bluetooth services
///
/// This controller is a lightweight orchestrator that delegates to service classes:
/// - BluetoothScanner: Handles device scanning
/// - BluetoothConnector: Manages connections and disconnections
/// - BluetoothReconnector: Auto-reconnect logic
/// - BluetoothDeviceManager: System-level device discovery
/// - BluetoothPreferences: Persistence layer
///
/// The controller maintains state and coordinates service interactions,
/// but does not contain heavy implementation logic.
@Riverpod(keepAlive: true)
class BluetoothController extends _$BluetoothController
    with
        BluetoothOperationsMixin,
        _BluetoothScanMixin,
        _BluetoothConnectMixin,
        _BluetoothReconnectMixin,
        _BluetoothDeviceMixin,
        _BluetoothLinkSetupMixin,
        _BluetoothConnectionStateMixin {
  /// Riverpod requires [build] on the annotated class (not only on mixins).
  @override
  BluetoothControllerState build() => buildBluetoothState();
}

// ============================================================================
// Convenience Providers for UI Optimization
// ============================================================================
//
// Only providers with external consumers are kept. UI that needs other fields
// should use bluetoothControllerProvider.select(...) directly.

/// Bluetooth device display name
@riverpod
String bluetoothDeviceName(Ref ref) {
  return ref.watch(bluetoothControllerProvider.select((s) => s.deviceName));
}

/// Connected Halo device handle (null when disconnected)
@riverpod
BrilliantDevice? connectedBluetoothDevice(Ref ref) {
  return ref.watch(
    bluetoothControllerProvider.select((s) => s.connectedDevice),
  );
}

/// Current BLE connection state enum
@riverpod
BluetoothConnectionState bluetoothConnectionState(Ref ref) {
  return ref.watch(
    bluetoothControllerProvider.select((s) => s.connectionState),
  );
}
