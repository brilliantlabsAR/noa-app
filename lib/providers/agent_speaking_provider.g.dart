// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'agent_speaking_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Provider that tracks whether the LiveKit agent is currently speaking.
///
/// Detection method:
/// 1. Attribute-based: Monitors 'lk.agent.state' (listening, thinking, speaking)
/// 2. PCM-based: Monitors audio data flow (for Halo/speaker mode where attributes might lag/fail)
///
/// [ConversationCoordinator] subscribes to this provider and owns all timer logic.
/// This notifier is a pure isSpeaking bool — no side-effects.

@ProviderFor(AgentSpeaking)
final agentSpeakingProvider = AgentSpeakingProvider._();

/// Provider that tracks whether the LiveKit agent is currently speaking.
///
/// Detection method:
/// 1. Attribute-based: Monitors 'lk.agent.state' (listening, thinking, speaking)
/// 2. PCM-based: Monitors audio data flow (for Halo/speaker mode where attributes might lag/fail)
///
/// [ConversationCoordinator] subscribes to this provider and owns all timer logic.
/// This notifier is a pure isSpeaking bool — no side-effects.
final class AgentSpeakingProvider
    extends $NotifierProvider<AgentSpeaking, bool> {
  /// Provider that tracks whether the LiveKit agent is currently speaking.
  ///
  /// Detection method:
  /// 1. Attribute-based: Monitors 'lk.agent.state' (listening, thinking, speaking)
  /// 2. PCM-based: Monitors audio data flow (for Halo/speaker mode where attributes might lag/fail)
  ///
  /// [ConversationCoordinator] subscribes to this provider and owns all timer logic.
  /// This notifier is a pure isSpeaking bool — no side-effects.
  AgentSpeakingProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'agentSpeakingProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$agentSpeakingHash();

  @$internal
  @override
  AgentSpeaking create() => AgentSpeaking();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$agentSpeakingHash() => r'a595bc4938257708e9a9b053e48672361b7cd1f5';

/// Provider that tracks whether the LiveKit agent is currently speaking.
///
/// Detection method:
/// 1. Attribute-based: Monitors 'lk.agent.state' (listening, thinking, speaking)
/// 2. PCM-based: Monitors audio data flow (for Halo/speaker mode where attributes might lag/fail)
///
/// [ConversationCoordinator] subscribes to this provider and owns all timer logic.
/// This notifier is a pure isSpeaking bool — no side-effects.

abstract class _$AgentSpeaking extends $Notifier<bool> {
  bool build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<bool, bool>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<bool, bool>,
              bool,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
