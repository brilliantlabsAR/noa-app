// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'agent_rpc_client.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Single source of truth for all LiveKit `performRpc()` calls.
///
/// **Rules:**
/// - Only this file may call `room.localParticipant.performRpc()`.
/// - Coalesces concurrent identical calls (same method + payload) to prevent
///   the LiveKit "Bad state: Future already completed" crash.
/// - Connection-safe: returns a descriptive error string when not connected;
///   never throws to callers.
/// - The agent startup retry loop ([configureVasListeningAgent]) lives here.

@ProviderFor(AgentRpcClient)
final agentRpcClientProvider = AgentRpcClientProvider._();

/// Single source of truth for all LiveKit `performRpc()` calls.
///
/// **Rules:**
/// - Only this file may call `room.localParticipant.performRpc()`.
/// - Coalesces concurrent identical calls (same method + payload) to prevent
///   the LiveKit "Bad state: Future already completed" crash.
/// - Connection-safe: returns a descriptive error string when not connected;
///   never throws to callers.
/// - The agent startup retry loop ([configureVasListeningAgent]) lives here.
final class AgentRpcClientProvider
    extends $NotifierProvider<AgentRpcClient, void> {
  /// Single source of truth for all LiveKit `performRpc()` calls.
  ///
  /// **Rules:**
  /// - Only this file may call `room.localParticipant.performRpc()`.
  /// - Coalesces concurrent identical calls (same method + payload) to prevent
  ///   the LiveKit "Bad state: Future already completed" crash.
  /// - Connection-safe: returns a descriptive error string when not connected;
  ///   never throws to callers.
  /// - The agent startup retry loop ([configureVasListeningAgent]) lives here.
  AgentRpcClientProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'agentRpcClientProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$agentRpcClientHash();

  @$internal
  @override
  AgentRpcClient create() => AgentRpcClient();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$agentRpcClientHash() => r'3d968a0d7e5750fd7573019b928cf2fd3a436400';

/// Single source of truth for all LiveKit `performRpc()` calls.
///
/// **Rules:**
/// - Only this file may call `room.localParticipant.performRpc()`.
/// - Coalesces concurrent identical calls (same method + payload) to prevent
///   the LiveKit "Bad state: Future already completed" crash.
/// - Connection-safe: returns a descriptive error string when not connected;
///   never throws to callers.
/// - The agent startup retry loop ([configureVasListeningAgent]) lives here.

abstract class _$AgentRpcClient extends $Notifier<void> {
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
