import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/avatar/embryo/hatching_state_provider.dart';
import 'package:noa/features/avatar/genesis/genesis_inbox.dart';
import 'package:noa/features/avatar/providers/hatched_avatar_gate_profile.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/features/world/providers/map_self_pin_providers.dart';
import 'package:noa/features/world/providers/map_viewport_users_provider.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/providers/map_zoom_level_provider.dart';

/// Whether hatched avatar bytes / native portrait should replace the embryo.
final exposeHatchedAvatarBytesProvider = Provider<bool>((ref) {
  final profile = ref.watch(hatchedGateProfileProvider);
  final overlay = ref.watch(
    chatOverlayNotifierProvider.select(
      (s) => (
        showingQuestionnaire: s.showingQuestionnaire,
        genesisHatchRevealPending: s.genesisHatchRevealPending,
        genesisHatchMeetPrompt: s.genesisHatchMeetPrompt,
        v3CurrentStep: s.v3CurrentStep,
        v3Scenario: s.v3Scenario,
        genesisSubmitError: s.genesisSubmitError,
      ),
    ),
  );
  final hatchingInProgress = ref
      .watch(hatchingStateProvider)
      .showsHatchedAvatarUnderBlast;
  final scenario = overlay.v3Scenario?.trim() ?? '';
  return shouldExposeHatchedAvatarBytes(
    profile: profile,
    showingQuestionnaire: overlay.showingQuestionnaire,
    genesisHatchRevealPending: overlay.genesisHatchRevealPending,
    genesisHatchMeetPrompt: overlay.genesisHatchMeetPrompt,
    v3CurrentStep: overlay.v3CurrentStep,
    hatchingInProgress: hatchingInProgress,
    chatGenesisState: ref.watch(
      chatOverlayNotifierProvider.select((s) => s.v3State),
    ),
    namePromptReady: scenario.isNotEmpty,
    namePromptLoadFailed:
        overlay.genesisSubmitError ==
        InteractionConstants.genesisNamePromptLoadError,
    hatchRevealedThisSession: ref
        .read(hatchingStateProvider.notifier)
        .blastAlreadyShown,
  );
});

/// Whether the Flutter hero avatar box ([PersistentAvatarLayer]) is rendered.
///
/// Keep the embryo hero on screen until the hatch ceremony actually starts.
/// [heroOwnsSelfDuringHatch] from live state: the Flutter hero owns the self
/// avatar, so the map must not paint its native self pin (double avatar).
final heroOwnsSelfDuringHatchProvider = Provider<bool>((ref) {
  final overlay = ref.watch(
    chatOverlayNotifierProvider.select(
      (s) => (
        showingQuestionnaire: s.showingQuestionnaire,
        genesisHatchRevealPending: s.genesisHatchRevealPending,
        genesisHatchMeetPrompt: s.genesisHatchMeetPrompt,
      ),
    ),
  );
  return heroOwnsSelfDuringHatch(
    showingQuestionnaire: overlay.showingQuestionnaire,
    genesisHatchRevealPending: overlay.genesisHatchRevealPending,
    genesisHatchMeetPrompt: overlay.genesisHatchMeetPrompt,
    hatchingPhase: ref.watch(hatchingStateProvider),
  );
});

/// Returning named users keep the Flutter loader until the native self pin
/// takes over — never flash the embryo while `/users/me/` is still in flight.
final heroAvatarLayerVisibleProvider = Provider<bool>((ref) {
  final exposeHatched = ref.watch(exposeHatchedAvatarBytesProvider);

  // Same rule the map uses to leave its self pin out — one owner only.
  if (ref.watch(heroOwnsSelfDuringHatchProvider)) {
    return true;
  }

  // Challenge prompt: the challenged player owns the screen, not our avatar.
  if (ref.watch(challengeWizardProvider.select((w) => w.isActive))) {
    return false;
  }

  // Global uses the small native pin (including embryo). Never keep the 240px
  // Flutter hero over the world map.
  final zoom = ref.watch(mapZoomLevelNotifierProvider);
  if (zoom == MapZoomLevel.global) {
    return false;
  }

  if (!exposeHatched) {
    return true;
  }

  final nativeOwnsSelf =
      ref.watch(mapPinSelfOnMapProvider) ||
      ref.watch(globalSelfPinReadyProvider);
  return !nativeOwnsSelf;
});
