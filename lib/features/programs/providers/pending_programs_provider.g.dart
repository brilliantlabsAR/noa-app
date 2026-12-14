// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'pending_programs_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Holds the list of pending program creation requests for the current user.

@ProviderFor(PendingProgramsNotifier)
final pendingProgramsNotifierProvider = PendingProgramsNotifierProvider._();

/// Holds the list of pending program creation requests for the current user.
final class PendingProgramsNotifierProvider
    extends
        $NotifierProvider<
          PendingProgramsNotifier,
          List<PendingProgramRequest>
        > {
  /// Holds the list of pending program creation requests for the current user.
  PendingProgramsNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pendingProgramsNotifierProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pendingProgramsNotifierHash();

  @$internal
  @override
  PendingProgramsNotifier create() => PendingProgramsNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(List<PendingProgramRequest> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<List<PendingProgramRequest>>(value),
    );
  }
}

String _$pendingProgramsNotifierHash() =>
    r'4b781f78d04e9f0e0bbbfb9406aa23194710e178';

/// Holds the list of pending program creation requests for the current user.

abstract class _$PendingProgramsNotifier
    extends $Notifier<List<PendingProgramRequest>> {
  List<PendingProgramRequest> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref
            as $Ref<List<PendingProgramRequest>, List<PendingProgramRequest>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                List<PendingProgramRequest>,
                List<PendingProgramRequest>
              >,
              List<PendingProgramRequest>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Keeps pending-request state alive while logged in. Updates come from FCM.

@ProviderFor(pendingProgramsBridge)
final pendingProgramsBridgeProvider = PendingProgramsBridgeProvider._();

/// Keeps pending-request state alive while logged in. Updates come from FCM.

final class PendingProgramsBridgeProvider
    extends $FunctionalProvider<void, void, void>
    with $Provider<void> {
  /// Keeps pending-request state alive while logged in. Updates come from FCM.
  PendingProgramsBridgeProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pendingProgramsBridgeProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pendingProgramsBridgeHash();

  @$internal
  @override
  $ProviderElement<void> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  void create(Ref ref) {
    return pendingProgramsBridge(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$pendingProgramsBridgeHash() =>
    r'e70390b3dd4d0ffb09f54b0ecfeac017e7b81268';
