import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/avatar/models/avatar_event.dart';
import 'package:noa/features/avatar/name_prompt/name_prompt_rules.dart';
import 'package:noa/features/onboarding/gates/onboarding_flow_gates.dart';
import 'package:noa/features/onboarding/providers/first_run_guide_provider.dart';
import 'package:noa/features/onboarding/providers/location_gate_provider.dart';
import 'package:noa/features/onboarding/providers/noa_tutorial_provider.dart';
import 'package:noa/features/permissions/providers/permission_consent_provider.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';

/// "I need a name!" over the avatar while the player has no name and no setup
/// step is on screen. Nothing opens until the player taps it, so listening
/// for "Hey Noa" goes on.
final namePromptAvatarEventProvider = Provider<AvatarEvent?>((ref) {
  final needsName = ref.watch(
    profileProvider.select((p) => profileNeedsNewName(p.value)),
  );
  if (!needsName) {
    return null;
  }
  final setupOnScreen =
      !ref.watch(
        permissionConsentNotifierProvider.select(
          OnboardingFlowGates.consentAllowsProgress,
        ),
      ) ||
      ref.watch(noaTutorialProvider.select((t) => t.isActive)) ||
      ref.watch(locationGateProvider.select((g) => g.showsGateUi)) ||
      // First-run lessons use the same spot over the avatar.
      ref.watch(firstRunGuideProvider.select((g) => g.step.isHatchWaitLesson));
  if (setupOnScreen) {
    return null;
  }
  return const AvatarEvent(
    kind: AvatarEventKind.namePrompt,
    calloutLabel: InteractionConstants.namePromptCallout,
    title: InteractionConstants.namePromptEventTitle,
    subtitle: InteractionConstants.namePromptEventSubtitle,
    needsPlayer: true,
  );
});
