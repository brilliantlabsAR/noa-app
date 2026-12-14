// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'router_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// One-shot provider that stores a pending overlay to open after base route loads

@ProviderFor(PendingOverlaySignal)
final pendingOverlaySignalProvider = PendingOverlaySignalProvider._();

/// One-shot provider that stores a pending overlay to open after base route loads
final class PendingOverlaySignalProvider
    extends $NotifierProvider<PendingOverlaySignal, PendingOverlay?> {
  /// One-shot provider that stores a pending overlay to open after base route loads
  PendingOverlaySignalProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pendingOverlaySignalProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pendingOverlaySignalHash();

  @$internal
  @override
  PendingOverlaySignal create() => PendingOverlaySignal();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PendingOverlay? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PendingOverlay?>(value),
    );
  }
}

String _$pendingOverlaySignalHash() =>
    r'65323a1e4ad06f817e458d1db6cf6b44069a5b4f';

/// One-shot provider that stores a pending overlay to open after base route loads

abstract class _$PendingOverlaySignal extends $Notifier<PendingOverlay?> {
  PendingOverlay? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<PendingOverlay?, PendingOverlay?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<PendingOverlay?, PendingOverlay?>,
              PendingOverlay?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Provider for the GoRouter instance

@ProviderFor(goRouter)
final goRouterProvider = GoRouterProvider._();

/// Provider for the GoRouter instance

final class GoRouterProvider
    extends $FunctionalProvider<GoRouter, GoRouter, GoRouter>
    with $Provider<GoRouter> {
  /// Provider for the GoRouter instance
  GoRouterProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'goRouterProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$goRouterHash();

  @$internal
  @override
  $ProviderElement<GoRouter> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  GoRouter create(Ref ref) {
    return goRouter(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(GoRouter value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<GoRouter>(value),
    );
  }
}

String _$goRouterHash() => r'c4fe926775c3231a0df739a29e25711b7b601c9a';

/// Provider for the RouterChangeNotifier that bridges Riverpod state with GoRouter

@ProviderFor(routerChangeNotifier)
final routerChangeNotifierProvider = RouterChangeNotifierProvider._();

/// Provider for the RouterChangeNotifier that bridges Riverpod state with GoRouter

final class RouterChangeNotifierProvider
    extends
        $FunctionalProvider<
          RouterChangeNotifier,
          RouterChangeNotifier,
          RouterChangeNotifier
        >
    with $Provider<RouterChangeNotifier> {
  /// Provider for the RouterChangeNotifier that bridges Riverpod state with GoRouter
  RouterChangeNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'routerChangeNotifierProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$routerChangeNotifierHash();

  @$internal
  @override
  $ProviderElement<RouterChangeNotifier> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  RouterChangeNotifier create(Ref ref) {
    return routerChangeNotifier(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RouterChangeNotifier value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RouterChangeNotifier>(value),
    );
  }
}

String _$routerChangeNotifierHash() =>
    r'c083c2e93d65cc0b6776c241bd88bf50256b1206';

/// Navigation state provider that integrates with AppStateManager
/// This serves as a bridge between widgets and the AppStateManager navigation functionality

@ProviderFor(NavigationState)
final navigationStateProvider = NavigationStateProvider._();

/// Navigation state provider that integrates with AppStateManager
/// This serves as a bridge between widgets and the AppStateManager navigation functionality
final class NavigationStateProvider
    extends $NotifierProvider<NavigationState, NavigationStateModel> {
  /// Navigation state provider that integrates with AppStateManager
  /// This serves as a bridge between widgets and the AppStateManager navigation functionality
  NavigationStateProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'navigationStateProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$navigationStateHash();

  @$internal
  @override
  NavigationState create() => NavigationState();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(NavigationStateModel value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<NavigationStateModel>(value),
    );
  }
}

String _$navigationStateHash() => r'8e3ba0557816f58672392d3145ca616c9086e244';

/// Navigation state provider that integrates with AppStateManager
/// This serves as a bridge between widgets and the AppStateManager navigation functionality

abstract class _$NavigationState extends $Notifier<NavigationStateModel> {
  NavigationStateModel build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<NavigationStateModel, NavigationStateModel>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<NavigationStateModel, NavigationStateModel>,
              NavigationStateModel,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
