import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/providers/voice_overlay_session_owner.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/voice/voice_interaction_coordinator.dart';
import 'package:noa/services/voice/voice_session_owner.dart';
import 'package:noa/services/voice_activity_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'voice_policy.g.dart';

/// Read-only snapshot of **local voice policy inputs** for UI guards and debug.
///
/// Built with narrow [Ref.watch] subscriptions so unrelated model-registry
/// updates do not invalidate listeners that only care about voice policy.
@immutable
class VoicePolicy {
  const VoicePolicy({
    required this.overlaySessionOwner,
    required this.coordinatorOwner,
    required this.coordinatorEpoch,
    required this.conversationPhase,
    required this.vasPhase,
    required this.roomStatus,
  });

  /// Derived owner from HUD / Genesis / mini-app (same as
  /// [voiceOverlaySessionOwnerProvider]).
  final VoiceSessionOwner overlaySessionOwner;

  /// Owner held by [VoiceInteractionCoordinator] (may lag [overlaySessionOwner]
  /// by one frame until [syncToDesiredOwner] runs).
  final VoiceSessionOwner coordinatorOwner;

  final int coordinatorEpoch;
  final ConversationPhase conversationPhase;
  final VoiceActivityPhase vasPhase;
  final RoomConnectionStatus roomStatus;

  /// True when encounter, genesis, evolution or an NPC talking should
  /// preempt mini-app bubble TTS.
  bool get encounterOrGenesisOwnsOverlay =>
      overlaySessionOwner == VoiceSessionOwner.encounter ||
      overlaySessionOwner == VoiceSessionOwner.genesis ||
      overlaySessionOwner == VoiceSessionOwner.evolution ||
      overlaySessionOwner == VoiceSessionOwner.npcTalk;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VoicePolicy &&
          other.overlaySessionOwner == overlaySessionOwner &&
          other.coordinatorOwner == coordinatorOwner &&
          other.coordinatorEpoch == coordinatorEpoch &&
          other.conversationPhase == conversationPhase &&
          other.vasPhase == vasPhase &&
          other.roomStatus == roomStatus;

  @override
  int get hashCode => Object.hash(
    overlaySessionOwner,
    coordinatorOwner,
    coordinatorEpoch,
    conversationPhase,
    vasPhase,
    roomStatus,
  );
}

/// Single long-lived provider aggregating local voice policy inputs.
@Riverpod(keepAlive: true)
VoicePolicy voicePolicy(Ref ref) {
  final overlaySessionOwner = ref.watch(voiceOverlaySessionOwnerProvider);
  final coordinator = ref.watch(
    voiceInteractionCoordinatorProvider.select((s) => (s.owner, s.epoch)),
  );
  final conversationPhase = ref.watch(conversationCoordinatorProvider);
  final vasPhase = ref.watch(
    voiceActivityServiceProvider.select((s) => s.phase),
  );
  final roomStatus = ref.watch(
    liveKitControllerProvider.select((s) => s.roomStatus),
  );

  return VoicePolicy(
    overlaySessionOwner: overlaySessionOwner,
    coordinatorOwner: coordinator.$1,
    coordinatorEpoch: coordinator.$2,
    conversationPhase: conversationPhase,
    vasPhase: vasPhase,
    roomStatus: roomStatus,
  );
}
