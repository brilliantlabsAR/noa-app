// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'device_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(DeviceController)
final deviceControllerProvider = DeviceControllerProvider._();

final class DeviceControllerProvider
    extends $NotifierProvider<DeviceController, DeviceState> {
  DeviceControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'deviceControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$deviceControllerHash();

  @$internal
  @override
  DeviceController create() => DeviceController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DeviceState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DeviceState>(value),
    );
  }
}

String _$deviceControllerHash() => r'b9dcc636d6e9670774f91ffbd0dc180cb1aafe75';

abstract class _$DeviceController extends $Notifier<DeviceState> {
  DeviceState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<DeviceState, DeviceState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<DeviceState, DeviceState>,
              DeviceState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
