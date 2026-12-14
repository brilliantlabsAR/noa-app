import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/avatar/embryo/hatching_state_provider.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/notifications/services/notification_handler.dart';
import 'package:noa/widgets/local_notification_overlay.dart';
import 'package:noa/features/onboarding/gates/onboarding_flow_gates.dart';
import 'package:noa/features/onboarding/models/first_run_guide_models.dart';
import 'package:noa/features/onboarding/providers/first_run_guide_provider.dart';
import 'package:noa/features/onboarding/providers/noa_tutorial_provider.dart';
import 'package:noa/features/onboarding/providers/post_tab_walkthrough_provider.dart';
import 'package:noa/features/avatar/genesis/genesis_inbox.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/models/records/notification_variant.dart';

/// Whether Avatar Ready should reload the name prompt instead of no-op.
///
/// Recover only for an explicit name-load error, or a stuck empty name step
/// that is not mid-load and not post-name farewell.
bool shouldRecoverGenesisNamingFromAvatarReady({
  required String? genesisSubmitError,
  required bool showingQuestionnaire,
  required int v3CurrentStep,
  required String? v3Scenario,
  bool pendingGenesisCheck = false,
  String? v3SystemResponse,
  bool nameFarewellPending = false,
}) {
  if (genesisSubmitError == InteractionConstants.genesisNamePromptLoadError) {
    return true;
  }
  // Do not clobber an in-flight load or farewell after a successful name submit.
  if (pendingGenesisCheck || nameFarewellPending) {
    return false;
  }
  final farewellOrSystem = v3SystemResponse?.trim() ?? '';
  if (farewellOrSystem.isNotEmpty) {
    return false;
  }
  return showingQuestionnaire &&
      v3CurrentStep >= GenesisV3Steps.nameStep &&
      (v3Scenario == null || v3Scenario.trim().isEmpty);
}

/// Keep chat expanded after inbox dispatch when hatch / naming owns the overlay.
///
/// Inbox handlers often collapse chat after dispatch; collapsing clears
/// [ChatOverlayData.showingQuestionnaire] and would cancel a just-started
/// Avatar Ready meet → blast → name ceremony.
bool shouldPreserveExpandedChatForGenesisCeremony({
  required bool showingQuestionnaire,
  required bool genesisHatchRevealPending,
  required GenesisV3State v3State,
  String? genesisHatchMeetPrompt,
}) {
  if (genesisHatchRevealPending) {
    return true;
  }
  final meet = genesisHatchMeetPrompt?.trim() ?? '';
  if (meet.isNotEmpty) {
    return true;
  }
  return showingQuestionnaire && v3State == GenesisV3State.hatched;
}

/// True mid-ceremony (wait / blast / reveal / active name prompt / farewell).
bool isGenesisHatchMidCeremony({
  required bool genesisHatchRevealPending,
  required HatchingPhase hatching,
  required bool showingQuestionnaire,
  required String? genesisSubmitError,
  required String? v3Scenario,
  bool pendingGenesisCheck = false,
  String? v3SystemResponse,
  bool nameFarewellPending = false,
}) {
  if (genesisHatchRevealPending || pendingGenesisCheck || nameFarewellPending) {
    return true;
  }
  if (hatching == HatchingPhase.waitingForAvatar ||
      hatching == HatchingPhase.blasting ||
      hatching == HatchingPhase.revealingAvatar) {
    return true;
  }
  if (genesisSubmitError == InteractionConstants.genesisNamePromptLoadError) {
    return false;
  }
  final system = v3SystemResponse?.trim() ?? '';
  if (showingQuestionnaire && system.isNotEmpty) {
    return true;
  }
  return showingQuestionnaire &&
      genesisSubmitError == null &&
      (v3Scenario?.trim().isNotEmpty ?? false);
}

/// Opens the name step after [GenesisHatchVariant] inbox / FCM tap.
class GenesisHatchNotificationHandler implements NotificationHandler {
  GenesisHatchNotificationHandler(this._ref);

  final Ref _ref;
  final _log = Logger('GenesisHatchNotificationHandler');

  @override
  bool canHandle(NotificationVariant variant) => variant is GenesisHatchVariant;

