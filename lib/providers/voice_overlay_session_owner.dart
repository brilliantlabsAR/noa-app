import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/voice/voice_session_owner.dart';

/// Who should hold the shared on-device bubble TTS + form-fill STT session.
///
/// **Priority:** encounter HUD → Genesis questionnaire → evolution Q&A →
/// NPC talk → running simple program → none. The challenge wizard
/// holds no voice session.
///
/// Uses [activeOverlayKindProvider] — same source as [appOverlayManagerProvider].
final voiceOverlaySessionOwnerProvider = Provider<VoiceSessionOwner>((ref) {
  return switch (ref.watch(activeOverlayKindProvider)) {
    ActiveOverlayKind.genesis => VoiceSessionOwner.genesis,
    ActiveOverlayKind.encounter => VoiceSessionOwner.encounter,
    ActiveOverlayKind.wizard => VoiceSessionOwner.none,
    ActiveOverlayKind.evolution => VoiceSessionOwner.evolution,
    ActiveOverlayKind.npcTalk => VoiceSessionOwner.npcTalk,
    ActiveOverlayKind.program => VoiceSessionOwner.miniApp,
    ActiveOverlayKind.none => VoiceSessionOwner.none,
  };
});
