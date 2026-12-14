import 'package:noa/core/constants/onboarding_constants.dart';
import 'package:noa/features/onboarding/models/tutorial_flow_models.dart';
import 'package:noa/features/onboarding/persistence/onboarding_progress_record.dart';
import 'package:noa/models/api/user_profile_detail.dart';

/// Parses `userOnboardingStep` from profile (`1`..[kMaxUserOnboardingApiStep] or legacy `start`).
int parseOnboardingApiStep(String raw) {
  final parsed = int.tryParse(raw.trim());
  if (parsed != null) {
    return normalizeOnboardingApiStep(parsed);
  }
  if (raw == 'start' || raw.isEmpty) {
    return 1;
  }
  return 1;
}

/// Maps legacy server values into the 10-step contract.
int normalizeOnboardingApiStep(int apiStep) {
  if (apiStep >= 13) {
    return kGenesisApiStep;
  }
  if (apiStep == 12) {
    return kConnectionClusterApiStep;
  }
  if (apiStep == 11) {
    return kGenesisApiStep;
  }
  return apiStep.clamp(1, kMaxUserOnboardingApiStep);
}

/// Connect + optional VAS model download share API step 9 (UI stays sequential).
/// Server advances to [kGenesisApiStep] when non-VAS finishes [connected], or when
/// VAS finishes [modelDownload]. The client may still run local-only Halo or
/// product-tour coaching after that server milestone.
const int kConnectionClusterApiStep = 9;

const int kGenesisApiStep = 10;

const Set<NoaTutorialStep> kConnectionClusterSteps = {
  NoaTutorialStep.connectInApp,
  NoaTutorialStep.scanConnect,
  NoaTutorialStep.connectionCheck,
  NoaTutorialStep.connected,
  NoaTutorialStep.modelDownload,
  NoaTutorialStep.haloSpeakerEnroll,
  NoaTutorialStep.haloCloseSettings,
};

/// API step → coarse legacy UI step when only the server profile is available.
///
/// New-user UX is orchestrated client-side from consent/genesis/halo state, so
/// incomplete server onboarding progress no longer auto-activates tutorial UI.
/// Local MMKV still preserves any in-progress client step for resume, including
/// the post-Genesis Halo coach that happens after API step 10.
const Map<int, NoaTutorialStep> kApiStepToTutorialStep = {
  1: NoaTutorialStep.coachMark,
  2: NoaTutorialStep.welcome,
  3: NoaTutorialStep.permissions,
  4: NoaTutorialStep.chargeHalo,
  5: NoaTutorialStep.powerCheck,
  6: NoaTutorialStep.pairMode,
  7: NoaTutorialStep.pairBlinkCheck,
  8: NoaTutorialStep.putOnHalo,
  9: NoaTutorialStep.connectInApp,
  10: NoaTutorialStep.genesis,
};

/// UI step → API step when PATCHing (cluster sub-steps stay on 9 until milestone).
const Map<NoaTutorialStep, int> kTutorialStepToApiStep = {
  NoaTutorialStep.coachMark: 1,
  NoaTutorialStep.welcome: 2,
  NoaTutorialStep.permissions: 3,
  NoaTutorialStep.chargeHalo: 4,
  NoaTutorialStep.powerCheck: 5,
  NoaTutorialStep.pairMode: 6,
  NoaTutorialStep.pairBlinkCheck: 7,
  NoaTutorialStep.putOnHalo: 8,
  NoaTutorialStep.connectInApp: kConnectionClusterApiStep,
  NoaTutorialStep.scanConnect: kConnectionClusterApiStep,
  NoaTutorialStep.connectionCheck: kConnectionClusterApiStep,
  NoaTutorialStep.connected: kConnectionClusterApiStep,
  NoaTutorialStep.modelDownload: kConnectionClusterApiStep,
  NoaTutorialStep.haloSpeakerEnroll: kConnectionClusterApiStep,
  NoaTutorialStep.haloCloseSettings: kConnectionClusterApiStep,
  NoaTutorialStep.genesis: kGenesisApiStep,
};

bool isPreGenesisClusterStep(NoaTutorialStep? step) {
  if (step == null) {
    return false;
  }
  return kConnectionClusterSteps.contains(step);
}

/// Whether completing [completed] should PATCH onboarding progress.
///
/// Non-VAS: PATCH when [NoaTutorialStep.connected] completes.
/// VAS: PATCH when [NoaTutorialStep.modelDownload] completes.
bool shouldSyncTutorialStepToServer(
  NoaTutorialStep completed, {
  required bool requiresVas,
}) {
  if (isPreGenesisClusterStep(completed)) {
    if (!requiresVas && completed == NoaTutorialStep.connected) {
      return true;
    }
    if (requiresVas && completed == NoaTutorialStep.modelDownload) {
      return true;
    }
    return false;
  }
  return true;
}

int tutorialStepOrderIndex(NoaTutorialStep? step) {
  if (step == null) {
    return -1;
  }
  return kTutorialStepOrder.indexOf(step);
}

int apiStepForCurrentTutorialStep(NoaTutorialStep step) {
  return kTutorialStepToApiStep[step] ?? 1;
}

