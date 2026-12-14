// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vision_language_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Pipeline B: on-device LFM2.5-VL captioning.
///
/// ### Voice gate contract
/// - **TTS wins instantly**: an in-flight caption is hard-cancelled the moment
///   the assistant starts speaking ([QlipSdk.cancelInferStream]).
/// - **STT holds Whisper**: while the user is speaking / STT is transcribing,
///   no caption starts (Whisper is never torn down for vision).
/// - **Whole conversation waits**: including [ConversationPhase.postResponse]
///   follow-ups. CLIP may still score each shot and enqueue scene changes.
/// - **VLM + Gemma run at capturing idle only**: [VoiceActivityPhase.listening]
///   and conversation [idle] / [timedOut] (Say Hey Noa). Same as the Gemma
///   pending-embed drain — never between turns.
/// - **Speech onset pauses captions, not Gemma**: talking to someone else only
///   starts wake-word scoring. Real voice intent (wake word, Halo button,
///   standby wake) stops both via [preemptForVoice].

@ProviderFor(VisionLanguageService)
final visionLanguageServiceProvider = VisionLanguageServiceProvider._();

/// Pipeline B: on-device LFM2.5-VL captioning.
///
/// ### Voice gate contract
/// - **TTS wins instantly**: an in-flight caption is hard-cancelled the moment
///   the assistant starts speaking ([QlipSdk.cancelInferStream]).
/// - **STT holds Whisper**: while the user is speaking / STT is transcribing,
///   no caption starts (Whisper is never torn down for vision).
/// - **Whole conversation waits**: including [ConversationPhase.postResponse]
///   follow-ups. CLIP may still score each shot and enqueue scene changes.
/// - **VLM + Gemma run at capturing idle only**: [VoiceActivityPhase.listening]
///   and conversation [idle] / [timedOut] (Say Hey Noa). Same as the Gemma
///   pending-embed drain — never between turns.
/// - **Speech onset pauses captions, not Gemma**: talking to someone else only
///   starts wake-word scoring. Real voice intent (wake word, Halo button,
///   standby wake) stops both via [preemptForVoice].
final class VisionLanguageServiceProvider
    extends $NotifierProvider<VisionLanguageService, VisionLanguageSnapshot> {
  /// Pipeline B: on-device LFM2.5-VL captioning.
  ///
  /// ### Voice gate contract
  /// - **TTS wins instantly**: an in-flight caption is hard-cancelled the moment
  ///   the assistant starts speaking ([QlipSdk.cancelInferStream]).
  /// - **STT holds Whisper**: while the user is speaking / STT is transcribing,
  ///   no caption starts (Whisper is never torn down for vision).
  /// - **Whole conversation waits**: including [ConversationPhase.postResponse]
  ///   follow-ups. CLIP may still score each shot and enqueue scene changes.
  /// - **VLM + Gemma run at capturing idle only**: [VoiceActivityPhase.listening]
  ///   and conversation [idle] / [timedOut] (Say Hey Noa). Same as the Gemma
  ///   pending-embed drain — never between turns.
  /// - **Speech onset pauses captions, not Gemma**: talking to someone else only
  ///   starts wake-word scoring. Real voice intent (wake word, Halo button,
  ///   standby wake) stops both via [preemptForVoice].
  VisionLanguageServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'visionLanguageServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$visionLanguageServiceHash();

  @$internal
  @override
  VisionLanguageService create() => VisionLanguageService();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(VisionLanguageSnapshot value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<VisionLanguageSnapshot>(value),
    );
  }
}

String _$visionLanguageServiceHash() =>
    r'392eb23c3341b393aa8d0a60d295ab3c5bf4377e';

/// Pipeline B: on-device LFM2.5-VL captioning.
///
/// ### Voice gate contract
/// - **TTS wins instantly**: an in-flight caption is hard-cancelled the moment
///   the assistant starts speaking ([QlipSdk.cancelInferStream]).
/// - **STT holds Whisper**: while the user is speaking / STT is transcribing,
///   no caption starts (Whisper is never torn down for vision).
/// - **Whole conversation waits**: including [ConversationPhase.postResponse]
///   follow-ups. CLIP may still score each shot and enqueue scene changes.
/// - **VLM + Gemma run at capturing idle only**: [VoiceActivityPhase.listening]
///   and conversation [idle] / [timedOut] (Say Hey Noa). Same as the Gemma
///   pending-embed drain — never between turns.
/// - **Speech onset pauses captions, not Gemma**: talking to someone else only
///   starts wake-word scoring. Real voice intent (wake word, Halo button,
///   standby wake) stops both via [preemptForVoice].

abstract class _$VisionLanguageService
    extends $Notifier<VisionLanguageSnapshot> {
  VisionLanguageSnapshot build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<VisionLanguageSnapshot, VisionLanguageSnapshot>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<VisionLanguageSnapshot, VisionLanguageSnapshot>,
              VisionLanguageSnapshot,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
