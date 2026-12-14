// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'connectivity_validation_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Centralized service for validating node connectivity requirements
/// This service provides a consistent way to check if nodes have the required
/// device connections and provides real-time updates when connectivity changes

@ProviderFor(ConnectivityValidationService)
final connectivityValidationServiceProvider =
    ConnectivityValidationServiceProvider._();

/// Centralized service for validating node connectivity requirements
/// This service provides a consistent way to check if nodes have the required
/// device connections and provides real-time updates when connectivity changes
final class ConnectivityValidationServiceProvider
    extends
        $NotifierProvider<
          ConnectivityValidationService,
          ConnectivityValidationState
        > {
  /// Centralized service for validating node connectivity requirements
  /// This service provides a consistent way to check if nodes have the required
  /// device connections and provides real-time updates when connectivity changes
  ConnectivityValidationServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'connectivityValidationServiceProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$connectivityValidationServiceHash();

  @$internal
  @override
  ConnectivityValidationService create() => ConnectivityValidationService();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ConnectivityValidationState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ConnectivityValidationState>(value),
    );
  }
}

String _$connectivityValidationServiceHash() =>
    r'f0e6a88110c588b904227e8b46df5e2ab03519bd';

/// Centralized service for validating node connectivity requirements
/// This service provides a consistent way to check if nodes have the required
/// device connections and provides real-time updates when connectivity changes

abstract class _$ConnectivityValidationService
    extends $Notifier<ConnectivityValidationState> {
  ConnectivityValidationState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref
            as $Ref<ConnectivityValidationState, ConnectivityValidationState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                ConnectivityValidationState,
                ConnectivityValidationState
              >,
              ConnectivityValidationState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