  @override
  Future<bool> handle(
    InboxNotification notification,
    NotificationVariant variant, {
    BuildContext? context,
  }) async {
    final v = variant as GenesisHatchVariant;
    try {
      final tutorial = _ref.read(noaTutorialProvider);
      final chat = _ref.read(chatOverlayNotifierProvider);
      final hatching = _ref.read(hatchingStateProvider);
      final notifier = _ref.read(chatOverlayNotifierProvider.notifier);

      // Already named: a late or replayed hatch push has nothing left to
      // start. Staging it would block the post-hatch tours.
      if (profileGenesisNamingComplete(_ref.read(profileProvider).value)) {
        _log.info('Hatch push ignored — avatar already named');
        return true;
      }

      // Stage immediately. After Halo setup, an explicit tap starts hatch.
      // If they never tap, the shell auto-starts when the page tour finishes.
      notifier.stageGenesisHatchPayload(
        meetSystemResponse: v.meetSystemResponse,
        nameScenario: v.nameScenario,
        inboxNotificationId: notification.id,
      );
      _log.info('Staged Genesis hatch payload from inbox');

      // Naming-error / empty name prompt is recoverable — reload, do not no-op.
      final nameFarewellPending = notifier.isNameFarewellPending;
      if (shouldRecoverGenesisNamingFromAvatarReady(
        genesisSubmitError: chat.genesisSubmitError,
        showingQuestionnaire: chat.showingQuestionnaire,
        v3CurrentStep: chat.v3CurrentStep,
        v3Scenario: chat.v3Scenario,
        pendingGenesisCheck: chat.pendingGenesisCheck,
        v3SystemResponse: chat.v3SystemResponse,
        nameFarewellPending: nameFarewellPending,
      )) {
        _log.info('Avatar Ready — recovering naming prompt load');
        await notifier.retryGenesisHatchNamePrompt();
        return true;
      }

      final midCeremony = isGenesisHatchMidCeremony(
        genesisHatchRevealPending: chat.genesisHatchRevealPending,
        hatching: hatching,
        showingQuestionnaire: chat.showingQuestionnaire,
        genesisSubmitError: chat.genesisSubmitError,
        v3Scenario: chat.v3Scenario,
        pendingGenesisCheck: chat.pendingGenesisCheck,
        v3SystemResponse: chat.v3SystemResponse,
        nameFarewellPending: nameFarewellPending,
      );
      if (midCeremony) {
        LocalNotification.showInfo(
          'Your avatar ceremony is already in progress.',
          duration: const Duration(seconds: 4),
        );
        return true;
      }

      final profile = _ref.read(profileProvider).value;
      final onboarded = profile?.isUserOnboarded == true;
      if (tutorial.isActive || !onboarded) {
        LocalNotification.showInfo(
          'Your avatar is ready! It hatches as soon as setup is done.',
          duration: const Duration(seconds: 5),
        );
        return true;
      }
      // The hatch push means the avatar is ready: drop the waiting lesson
      // (a voice note being recorded still finishes first).
      _ref
          .read(firstRunGuideProvider.notifier)
          .yieldToHatch(reason: 'hatch_notification');
      final guide = _ref.read(firstRunGuideProvider);
      if (!guide.step.allowsHatch) {
        // Only a voice note being recorded holds a ready avatar back on a
        // lesson; otherwise the guide has not started yet (setup finishing).
        final recordingNote =
            guide.step == FirstRunGuideStep.voiceNote && guide.noteActive;
        LocalNotification.showInfo(
          recordingNote
              ? 'Your avatar is ready! Save your voice note — it hatches '
                    'right after.'
              : 'Your avatar is ready! It hatches as soon as setup is done.',
          duration: const Duration(seconds: 5),
        );
        return true;
      }
      final walkthrough = _ref.read(postTabWalkthroughProvider);
      final settingsOpen = _ref.read(settingsOverlayOpenProvider);
      if (!OnboardingFlowGates.canOpenGenesisFromNotification(
        tutorial: tutorial,
        chat: chat,
        settingsOpen: settingsOpen,
        walkthrough: walkthrough,
      )) {
        LocalNotification.showInfo(
          OnboardingFlowGates.genesisNotificationBlockedMessage(
            tutorial: tutorial,
            settingsOpen: settingsOpen,
            chat: chat,
            walkthrough: walkthrough,
          ),
          duration: const Duration(seconds: 5),
        );
        return true;
      }
      await notifier.startQueuedGenesisHatchIfReady();
      return true;
    } catch (e) {
      _log.warning('Genesis hatch notification handle failed: $e');
      return false;
    }
  }
}
