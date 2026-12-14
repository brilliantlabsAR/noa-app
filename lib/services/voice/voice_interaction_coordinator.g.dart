// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'voice_interaction_coordinator.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Invariants (owner / epoch):
/// 1. [epoch] increments on every successful [syncToDesiredOwner] transition to
///    a **new** non-none owner after [_preemptTeardown].
/// 2. Any async work that must not cross an owner change carries
///    `(VoiceSessionOwner expectedOwner, int expectedEpoch)` and must re-read
///    [_matches] before touching VAS / TTS.
/// 3. On owner switch: **preempt** order is always: stop local TTS (VAS only) →
///    [cancelFormInputListen]. LiveKit and VAD core loops stay in their services.
/// 4. [releaseAll] resets owner to none after the same preempt sequence.
///
/// Central coordinator for **ordering** on-device TTS and form-fill STT for
/// Genesis + encounter + mini-app program runs — without replacing
/// [TtsAudioService], [VoiceActivityService], or LiveKit overlay resume paths.
///
/// **Scope:** monotonic epoch + owner for preemption; `waitForTtsClear` +
/// `listenForFormInputWhenReady` for STT arming after TTS.

@ProviderFor(VoiceInteractionCoordinator)
final voiceInteractionCoordinatorProvider =
    VoiceInteractionCoordinatorProvider._();

/// Invariants (owner / epoch):
/// 1. [epoch] increments on every successful [syncToDesiredOwner] transition to
///    a **new** non-none owner after [_preemptTeardown].
/// 2. Any async work that must not cross an owner change carries
///    `(VoiceSessionOwner expectedOwner, int expectedEpoch)` and must re-read
///    [_matches] before touching VAS / TTS.
/// 3. On owner switch: **preempt** order is always: stop local TTS (VAS only) →
///    [cancelFormInputListen]. LiveKit and VAD core loops stay in their services.
/// 4. [releaseAll] resets owner to none after the same preempt sequence.
///
/// Central coordinator for **ordering** on-device TTS and form-fill STT for
/// Genesis + encounter + mini-app program runs — without replacing
/// [TtsAudioService], [VoiceActivityService], or LiveKit overlay resume paths.
///
/// **Scope:** monotonic epoch + owner for preemption; `waitForTtsClear` +
/// `listenForFormInputWhenReady` for STT arming after TTS.
final class VoiceInteractionCoordinatorProvider
    extends
        $NotifierProvider<VoiceInteractionCoordinator, VoiceInteractionState> {
  /// Invariants (owner / epoch):
  /// 1. [epoch] increments on every successful [syncToDesiredOwner] transition to
  ///    a **new** non-none owner after [_preemptTeardown].
  /// 2. Any async work that must not cross an owner change carries
  ///    `(VoiceSessionOwner expectedOwner, int expectedEpoch)` and must re-read
  ///    [_matches] before touching VAS / TTS.
  /// 3. On owner switch: **preempt** order is always: stop local TTS (VAS only) →
  ///    [cancelFormInputListen]. LiveKit and VAD core loops stay in their services.
  /// 4. [releaseAll] resets owner to none after the same preempt sequence.
  ///
  /// Central coordinator for **ordering** on-device TTS and form-fill STT for
  /// Genesis + encounter + mini-app program runs — without replacing
  /// [TtsAudioService], [VoiceActivityService], or LiveKit overlay resume paths.
  ///
  /// **Scope:** monotonic epoch + owner for preemption; `waitForTtsClear` +
  /// `listenForFormInputWhenReady` for STT arming after TTS.
  VoiceInteractionCoordinatorProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'voiceInteractionCoordinatorProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$voiceInteractionCoordinatorHash();

  @$internal
  @override
  VoiceInteractionCoordinator create() => VoiceInteractionCoordinator();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(VoiceInteractionState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<VoiceInteractionState>(value),
    );
  }
}

String _$voiceInteractionCoordinatorHash() =>
    r'2578f85dcf360540ce4f72b604c1940d22d5855f';

/// Invariants (owner / epoch):
/// 1. [epoch] increments on every successful [syncToDesiredOwner] transition to
///    a **new** non-none owner after [_preemptTeardown].
/// 2. Any async work that must not cross an owner change carries
///    `(VoiceSessionOwner expectedOwner, int expectedEpoch)` and must re-read
///    [_matches] before touching VAS / TTS.
/// 3. On owner switch: **preempt** order is always: stop local TTS (VAS only) →
///    [cancelFormInputListen]. LiveKit and VAD core loops stay in their services.
/// 4. [releaseAll] resets owner to none after the same preempt sequence.
///
/// Central coordinator for **ordering** on-device TTS and form-fill STT for
/// Genesis + encounter + mini-app program runs — without replacing
/// [TtsAudioService], [VoiceActivityService], or LiveKit overlay resume paths.
///
/// **Scope:** monotonic epoch + owner for preemption; `waitForTtsClear` +
/// `listenForFormInputWhenReady` for STT arming after TTS.

abstract class _$VoiceInteractionCoordinator
    extends $Notifier<VoiceInteractionState> {
  VoiceInteractionState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<VoiceInteractionState, VoiceInteractionState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<VoiceInteractionState, VoiceInteractionState>,
              VoiceInteractionState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
