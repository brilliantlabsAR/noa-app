// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'bluetooth_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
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

@ProviderFor(BluetoothController)
final bluetoothControllerProvider = BluetoothControllerProvider._();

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
final class BluetoothControllerProvider
    extends $NotifierProvider<BluetoothController, BluetoothControllerState> {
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
  BluetoothControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'bluetoothControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bluetoothControllerHash();

  @$internal
  @override
  BluetoothController create() => BluetoothController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(BluetoothControllerState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<BluetoothControllerState>(value),
    );
  }
}

String _$bluetoothControllerHash() =>
    r'f7daf1f004fff361d3d1ed2617b64f06bddf7aff';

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

abstract class _$BluetoothController
    extends $Notifier<BluetoothControllerState> {
  BluetoothControllerState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<BluetoothControllerState, BluetoothControllerState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<BluetoothControllerState, BluetoothControllerState>,
              BluetoothControllerState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Bluetooth device display name

@ProviderFor(bluetoothDeviceName)
final bluetoothDeviceNameProvider = BluetoothDeviceNameProvider._();

/// Bluetooth device display name

final class BluetoothDeviceNameProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  /// Bluetooth device display name
  BluetoothDeviceNameProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'bluetoothDeviceNameProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bluetoothDeviceNameHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return bluetoothDeviceName(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$bluetoothDeviceNameHash() =>
    r'34bc2f4c2743cbe1cdbe40cb446932dcbb6c6201';

/// Connected Halo device handle (null when disconnected)

@ProviderFor(connectedBluetoothDevice)
final connectedBluetoothDeviceProvider = ConnectedBluetoothDeviceProvider._();

/// Connected Halo device handle (null when disconnected)

final class ConnectedBluetoothDeviceProvider
    extends
        $FunctionalProvider<
          BrilliantDevice?,
          BrilliantDevice?,
          BrilliantDevice?
        >
    with $Provider<BrilliantDevice?> {
  /// Connected Halo device handle (null when disconnected)
  ConnectedBluetoothDeviceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'connectedBluetoothDeviceProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$connectedBluetoothDeviceHash();

  @$internal
  @override
  $ProviderElement<BrilliantDevice?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  BrilliantDevice? create(Ref ref) {
    return connectedBluetoothDevice(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(BrilliantDevice? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<BrilliantDevice?>(value),
    );
  }
}

String _$connectedBluetoothDeviceHash() =>
    r'f715892990be1c67f987a2433fe8c710f92e86d0';

/// Current BLE connection state enum

@ProviderFor(bluetoothConnectionState)
final bluetoothConnectionStateProvider = BluetoothConnectionStateProvider._();

/// Current BLE connection state enum

final class BluetoothConnectionStateProvider
    extends
        $FunctionalProvider<
          BluetoothConnectionState,
          BluetoothConnectionState,
          BluetoothConnectionState
        >
    with $Provider<BluetoothConnectionState> {
  /// Current BLE connection state enum
  BluetoothConnectionStateProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'bluetoothConnectionStateProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bluetoothConnectionStateHash();

  @$internal
  @override
  $ProviderElement<BluetoothConnectionState> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  BluetoothConnectionState create(Ref ref) {
    return bluetoothConnectionState(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(BluetoothConnectionState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<BluetoothConnectionState>(value),
    );
  }
}

String _$bluetoothConnectionStateHash() =>
    r'd0e95b034faa942331ffc3866a6c85e7f831f3e7';
