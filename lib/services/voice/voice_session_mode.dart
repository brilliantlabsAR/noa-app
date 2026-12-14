import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/storage/realtime_api_key_store.dart';
import 'package:noa/core/utils/realtime_voice_provider_key_format.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/providers/quota_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'voice_session_mode.g.dart';

/// The NOA voice pipeline mode, resolved **once per session** at LiveKit join
/// (or BLE re-bind) and stored on [LiveKitState.voiceSessionMode].
///
/// Replaces scattered `isHybrid` / `isFull` / `usesCloudAgentSpeech` runtime
/// branches with a single source of truth:
///
/// | Mode             | Listening (VAD+WW) | Speech (STT/TTS) |
/// | ---------------- | ------------------ | ---------------- |
/// | [hybridListening]| on-device          | cloud agent      |
/// | [fullOnDevice]   | on-device          | Whisper + TTS    |
///
/// Every session runs the local listening pipeline — there is no cloud-only
/// mode. A device without a voice path (Frame) never starts a voice session
/// (`LiveKitController.startVoiceSession`, docs/VOICE_MODES.md).
///
/// Naming: `VoiceSessionMode` (NOA pipeline) vs `VoiceSessionOwner`
/// (overlay preemption: genesis / encounter / miniApp) — unrelated concepts.
enum VoiceSessionMode {
  /// On-device VAD + wake word; STT/TTS via the cloud agent (LiveKit).
  hybridListening,

  /// Full on-device pipeline: VAD + wake word + Whisper STT + on-device TTS.
  fullOnDevice;

  /// True when STT/TTS are handled by the cloud agent (hybrid).
  bool get usesCloudAgentSpeech => this != fullOnDevice;

  /// True when initial `set_output_mode` should be `text` (on-device TTS).
  bool get requiresTextAgentOutputMode => this == fullOnDevice;

  /// Resolves the session mode from [VasCapability] tiers.
  ///
  /// [realtimeAgent]: the user's own OpenAI / Gemini realtime key is saved,
  /// so the agent is a realtime model. It takes audio and answers in its own
  /// voice, so the session is always [hybridListening] (mic audio up on
  /// `user_audio`, the agent's audio played), never on-device Whisper /
  /// TTS, which would turn it into a text model.
  ///
  /// Call once at session join ([LiveKitController] `_bindDeviceForSession` /
  /// `initializeGlassless`) — do NOT re-resolve per frame or per overlay exit;
  /// read [LiveKitState.voiceSessionMode] instead.
  static VoiceSessionMode resolve({bool realtimeAgent = false}) {
    if (realtimeAgent) {
      return VoiceSessionMode.hybridListening;
    }
    if (VasCapability.isOnDeviceSpeechSupported()) {
      return VoiceSessionMode.fullOnDevice;
    }
    return VoiceSessionMode.hybridListening;
  }
}

/// True when the saved BYOK key is a realtime voice key (OpenAI / Gemini):
/// the next session talks to a realtime agent. Reads the cached
/// [savedRealtimeVoiceKeyKindProvider] (warmed at startup and after a key
/// is saved or cleared); false while it is still loading.
bool byokRealtimeKeySaved(T Function<T>(ProviderListenable<T>) read) {
  final kind = read(savedRealtimeVoiceKeyKindProvider).value;
  return kind == RealtimeVoiceProviderKeyKind.openAi ||
      kind == RealtimeVoiceProviderKeyKind.gemini;
}

/// Whether a LiveKit token issued for [agentName] still fits the saved key:
/// a token names its agent when it is issued, so one issued before a BYOK
/// key was saved (or removed) would join the wrong agent. Unknown (empty)
/// agent names are kept.
bool liveKitAgentMatchesByokKey(
  String agentName, {
  required bool realtimeKeySaved,
}) {
  if (agentName.isEmpty) {
    return true;
  }
  return isByokStartupAgent(agentName) == realtimeKeySaved;
}

/// The resolved [VoiceSessionMode] of the current LiveKit session.
///
/// Dependents rebuild only when the mode itself changes (enum equality via
/// updateShouldNotify) — session join / device re-bind.
@Riverpod(keepAlive: true)
VoiceSessionMode voiceSessionMode(Ref ref) {
  return ref.watch(liveKitControllerProvider.select((s) => s.voiceSessionMode));
}
