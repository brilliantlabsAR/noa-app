// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'halo_device_bus.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Single source of truth for all BLE writes to the Halo/Frame device.
///
/// **Rules:**
/// - Only this file may call `device.sendMessage()`.
/// - Every method is device-null-safe: returns immediately if [device] is null.
/// - BLE exceptions are logged and **rethrown** — callers handle retry / recovery.
/// - All writes are serialized on [BleSendQueue] so concurrent callers cannot
///   race on [BrilliantDevice.dataResponse] ACK matching.
/// - Display/photo writes are dropped while Audio TX is live so LC3
///   never shares GATT with HUD, layout, or sprites. Callers may pass
///   [BleTrafficClass.control] for tiny session chrome (SpeechLayout /
///   0x70) so conversing can wake OLED during the listening cue.
///
/// **Domain ownership:**
/// - `DisplayController` owns WHAT to render (layout state, sprite building, sequencing).
/// - `HaloDeviceBus` owns HOW to write to the device (the BLE primitive).

@ProviderFor(HaloDeviceBus)
final haloDeviceBusProvider = HaloDeviceBusProvider._();

/// Single source of truth for all BLE writes to the Halo/Frame device.
///
/// **Rules:**
/// - Only this file may call `device.sendMessage()`.
/// - Every method is device-null-safe: returns immediately if [device] is null.
/// - BLE exceptions are logged and **rethrown** — callers handle retry / recovery.
/// - All writes are serialized on [BleSendQueue] so concurrent callers cannot
///   race on [BrilliantDevice.dataResponse] ACK matching.
/// - Display/photo writes are dropped while Audio TX is live so LC3
///   never shares GATT with HUD, layout, or sprites. Callers may pass
///   [BleTrafficClass.control] for tiny session chrome (SpeechLayout /
///   0x70) so conversing can wake OLED during the listening cue.
///
/// **Domain ownership:**
/// - `DisplayController` owns WHAT to render (layout state, sprite building, sequencing).
/// - `HaloDeviceBus` owns HOW to write to the device (the BLE primitive).
final class HaloDeviceBusProvider
    extends $NotifierProvider<HaloDeviceBus, void> {
  /// Single source of truth for all BLE writes to the Halo/Frame device.
  ///
  /// **Rules:**
  /// - Only this file may call `device.sendMessage()`.
  /// - Every method is device-null-safe: returns immediately if [device] is null.
  /// - BLE exceptions are logged and **rethrown** — callers handle retry / recovery.
  /// - All writes are serialized on [BleSendQueue] so concurrent callers cannot
  ///   race on [BrilliantDevice.dataResponse] ACK matching.
  /// - Display/photo writes are dropped while Audio TX is live so LC3
  ///   never shares GATT with HUD, layout, or sprites. Callers may pass
  ///   [BleTrafficClass.control] for tiny session chrome (SpeechLayout /
  ///   0x70) so conversing can wake OLED during the listening cue.
  ///
  /// **Domain ownership:**
  /// - `DisplayController` owns WHAT to render (layout state, sprite building, sequencing).
  /// - `HaloDeviceBus` owns HOW to write to the device (the BLE primitive).
  HaloDeviceBusProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'haloDeviceBusProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$haloDeviceBusHash();

  @$internal
  @override
  HaloDeviceBus create() => HaloDeviceBus();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$haloDeviceBusHash() => r'74c42918973a57ec09fa497970c79bd07e1aaa81';

/// Single source of truth for all BLE writes to the Halo/Frame device.
///
/// **Rules:**
/// - Only this file may call `device.sendMessage()`.
/// - Every method is device-null-safe: returns immediately if [device] is null.
/// - BLE exceptions are logged and **rethrown** — callers handle retry / recovery.
/// - All writes are serialized on [BleSendQueue] so concurrent callers cannot
///   race on [BrilliantDevice.dataResponse] ACK matching.
/// - Display/photo writes are dropped while Audio TX is live so LC3
///   never shares GATT with HUD, layout, or sprites. Callers may pass
///   [BleTrafficClass.control] for tiny session chrome (SpeechLayout /
///   0x70) so conversing can wake OLED during the listening cue.
///
/// **Domain ownership:**
/// - `DisplayController` owns WHAT to render (layout state, sprite building, sequencing).
/// - `HaloDeviceBus` owns HOW to write to the device (the BLE primitive).

abstract class _$HaloDeviceBus extends $Notifier<void> {
  void build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<void, void>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<void, void>,
              void,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
