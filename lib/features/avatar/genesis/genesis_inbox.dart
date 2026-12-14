import 'dart:convert';

import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/notifications/services/notification_inbox_id.dart';
import 'package:noa/models/api/user_profile_detail.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/models/records/notification_variant.dart';

/// Backend requires [user_response] for step 5. Story steps may omit it.
bool genesisInteractAllowsOmittedUserResponse(int onboardingStep) {
  return onboardingStep < GenesisV3Steps.nameStep;
}

/// First non-empty name-prompt string: staged FCM, then inbox, then profile.
String? firstNonEmptyGenesisNameScenario({
  String? stagedFcm,
  String? inbox,
  String? profile,
}) {
  for (final raw in <String?>[stagedFcm, inbox, profile]) {
    final trimmed = raw?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      return trimmed;
    }
  }
  return null;
}

/// Name-step farewell is on screen (system copy, no scenario). Do not re-enter hatch.
bool chatShowsGenesisNameFarewell({
  required int v3CurrentStep,
  required String? v3Scenario,
  required String? v3SystemResponse,
}) {
  if (v3CurrentStep < GenesisV3Steps.nameStep) {
    return false;
  }
  final farewell = v3SystemResponse?.trim() ?? '';
  if (farewell.isEmpty) {
    return false;
  }
  final scenario = v3Scenario?.trim() ?? '';
  return scenario.isEmpty;
}

/// False once hatch/naming owns the journey — do not POST story interact (step 1).
///
/// A leftover hatch FCM payload must not skip Q1–Q4 for accounts that are
/// still answering or not started.
bool genesisAllowsStoryInteract({
  required GenesisV3State chatState,
  required String? profileStateString,
  required bool awaitingNaming,
  required bool namingComplete,
}) {
  if (namingComplete) {
    return false;
  }
  if (awaitingNaming) {
    return false;
  }
  if (chatState == GenesisV3State.readyToHatch ||
      chatState == GenesisV3State.hatched) {
    return false;
  }
  final profileState = GenesisV3State.fromString(profileStateString);
  if (profileState == GenesisV3State.readyToHatch ||
      profileState == GenesisV3State.hatched) {
    return false;
  }
  return true;
}

/// Backend hatched the avatar but step 5 (name) is not finished.
bool profileAwaitingGenesisNaming(UserProfileDetail? profile) {
  if (profile == null) {
    return false;
  }
  if (profileGenesisNamingComplete(profile)) {
    return false;
  }
  return profile.resolvedGenesisStateString == 'hatched';
}

/// Step 5 naming done: backend `hatched` and the name step recorded.
///
/// Neither [UserProfileDetail.isGenesisCompleted] nor
/// [UserProfileDetail.avatarName] proves it — noaapi sends
/// `isGenesisCompleted = onboarding_step >= 4` (true at `ready_to_hatch`) and
/// `avatarName` falls back to the account name before the avatar is named.
bool profileGenesisNamingComplete(UserProfileDetail? profile) {
  if (profile == null) {
    return false;
  }
  if (profile.resolvedGenesisStateString != 'hatched') {
    return false;
  }
  return profile.resolvedGenesisOnboardingStep >= GenesisV3Steps.nameStep;
}

/// Cached chrome already has a named portrait — returning user, not first hatch.
bool cachedPortraitLooksNamedHatched({
  required String? avatarUrl,
  required String? avatarName,
  required bool isUserOnboarded,
}) {
  if (!isUserOnboarded) {
    return false;
  }
  final url = avatarUrl?.trim() ?? '';
  final name = avatarName?.trim() ?? '';
  return url.isNotEmpty && name.isNotEmpty;
}

