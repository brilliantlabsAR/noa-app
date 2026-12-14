// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'overlay_coordinator.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Phase 2 of the overlay coordinator: the gate, the queue and the leave
/// confirm. Openers call [requestOpen] instead of their notifier directly;
/// the decision rules live in [decideOverlayOpen].

@ProviderFor(OverlayCoordinator)
final overlayCoordinatorProvider = OverlayCoordinatorProvider._();

/// Phase 2 of the overlay coordinator: the gate, the queue and the leave
/// confirm. Openers call [requestOpen] instead of their notifier directly;
/// the decision rules live in [decideOverlayOpen].
final class OverlayCoordinatorProvider
    extends $NotifierProvider<OverlayCoordinator, OverlayCoordinatorState> {
  /// Phase 2 of the overlay coordinator: the gate, the queue and the leave
  /// confirm. Openers call [requestOpen] instead of their notifier directly;
  /// the decision rules live in [decideOverlayOpen].
  OverlayCoordinatorProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'overlayCoordinatorProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$overlayCoordinatorHash();

  @$internal
  @override
  OverlayCoordinator create() => OverlayCoordinator();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(OverlayCoordinatorState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<OverlayCoordinatorState>(value),
    );
  }
}

String _$overlayCoordinatorHash() =>
    r'bec6df1670fb4973c0be828d287532e4c84b60a5';

/// Phase 2 of the overlay coordinator: the gate, the queue and the leave
/// confirm. Openers call [requestOpen] instead of their notifier directly;
/// the decision rules live in [decideOverlayOpen].

abstract class _$OverlayCoordinator extends $Notifier<OverlayCoordinatorState> {
  OverlayCoordinatorState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<OverlayCoordinatorState, OverlayCoordinatorState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<OverlayCoordinatorState, OverlayCoordinatorState>,
              OverlayCoordinatorState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
