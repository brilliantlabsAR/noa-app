import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Phases of the hatching animation sequence:
/// 1. idle         – Normal display (embryo or avatar)
/// 2. waitingForAvatar – Questionnaire done, showing last embryo while fetching
/// 3. blasting     – hatch blast WebP is playing (Skia codec)
/// 4. revealingAvatar – blast fading out, avatar fading in
enum HatchingPhase { idle, waitingForAvatar, blasting, revealingAvatar }

extension HatchingPhaseX on HatchingPhase {
  bool get showsHatchedAvatarUnderBlast =>
      this == HatchingPhase.blasting || this == HatchingPhase.revealingAvatar;

  /// Keep the Flutter hero painted (blast WebP) even if the native self pin
  /// would otherwise hide [PersistentAvatarLayer].
  bool get locksHeroLayout =>
      this == HatchingPhase.waitingForAvatar ||
      this == HatchingPhase.blasting ||
      this == HatchingPhase.revealingAvatar;
}

/// The Flutter hero owns the self avatar for the whole hatch + naming
/// ceremony. The native self pin must stay off then, or both paint the
/// avatar at once (double image / avatar feet under the embryo).
bool heroOwnsSelfDuringHatch({
  required bool showingQuestionnaire,
  required bool genesisHatchRevealPending,
  required String? genesisHatchMeetPrompt,
  required HatchingPhase hatchingPhase,
}) {
  return showingQuestionnaire ||
      genesisHatchRevealPending ||
      genesisHatchMeetPrompt != null ||
      hatchingPhase.locksHeroLayout;
}

class HatchingStateController extends Notifier<HatchingPhase> {
  /// Whether the blast animation has already been shown this session.
  /// This survives widget remounts (tab swipes) to prevent re-triggering.
  bool blastAlreadyShown = false;

  @override
  HatchingPhase build() => HatchingPhase.idle;

  void startWaitingForAvatar() => state = HatchingPhase.waitingForAvatar;
  void startBlast() {
    blastAlreadyShown = true;
    state = HatchingPhase.blasting;
  }

  void startReveal() => state = HatchingPhase.revealingAvatar;
  void complete() => state = HatchingPhase.idle;
  void reset() {
    blastAlreadyShown = false;
    state = HatchingPhase.idle;
  }
}

final hatchingStateProvider =
    NotifierProvider<HatchingStateController, HatchingPhase>(
      HatchingStateController.new,
    );
