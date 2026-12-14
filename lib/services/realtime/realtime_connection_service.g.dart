// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'realtime_connection_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// WebSocket session for app-message delivery.
///
/// [RealtimeConnectionState] is exposed for diagnostics only — UI should not
/// watch it unless a connection indicator is added deliberately.

@ProviderFor(RealtimeConnectionService)
final realtimeConnectionServiceProvider = RealtimeConnectionServiceProvider._();

/// WebSocket session for app-message delivery.
///
/// [RealtimeConnectionState] is exposed for diagnostics only — UI should not
/// watch it unless a connection indicator is added deliberately.
final class RealtimeConnectionServiceProvider
    extends
        $NotifierProvider<RealtimeConnectionService, RealtimeConnectionState> {
  /// WebSocket session for app-message delivery.
  ///
  /// [RealtimeConnectionState] is exposed for diagnostics only — UI should not
  /// watch it unless a connection indicator is added deliberately.
  RealtimeConnectionServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'realtimeConnectionServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$realtimeConnectionServiceHash();

  @$internal
  @override
  RealtimeConnectionService create() => RealtimeConnectionService();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RealtimeConnectionState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RealtimeConnectionState>(value),
    );
  }
}

String _$realtimeConnectionServiceHash() =>
    r'18363ee561164bb232dc89f98880eb8ae1d7bdb1';

/// WebSocket session for app-message delivery.
///
/// [RealtimeConnectionState] is exposed for diagnostics only — UI should not
/// watch it unless a connection indicator is added deliberately.

abstract class _$RealtimeConnectionService
    extends $Notifier<RealtimeConnectionState> {
  RealtimeConnectionState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<RealtimeConnectionState, RealtimeConnectionState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<RealtimeConnectionState, RealtimeConnectionState>,
              RealtimeConnectionState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
