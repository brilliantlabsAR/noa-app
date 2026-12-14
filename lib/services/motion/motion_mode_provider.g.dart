// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'motion_mode_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Walk-gate from Google Play services Activity Recognition (Android) /
/// `CMMotionActivityManager` (iOS) through activity_recognition_flutter.

@ProviderFor(MotionModeNotifier)
final motionModeNotifierProvider = MotionModeNotifierProvider._();

/// Walk-gate from Google Play services Activity Recognition (Android) /
/// `CMMotionActivityManager` (iOS) through activity_recognition_flutter.
final class MotionModeNotifierProvider
    extends $NotifierProvider<MotionModeNotifier, MotionMode> {
  /// Walk-gate from Google Play services Activity Recognition (Android) /
  /// `CMMotionActivityManager` (iOS) through activity_recognition_flutter.
  MotionModeNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'motionModeNotifierProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$motionModeNotifierHash();

  @$internal
  @override
  MotionModeNotifier create() => MotionModeNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(MotionMode value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<MotionMode>(value),
    );
  }
}

String _$motionModeNotifierHash() =>
    r'c0bddd97ac371f3a721ba1309473737a8844e693';

/// Walk-gate from Google Play services Activity Recognition (Android) /
/// `CMMotionActivityManager` (iOS) through activity_recognition_flutter.

abstract class _$MotionModeNotifier extends $Notifier<MotionMode> {
  MotionMode build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<MotionMode, MotionMode>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<MotionMode, MotionMode>,
              MotionMode,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

@ProviderFor(motionAllowsLiveLocation)
final motionAllowsLiveLocationProvider = MotionAllowsLiveLocationProvider._();

final class MotionAllowsLiveLocationProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  MotionAllowsLiveLocationProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'motionAllowsLiveLocationProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$motionAllowsLiveLocationHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return motionAllowsLiveLocation(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$motionAllowsLiveLocationHash() =>
    r'0efb8ca4202761b75ef0ec43006d4876c0dca2e3';

@ProviderFor(motionFreezesMap)
final motionFreezesMapProvider = MotionFreezesMapProvider._();

final class MotionFreezesMapProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  MotionFreezesMapProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'motionFreezesMapProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$motionFreezesMapHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return motionFreezesMap(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$motionFreezesMapHash() => r'd9d9b43cb1286bb49bc5535878ccd977c91508fc';
