// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_state_manager.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Provider for the AppStateManager that serves as the single source of truth
/// for all global application state management.
///
/// This manager coordinates API authentication and user profile services.
/// It handles all state management and is the single entry point for UI operations.

@ProviderFor(AppStateManager)
final appStateManagerProvider = AppStateManagerProvider._();

/// Provider for the AppStateManager that serves as the single source of truth
/// for all global application state management.
///
/// This manager coordinates API authentication and user profile services.
/// It handles all state management and is the single entry point for UI operations.
final class AppStateManagerProvider
    extends $NotifierProvider<AppStateManager, AppState> {
  /// Provider for the AppStateManager that serves as the single source of truth
  /// for all global application state management.
  ///
  /// This manager coordinates API authentication and user profile services.
  /// It handles all state management and is the single entry point for UI operations.
  AppStateManagerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appStateManagerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appStateManagerHash();

  @$internal
  @override
  AppStateManager create() => AppStateManager();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AppState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AppState>(value),
    );
  }
}

String _$appStateManagerHash() => r'f8ff7ba1db4e70b46346c6b24ee1621366e98cd1';

/// Provider for the AppStateManager that serves as the single source of truth
/// for all global application state management.
///
/// This manager coordinates API authentication and user profile services.
/// It handles all state management and is the single entry point for UI operations.

abstract class _$AppStateManager extends $Notifier<AppState> {
  AppState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AppState, AppState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AppState, AppState>,
              AppState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
