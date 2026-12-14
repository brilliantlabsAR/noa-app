// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'game_async_coordinator.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Waits for game FCM events after an enqueue HTTP 200.

@ProviderFor(GameAsyncCoordinator)
final gameAsyncCoordinatorProvider = GameAsyncCoordinatorProvider._();

/// Waits for game FCM events after an enqueue HTTP 200.
final class GameAsyncCoordinatorProvider
    extends $NotifierProvider<GameAsyncCoordinator, void> {
  /// Waits for game FCM events after an enqueue HTTP 200.
  GameAsyncCoordinatorProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'gameAsyncCoordinatorProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$gameAsyncCoordinatorHash();

  @$internal
  @override
  GameAsyncCoordinator create() => GameAsyncCoordinator();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$gameAsyncCoordinatorHash() =>
    r'b13b48860cb87de99208c3bff7ff0cd6d8812da1';

/// Waits for game FCM events after an enqueue HTTP 200.

abstract class _$GameAsyncCoordinator extends $Notifier<void> {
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
