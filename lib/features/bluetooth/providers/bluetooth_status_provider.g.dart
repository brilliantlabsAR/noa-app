// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'bluetooth_status_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Simple state holder that BluetoothController explicitly controls
///
/// This provider maintains display state for the Bluetooth modal UI.
/// It has no business logic - just simple setters commanded by the controller.

@ProviderFor(BluetoothStatus)
final bluetoothStatusProvider = BluetoothStatusProvider._();

/// Simple state holder that BluetoothController explicitly controls
///
/// This provider maintains display state for the Bluetooth modal UI.
/// It has no business logic - just simple setters commanded by the controller.
final class BluetoothStatusProvider
    extends $NotifierProvider<BluetoothStatus, BluetoothStatusState> {
  /// Simple state holder that BluetoothController explicitly controls
  ///
  /// This provider maintains display state for the Bluetooth modal UI.
  /// It has no business logic - just simple setters commanded by the controller.
  BluetoothStatusProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'bluetoothStatusProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bluetoothStatusHash();

  @$internal
  @override
  BluetoothStatus create() => BluetoothStatus();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(BluetoothStatusState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<BluetoothStatusState>(value),
    );
  }
}

String _$bluetoothStatusHash() => r'26ef8f52544908c860b2c085ffd3a46f2cf65811';

/// Simple state holder that BluetoothController explicitly controls
///
/// This provider maintains display state for the Bluetooth modal UI.
/// It has no business logic - just simple setters commanded by the controller.

abstract class _$BluetoothStatus extends $Notifier<BluetoothStatusState> {
  BluetoothStatusState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<BluetoothStatusState, BluetoothStatusState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<BluetoothStatusState, BluetoothStatusState>,
              BluetoothStatusState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
