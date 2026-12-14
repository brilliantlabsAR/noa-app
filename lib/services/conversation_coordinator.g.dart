// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'conversation_coordinator.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Central coordinator for all post-wake-word audio lifecycle events.
///
/// Owns all three timers (no-speech guard, silence, fallback) and exposes a
/// single [ConversationPhase] state that [VoiceActivityService] and
/// [MicMutingService] react to via `ref.listen`.
///
/// Nothing outside this class manages conversation timers.

@ProviderFor(ConversationCoordinator)
final conversationCoordinatorProvider = ConversationCoordinatorProvider._();

/// Central coordinator for all post-wake-word audio lifecycle events.
///
/// Owns all three timers (no-speech guard, silence, fallback) and exposes a
/// single [ConversationPhase] state that [VoiceActivityService] and
/// [MicMutingService] react to via `ref.listen`.
///
/// Nothing outside this class manages conversation timers.
final class ConversationCoordinatorProvider
    extends $NotifierProvider<ConversationCoordinator, ConversationPhase> {
  /// Central coordinator for all post-wake-word audio lifecycle events.
  ///
  /// Owns all three timers (no-speech guard, silence, fallback) and exposes a
  /// single [ConversationPhase] state that [VoiceActivityService] and
  /// [MicMutingService] react to via `ref.listen`.
  ///
  /// Nothing outside this class manages conversation timers.
  ConversationCoordinatorProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'conversationCoordinatorProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$conversationCoordinatorHash();

  @$internal
  @override
  ConversationCoordinator create() => ConversationCoordinator();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ConversationPhase value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ConversationPhase>(value),
    );
  }
}

String _$conversationCoordinatorHash() =>
    r'7279d5dd708d7753784b962968d4258fe75f4a01';

/// Central coordinator for all post-wake-word audio lifecycle events.
///
/// Owns all three timers (no-speech guard, silence, fallback) and exposes a
/// single [ConversationPhase] state that [VoiceActivityService] and
/// [MicMutingService] react to via `ref.listen`.
///
/// Nothing outside this class manages conversation timers.

abstract class _$ConversationCoordinator extends $Notifier<ConversationPhase> {
  ConversationPhase build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<ConversationPhase, ConversationPhase>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ConversationPhase, ConversationPhase>,
              ConversationPhase,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