/// PATCH value after [completed] — next step the user should resume on.
int onboardingApiStepAfterCompleting(
  NoaTutorialStep completed, {
  required bool requiresVas,
}) {
  if (!requiresVas && completed == NoaTutorialStep.connected) {
    return kGenesisApiStep;
  }
  if (requiresVas && completed == NoaTutorialStep.modelDownload) {
    return kGenesisApiStep;
  }

  final idx = kTutorialStepOrder.indexOf(completed);
  if (idx < 0 || idx >= kTutorialStepOrder.length - 1) {
    return kMaxUserOnboardingApiStep;
  }
  final next = kTutorialStepOrder[idx + 1];
  final mapped = kTutorialStepToApiStep[next];
  if (mapped == null) {
    // Genesis and the post-genesis Halo coach steps that follow it have no
    // API mapping — server onboarding progress is already at its milestone.
    return kMaxUserOnboardingApiStep;
  }
  return mapped;
}

/// Builds tutorial UI state from profile (`GET /api/users/me/`).
NoaTutorialState? tutorialStateFromProfile(
  UserProfileDetail profile, {
  required bool hydrated,
  required bool phase2ModelsEverReady,
}) {
  if (profile.isUserOnboarded) {
    return NoaTutorialState(
      hydrated: hydrated,
      isActive: false,
      completedSteps: {NoaTutorialStep.genesis},
      phase2ModelsEverReady: phase2ModelsEverReady,
    );
  }
  return NoaTutorialState(
    hydrated: hydrated,
    isActive: false,
    completedSteps: const {},
    phase2ModelsEverReady: phase2ModelsEverReady,
  );
}

/// Device-local slice → tutorial state (fine-grained step index).
NoaTutorialState? tutorialStateFromLocalSlice(
  NoaTutorialPersistSlice slice, {
  required bool hydrated,
  required bool phase2ModelsEverReady,
}) {
  if (!slice.isActive &&
      slice.currentStepIndex == null &&
      slice.completedStepIndices.isEmpty) {
    return null;
  }

  final completed = <NoaTutorialStep>{};
  for (final i in slice.completedStepIndices) {
    final migrated = migrateLegacyTutorialStepIndex(i) ?? i;
    if (migrated >= 0 && migrated < NoaTutorialStep.values.length) {
      completed.add(NoaTutorialStep.values[migrated]);
    }
  }

  NoaTutorialStep? step;
  final idx =
      migrateLegacyTutorialStepIndex(slice.currentStepIndex) ??
      slice.currentStepIndex;
  if (idx != null && idx >= 0 && idx < NoaTutorialStep.values.length) {
    step = NoaTutorialStep.values[idx];
  }

  if (step == null && completed.contains(NoaTutorialStep.genesis)) {
    return NoaTutorialState(
      hydrated: hydrated,
      isActive: false,
      completedSteps: completed,
      phase2ModelsEverReady: phase2ModelsEverReady,
    );
  }

  if (step == null) {
    return null;
  }

  return NoaTutorialState(
    currentStep: step,
    completedSteps: completed,
    isActive: slice.isActive,
    typingComplete: false,
    hydrated: hydrated,
    phase2ModelsEverReady: slice.phase2ModelsEverReady,
    haloConnectFailCount: slice.haloConnectFailCount,
  );
}

/// Prefer the furthest step between server profile and local MMKV (reload / re-login).
NoaTutorialState mergeTutorialResumeState({
  required NoaTutorialState? fromServer,
  required NoaTutorialState? fromLocal,
  required bool hydrated,
  required bool phase2ModelsEverReady,
  bool serverUserOnboarded = false,
}) {
  if (serverUserOnboarded && fromServer != null) {
    return fromServer.copyWith(hydrated: hydrated);
  }
  if (fromServer?.isFullyDone == true) {
    return fromServer!.copyWith(hydrated: hydrated);
  }
  if (fromLocal?.isFullyDone == true) {
    return fromLocal!.copyWith(hydrated: hydrated);
  }

  if (fromServer == null && fromLocal == null) {
    return NoaTutorialState(
      hydrated: hydrated,
      phase2ModelsEverReady: phase2ModelsEverReady,
    );
  }
  if (fromServer == null) {
    return fromLocal!.copyWith(
      hydrated: hydrated,
      isActive: !fromLocal.isFullyDone,
      phase2ModelsEverReady:
          phase2ModelsEverReady || fromLocal.phase2ModelsEverReady,
    );
  }
  if (fromLocal == null) {
    return fromServer.copyWith(
      hydrated: hydrated,
      isActive: fromServer.currentStep != null && !fromServer.isFullyDone,
      phase2ModelsEverReady:
          phase2ModelsEverReady || fromServer.phase2ModelsEverReady,
    );
  }

  final serverIdx = tutorialStepOrderIndex(fromServer.currentStep);
  final localIdx = tutorialStepOrderIndex(fromLocal.currentStep);
  final serverInCluster = isPreGenesisClusterStep(fromServer.currentStep);
  final localInCluster = isPreGenesisClusterStep(fromLocal.currentStep);
  final useLocal =
      localIdx > serverIdx ||
      (localInCluster && serverInCluster && localIdx >= serverIdx);

  final current = useLocal ? fromLocal.currentStep : fromServer.currentStep;
  final completed = {...fromServer.completedSteps, ...fromLocal.completedSteps};
  final active =
      current != null && !completed.contains(NoaTutorialStep.genesis);

  return NoaTutorialState(
    currentStep: current,
    completedSteps: completed,
    isActive: active,
    typingComplete: false,
    hydrated: hydrated,
    phase2ModelsEverReady:
        fromServer.phase2ModelsEverReady || fromLocal.phase2ModelsEverReady,
    // Fail counter is device-local only — the server never reports it.
    haloConnectFailCount: fromLocal.haloConnectFailCountValue,
  );
}
