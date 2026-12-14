import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

/// Shared Halo session status for iOS Live Activity + Android FGS notification.
///
/// Order matters: speaking → thinking → idle/listen labels → connected.
abstract final class HaloSessionUiStatus {
  HaloSessionUiStatus._();

  static const String connected = 'connected';
  static const String idle = 'idle';
  static const String sayHeyNoa = 'say_hey_noa';
  static const String listening = 'listening';
  static const String thinking = 'thinking';
  static const String speaking = 'speaking';
  static const String capturingMemory = 'capturing_memory';
  static const String standby = 'standby';
  static const String charging = 'charging';

  /// Halo linked, Noa session joining (Live Activity started on BLE link).
  static const String connecting = 'connecting';

  /// Halo linked, LiveKit dropped and a rejoin is under way.
  static const String reconnecting = 'reconnecting';

  /// BLE link lost — the Live Activity stays up for a short grace so a
  /// reconnect restores it without a (foreground-only) restart.
  static const String haloDisconnected = 'halo_disconnected';

  /// Resolve UI status from LiveKit / conversation / session mode / device states.
  ///
  /// Priority:
  /// - [haloDisconnected]: BLE link lost ([haloLinked] false)
  /// - [charging]: Halo is placed on charger or charging
  /// - [standby]: Halo is asleep / in standby mode
  /// - [capturingMemory]: Note taking / ambient memory capturing active
  /// - [speaking]: agent TTS / [agentSpeaking]
  /// - [thinking]: utterance sent, waiting on agent ([awaitingAgent] / typing)
  /// - [sayHeyNoa]: idle capturing when on-device WW exists
  /// - [listening]: user turn after WW
  /// - [connecting] / [reconnecting]: session joining / LiveKit dropped
  /// - [idle]: connected, waiting / untriggered
  static String resolve({
    required SessionPhase sessionPhase,
    required bool agentSpeaking,
    required ConversationPhase phase,
    required bool overlayTyping,
    required VoiceSessionMode voiceSessionMode,
    bool toolActivityActive = false,
    bool isStandby = false,
    bool isCharging = false,
    bool isNoteTakingActive = false,
    bool haloLinked = true,
  }) {
    if (!haloLinked) {
      return haloDisconnected;
    }
    if (isCharging) {
      return charging;
    }
    if (isStandby) {
      return standby;
    }
    if (isNoteTakingActive) {
      return capturingMemory;
    }
    if (agentSpeaking || phase == ConversationPhase.agentSpeaking) {
      return speaking;
    }
    // Open user turns (incl. mid-sentence pauses) stay listening — never
    // "Thinking" from a leftover tool_activity / typing mask.
    final userTurnOpen =
        phase == ConversationPhase.userSpeaking ||
        phase == ConversationPhase.awaitingUserSpeech;
    if (phase == ConversationPhase.awaitingAgent ||
        ((overlayTyping || toolActivityActive) && !userTurnOpen)) {
      return thinking;
    }
    if (sessionPhase == SessionPhase.capturing) {
      // Capturing always means the wake word is armed: waiting for "Hey Noa".
      return sayHeyNoa;
    }
    if (sessionPhase == SessionPhase.conversing) {
      return listening;
    }
    if (sessionPhase == SessionPhase.initializing ||
        sessionPhase == SessionPhase.joining) {
      return connecting;
    }
    if (sessionPhase == SessionPhase.disconnected) {
      return reconnecting;
    }
    return idle;
  }

  /// Android FGS notification body text.
  static String androidNotificationText(String status) {
    switch (status) {
      case charging:
        return 'Charging';
      case standby:
        return 'Standby';
      case capturingMemory:
        return 'Capturing for memory…';
      case speaking:
        return 'Noa is speaking';
      case thinking:
        return 'Thinking…';
      case listening:
        return 'Listening';
      case sayHeyNoa:
        return 'Say Hey Noa';
      case connecting:
        return 'Connecting…';
      case reconnecting:
        return 'Reconnecting…';
      case haloDisconnected:
        return 'Halo disconnected';
      case idle:
      case connected:
      default:
        return 'Tap to open Noa';
    }
  }
}
