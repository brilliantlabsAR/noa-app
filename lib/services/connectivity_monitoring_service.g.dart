// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'connectivity_monitoring_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(connectivityMonitoringService)
final connectivityMonitoringServiceProvider =
    ConnectivityMonitoringServiceProvider._();

final class ConnectivityMonitoringServiceProvider
    extends
        $FunctionalProvider<
          ConnectivityMonitoringService,
          ConnectivityMonitoringService,
          ConnectivityMonitoringService
        >
    with $Provider<ConnectivityMonitoringService> {
  ConnectivityMonitoringServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'connectivityMonitoringServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$connectivityMonitoringServiceHash();

  @$internal
  @override
  $ProviderElement<ConnectivityMonitoringService> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ConnectivityMonitoringService create(Ref ref) {
    return connectivityMonitoringService(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ConnectivityMonitoringService value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ConnectivityMonitoringService>(
        value,
      ),
    );
  }
}

String _$connectivityMonitoringServiceHash() =>
    r'720ee1704aab4cdac22cc290ccb9416beaadf060';

@ProviderFor(connectivityState)
final connectivityStateProvider = ConnectivityStateProvider._();

final class ConnectivityStateProvider
    extends
        $FunctionalProvider<
          AsyncValue<ConnectivityState>,
          ConnectivityState,
          Stream<ConnectivityState>
        >
    with
        $FutureModifier<ConnectivityState>,
        $StreamProvider<ConnectivityState> {
  ConnectivityStateProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'connectivityStateProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$connectivityStateHash();

  @$internal
  @override
  $StreamProviderElement<ConnectivityState> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<ConnectivityState> create(Ref ref) {
    return connectivityState(ref);
  }
}

String _$connectivityStateHash() => r'28da8e99b8127be53d140ccaaba4fd46e350d9d4';

@ProviderFor(isConnected)
final isConnectedProvider = IsConnectedProvider._();

final class IsConnectedProvider extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  IsConnectedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'isConnectedProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$isConnectedHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return isConnected(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$isConnectedHash() => r'e93a1653bdf151abada98d0065d5b792f6ed41d5';

@ProviderFor(canReachApi)
final canReachApiProvider = CanReachApiProvider._();

final class CanReachApiProvider extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  CanReachApiProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'canReachApiProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$canReachApiHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return canReachApi(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$canReachApiHash() => r'23e1ce24d7d634cbfdb96b6a2a622b8721ed0733';