/// Whether hatched avatar bytes should appear on the home layer (embryo until
/// avatar-ready notification opens meet → blast → name).
bool shouldExposeHatchedAvatarBytes({
  required UserProfileDetail? profile,
  required bool showingQuestionnaire,
  required bool genesisHatchRevealPending,
  required String? genesisHatchMeetPrompt,
  required int v3CurrentStep,
  required bool hatchingInProgress,
  GenesisV3State? chatGenesisState,
  bool namePromptReady = true,
  bool namePromptLoadFailed = false,
  bool hatchRevealedThisSession = false,
}) {
  // Blast / reveal only — pending wait keeps the embryo so blast can play.
  if (hatchingInProgress) {
    return true;
  }
  // The hatch already played this session: never go back to the embryo.
  // The name / meet prompt and a profile not yet reloaded as named used to
  // put the embryo back over the revealed avatar.
  if (hatchRevealedThisSession &&
      (chatGenesisState == GenesisV3State.hatched ||
          GenesisV3State.fromString(profile?.resolvedGenesisStateString) ==
              GenesisV3State.hatched)) {
    return true;
  }
  // Name step may show the portrait under the prompt — but not when load failed
  // or the scenario is still missing (looks like "already revealed").
  if (showingQuestionnaire &&
      genesisHatchMeetPrompt == null &&
      v3CurrentStep >= GenesisV3Steps.nameStep) {
    if (namePromptLoadFailed || !namePromptReady) {
      return false;
    }
    return true;
  }

  // First-hatch journey: keep embryo until the user starts the ceremony.
  if (showingQuestionnaire) {
    return false;
  }
  if (genesisHatchMeetPrompt != null) {
    return false;
  }

  final genesisState = GenesisV3State.fromString(
    profile?.resolvedGenesisStateString,
  );
  if (genesisState == GenesisV3State.readyToHatch) {
    return false;
  }
  if (profileAwaitingGenesisNaming(profile)) {
    return false;
  }

  // Chat overlay can flip to hatched before profile string catches up — keep
  // embryo until the user starts the hatch ceremony from the notification.
  if ((chatGenesisState == GenesisV3State.hatched ||
          genesisState == GenesisV3State.hatched) &&
      !profileGenesisNamingComplete(profile) &&
      !hatchingInProgress &&
      !genesisHatchRevealPending &&
      genesisHatchMeetPrompt == null) {
    return false;
  }

  // Returning named user on a later session.
  return profileGenesisNamingComplete(profile) &&
      (profile?.isUserOnboarded ?? false) &&
      genesisState == GenesisV3State.hatched;
}

/// Whether [payloadJson] is a genesis step prompt (not hatch-complete).
bool isGenesisStepInboxPayload(Map<String, dynamic> payload) {
  final type = payload['type'] as String?;
  if (type == GenesisFcmTypes.hatchCompleted ||
      type == GenesisFcmTypes.hatchFailed) {
    return false;
  }
  if (type == GenesisFcmTypes.stepComplete ||
      type == GenesisFcmTypes.readyToHatch) {
    return true;
  }
  if (payload['category'] == 'genesis') {
    return true;
  }
  return payload.containsKey('onboarding_step');
}

/// True when [notification] is an assistant/genesis step row (excludes hatch).
bool isGenesisStepInboxNotification(InboxNotification notification) {
  if (notification.category != NotificationCategory.assistant) {
    return false;
  }
  final variant = NotificationVariant.parse(notification);
  if (variant is GenesisHatchVariant) {
    return false;
  }
  final raw = notification.payload;
  if (raw == null || raw.trim().isEmpty) {
    return true;
  }
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      return false;
    }
    return isGenesisStepInboxPayload(decoded.cast<String, dynamic>());
  } catch (_) {
    return false;
  }
}

/// Staged inbox id string for the next [genesis/interact] POST body.
String? stagedInboxRawForGenesisPost({
  required int onboardingStep,
  required int nameStep,
  String? stepStagedId,
  String? hatchPendingId,
}) {
  if (onboardingStep >= nameStep) {
    return hatchPendingId;
  }
  return stepStagedId;
}

/// True for any genesis-related inbox row (step prompt or hatch-complete).
bool isGenesisRelatedInboxNotification(InboxNotification notification) {
  if (notification.category != NotificationCategory.assistant) {
    return false;
  }
  final variant = NotificationVariant.parse(notification);
  if (variant is GenesisHatchVariant) {
    return true;
  }
  return isGenesisStepInboxNotification(notification);
}

/// Step inbox id to keep staged after interact; null clears stale staging.
String? nextGenesisStepInboxStagedId({
  required String? consumedOnPost,
  required String? fromFcmResponse,
}) {
  return nextInboxStagedAfterPost(
    postedId: consumedOnPost,
    fromFcm: fromFcmResponse,
  );
}
