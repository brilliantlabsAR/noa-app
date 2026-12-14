// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'livekit_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(LiveKitController)
final liveKitControllerProvider = LiveKitControllerProvider._();

final class LiveKitControllerProvider
    extends $NotifierProvider<LiveKitController, LiveKitState> {
  LiveKitControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'liveKitControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$liveKitControllerHash();

  @$internal
  @override
  LiveKitController create() => LiveKitController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(LiveKitState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<LiveKitState>(value),
    );
  }
}

String _$liveKitControllerHash() => r'26f5a1d24b2ae9c8d31fa8f162bb1597c68aca38';

abstract class _$LiveKitController extends $Notifier<LiveKitState> {
  LiveKitState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<LiveKitState, LiveKitState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<LiveKitState, LiveKitState>,
              LiveKitState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

@ProviderFor(liveKitRoomStatus)
final liveKitRoomStatusProvider = LiveKitRoomStatusProvider._();

final class LiveKitRoomStatusProvider
    extends
        $FunctionalProvider<
          RoomConnectionStatus,
          RoomConnectionStatus,
          RoomConnectionStatus
        >
    with $Provider<RoomConnectionStatus> {
  LiveKitRoomStatusProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'liveKitRoomStatusProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$liveKitRoomStatusHash();

  @$internal
  @override
  $ProviderElement<RoomConnectionStatus> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  RoomConnectionStatus create(Ref ref) {
    return liveKitRoomStatus(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RoomConnectionStatus value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RoomConnectionStatus>(value),
    );
  }
}

String _$liveKitRoomStatusHash() => r'08fb79cdaddf03010b01318bcf5b6a46d5cf41b2';
