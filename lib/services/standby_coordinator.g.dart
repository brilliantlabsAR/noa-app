// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'standby_coordinator.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(StandbyCoordinator)
final standbyCoordinatorProvider = StandbyCoordinatorProvider._();

final class StandbyCoordinatorProvider
    extends $NotifierProvider<StandbyCoordinator, StandbyCoordinatorState> {
  StandbyCoordinatorProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'standbyCoordinatorProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$standbyCoordinatorHash();

  @$internal
  @override
  StandbyCoordinator create() => StandbyCoordinator();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(StandbyCoordinatorState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<StandbyCoordinatorState>(value),
    );
  }
}

String _$standbyCoordinatorHash() =>
    r'97a77a05f9b1bf57222b9902abc319d6ed88e2fc';

abstract class _$StandbyCoordinator extends $Notifier<StandbyCoordinatorState> {
  StandbyCoordinatorState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<StandbyCoordinatorState, StandbyCoordinatorState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<StandbyCoordinatorState, StandbyCoordinatorState>,
              StandbyCoordinatorState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
