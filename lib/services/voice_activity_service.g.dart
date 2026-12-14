// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'voice_activity_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// On-device VAD + Wake Word service integrated into the LiveKit session.
///
/// While agent audio is playing and real-time interruption (barge-in) is
/// disabled, or while inference is suspended for on-device TTS, mic chunks
/// still update STT / [_recentAudio] but Silero VAD and wake-word are not run
/// ([_shouldSkipVadWwInfer]) to save NPU time and heat.
///
/// Wake-word infer runs only after VAD opens the gate ([_speechOnsetConfirmed]
/// in listening, or barge-in during agent speech). The WW buffer is not fed before
/// that gate opens. Standby wake uses the same path once LC3 decode resumes:
/// LC3 → decode → [_ingestMicPcm] → VAD → (on speech) → WW.
///
/// ### State machine
/// ```
/// [listening]    → VAD onset + wake word → [conversing]
///                  (calls toggleConversing: capturing → conversing)
///
/// [conversing]   → VAD runs only during ConversationPhase.postResponse
///                  (ConversationCoordinator owns all silence timers)
///
/// [conversing]   → coordinator timedOut → [listening]
///                  (calls toggleConversing: conversing → capturing)
/// ```

@ProviderFor(VoiceActivityService)
final voiceActivityServiceProvider = VoiceActivityServiceProvider._();

/// On-device VAD + Wake Word service integrated into the LiveKit session.
///
/// While agent audio is playing and real-time interruption (barge-in) is
/// disabled, or while inference is suspended for on-device TTS, mic chunks
/// still update STT / [_recentAudio] but Silero VAD and wake-word are not run
/// ([_shouldSkipVadWwInfer]) to save NPU time and heat.
///
/// Wake-word infer runs only after VAD opens the gate ([_speechOnsetConfirmed]
/// in listening, or barge-in during agent speech). The WW buffer is not fed before
/// that gate opens. Standby wake uses the same path once LC3 decode resumes:
/// LC3 → decode → [_ingestMicPcm] → VAD → (on speech) → WW.
///
/// ### State machine
/// ```
/// [listening]    → VAD onset + wake word → [conversing]
///                  (calls toggleConversing: capturing → conversing)
///
/// [conversing]   → VAD runs only during ConversationPhase.postResponse
///                  (ConversationCoordinator owns all silence timers)
///
/// [conversing]   → coordinator timedOut → [listening]
///                  (calls toggleConversing: conversing → capturing)
/// ```
final class VoiceActivityServiceProvider
    extends $NotifierProvider<VoiceActivityService, VoiceActivityState> {
  /// On-device VAD + Wake Word service integrated into the LiveKit session.
  ///
  /// While agent audio is playing and real-time interruption (barge-in) is
  /// disabled, or while inference is suspended for on-device TTS, mic chunks
  /// still update STT / [_recentAudio] but Silero VAD and wake-word are not run
  /// ([_shouldSkipVadWwInfer]) to save NPU time and heat.
  ///
  /// Wake-word infer runs only after VAD opens the gate ([_speechOnsetConfirmed]
  /// in listening, or barge-in during agent speech). The WW buffer is not fed before
  /// that gate opens. Standby wake uses the same path once LC3 decode resumes:
  /// LC3 → decode → [_ingestMicPcm] → VAD → (on speech) → WW.
  ///
  /// ### State machine
  /// ```
  /// [listening]    → VAD onset + wake word → [conversing]
  ///                  (calls toggleConversing: capturing → conversing)
  ///
  /// [conversing]   → VAD runs only during ConversationPhase.postResponse
  ///                  (ConversationCoordinator owns all silence timers)
  ///
  /// [conversing]   → coordinator timedOut → [listening]
  ///                  (calls toggleConversing: conversing → capturing)
  /// ```
  VoiceActivityServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'voiceActivityServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$voiceActivityServiceHash();

  @$internal
  @override
  VoiceActivityService create() => VoiceActivityService();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(VoiceActivityState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<VoiceActivityState>(value),
    );
  }
}

String _$voiceActivityServiceHash() =>
    r'78b9df07b55da71b0cfb845b28c4ebc2bebbac32';

/// On-device VAD + Wake Word service integrated into the LiveKit session.
///
/// While agent audio is playing and real-time interruption (barge-in) is
/// disabled, or while inference is suspended for on-device TTS, mic chunks
/// still update STT / [_recentAudio] but Silero VAD and wake-word are not run
/// ([_shouldSkipVadWwInfer]) to save NPU time and heat.
///
/// Wake-word infer runs only after VAD opens the gate ([_speechOnsetConfirmed]
/// in listening, or barge-in during agent speech). The WW buffer is not fed before
/// that gate opens. Standby wake uses the same path once LC3 decode resumes:
/// LC3 → decode → [_ingestMicPcm] → VAD → (on speech) → WW.
///
/// ### State machine
/// ```
/// [listening]    → VAD onset + wake word → [conversing]
///                  (calls toggleConversing: capturing → conversing)
///
/// [conversing]   → VAD runs only during ConversationPhase.postResponse
///                  (ConversationCoordinator owns all silence timers)
///
/// [conversing]   → coordinator timedOut → [listening]
///                  (calls toggleConversing: conversing → capturing)
/// ```

abstract class _$VoiceActivityService extends $Notifier<VoiceActivityState> {
  VoiceActivityState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<VoiceActivityState, VoiceActivityState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<VoiceActivityState, VoiceActivityState>,
              VoiceActivityState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
