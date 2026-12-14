import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/onboarding/providers/noa_tutorial_provider.dart';
import 'package:noa/features/onboarding/tutorial_choice_handlers.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';

/// Opens the settings overlay. Halo scan uses full height so the scan
/// spotlight is measured on the settled full sheet.
void openSettingsBelowNoaTutorialBubble(BuildContext context, WidgetRef ref) {
  ref.read(settingsOverlayOpenProvider.notifier).openWithTargetPx(2000);
}

/// Single entry point for tapping the tutorial bubble.
Future<void> handleNoaTutorialBubbleTap(
  BuildContext context,
  WidgetRef ref,
) async {
  final tutorialState = ref.read(noaTutorialProvider);
  if (!tutorialState.isActive || !tutorialState.typingComplete) {
    return;
  }

  if (tutorialState.hasChoices || tutorialState.isNegativeMode) {
    return;
  }

  final action = tutorialState.currentAction;
  if (action == null) {
    return;
  }

  final notifier = ref.read(noaTutorialProvider.notifier);

  switch (action) {
    case StepAction.tap:
      if (tutorialState.currentStep == NoaTutorialStep.haloCloseSettings) {
        // Teach the swipe down — do not skip close-Settings from the bubble.
        return;
      }
      if (tutorialState.currentStep == NoaTutorialStep.genesis) {
        ref.read(chatOverlayNotifierProvider.notifier).startOrResumeGenesis();
      }
      notifier.completeCurrentStep();
      return;

    case StepAction.auto:
      return;

    case StepAction.permissions:
      final ready = tutorialState.currentChoices
          .where((c) => c.kind == TutorialChoiceKind.advance)
          .firstOrNull;
      if (ready != null) {
        unawaited(handleTutorialChoice(context, ref, ready));
      }
      return;

    case StepAction.settings:
      openSettingsBelowNoaTutorialBubble(context, ref);
      notifier.completeCurrentStep();
      return;

    case StepAction.bleWait:
      openSettingsBelowNoaTutorialBubble(context, ref);
      return;

    case StepAction.modelWait:
      return;

    case StepAction.genesis:
      ref.read(chatOverlayNotifierProvider.notifier).startOrResumeGenesis();
      notifier.completeCurrentStep();
      return;

    case StepAction.coachMark:
      return;

    case StepAction.choices:
      return;
  }
}
