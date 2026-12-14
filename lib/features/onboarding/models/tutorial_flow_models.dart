import 'package:noa/core/constants/bluetooth_constants.dart';
import 'package:noa/core/constants/onboarding_constants.dart';

/// How to close Settings: swipe the sheet down, like every other sheet.
const kTutorialCloseSettingsHowTo =
    "Swipe Settings down to close them — tap Halo at the bottom anytime to "
    "open them again.";

/// Shown in Settings while the voice models still download after Start Voice
/// / connect: nothing else in the sheet says what to do next, so people
/// waited there, then tapped around.
const kTutorialDownloadCloseSettingsHint =
    "I'm downloading the models I need — this takes a few minutes. "
    "You can close Settings now: swipe them down. Keep exploring the map; "
    "I'll ask you to teach me your voice when the download is done.";

const kTutorialHaloReadyCloseSettingsMessage =
    "Halo is ready. $kTutorialCloseSettingsHowTo";

const kTutorialPhoneModeCloseSettingsMessage =
    "Phone mode is on. $kTutorialCloseSettingsHowTo";

/// Ordered tutorial progression (persisted by [NoaTutorialStep.index]).
enum NoaTutorialStep {
  coachMark,
  welcome,
  permissions,
  chargeHalo,
  powerCheck,
  pairMode,
  pairBlinkCheck,
  putOnHalo,
  connectInApp,
  scanConnect,
  connectionCheck,
  connected,
  modelDownload,
  genesis,
  haloPairMode,
  haloOpenSettings,
  haloSpeakerEnroll,
  haloCloseSettings,

  /// Phone-track: spotlight Start Voice Session inside Settings.
  phoneStartSession,
}

/// Bubble interaction mode for the current step.
enum StepAction {
  tap,

  /// Advances automatically after the bubble typewriter finishes.
  auto,
  permissions,
  settings,
  bleWait,
  modelWait,
  genesis,
  coachMark,
  choices,
}

/// UI overlay for recovery copy under the main step.
enum TutorialUiMode { main, negative }

/// Branch keyed by the parent step that failed.
enum TutorialBranchKind {
  permissionsDenied,
  powerCheckNo,
  pairBlinkNo,
  connectionNotFound,
  connectionPairingFailed,
  modelDownloadFailed,
}

/// What a choice tile does when tapped.
enum TutorialChoiceKind {
  advance,
  yes,
  no,
  askLater,
  openSettings,

  /// In-app Settings sheet (opened by the dock's Halo tile), not OS Settings.
  openNoaSettings,
  openTutorial,
  scanAgain,
  tryAgain,
  contactSupport,
  skipModels,
  skipToPhone,
  continueGenesis,
  skipThisStep,
}

class TutorialChoice {
  final String label;
  final TutorialChoiceKind kind;
  final bool primary;

  const TutorialChoice({
    required this.label,
    required this.kind,
    this.primary = false,
  });
}

class TutorialStepConfig {
  final String message;
  final StepAction action;
  final List<TutorialChoice> choices;

  const TutorialStepConfig({
    required this.message,
    required this.action,
    this.choices = const [],
  });
}

class TutorialBranchConfig {
  final String message;
  final List<TutorialChoice> choices;

  const TutorialBranchConfig({required this.message, required this.choices});
}

/// Halo connect failures before the negative branches offer a phone-mode
/// escape (charge copy → press-and-hold copy → phone escape).
const int kHaloConnectFailPhoneEscapeThreshold = 2;

/// Escape tile appended to connect-failure branches after repeated failures.
const TutorialChoice kHaloPhoneEscapeChoice = TutorialChoice(
  label: 'Continue with phone instead',
  kind: TutorialChoiceKind.skipToPhone,
);

/// Offered on skippable non-connection steps after two failed attempts.
const TutorialChoice kSkipThisStepChoice = TutorialChoice(
  label: 'Skip this step',
  kind: TutorialChoiceKind.skipThisStep,
);

/// Reopens the in-app Settings sheet from a waiting Halo coach bubble.
const TutorialChoice kOpenNoaSettingsChoice = TutorialChoice(
  label: 'Open Settings',
  kind: TutorialChoiceKind.openNoaSettings,
  primary: true,
);

/// Bubble copy for [NoaTutorialStep.haloSpeakerEnroll].
///
/// Full on-device only: wait for the connect pipeline (Halo: voice + vision),
/// then teach voice. Hybrid / cloud never reach this step.
///
/// [avatarHatched]: the server already hatched the avatar (its push may have
/// brought the user here) — say so, and that it comes out right after.
String haloSpeakerEnrollMessage({
  required bool voiceModelsReady,
  required bool settingsOpen,
  bool avatarHatched = false,
  // A needed model failed to download / load: waiting would never end.
  bool modelFailed = false,
}) {
  if (!voiceModelsReady && modelFailed) {
    return "One of my models didn't finish downloading. Tap Open Settings "
        "and try it again there — or skip this step for now and teach me "
        "your voice later.";
  }
  if (!voiceModelsReady) {
    if (avatarHatched) {
      return "Your avatar is ready to hatch! I'm finishing the models I need "
          "to hear you and learn your voice first — it hatches as soon as "
          "setup is done.\n\n"
          'Tap Open Settings to watch the download.';
    }
    return "Sit tight — I'm downloading the models I need to hear you and "
        "learn your voice.\n\n"
        "Tap Open Settings if you want to watch progress. I'll ask you to "
        "teach me your voice as soon as that's done.";
  }
  if (!settingsOpen) {
    return "I'm ready to learn your voice. Tap Open Settings, then tap Start "
        "and read the phrase out loud.";
  }
  return "Now teach me your voice — tap Start and read the phrase out loud. "
      "This is how I recognize you later.";
}

/// Close-Settings bubble after enrollment while the vision models (which
/// download after enrollment) are still on their way.
String haloVisionDownloadWaitMessage({required bool settingsOpen}) {
  const saved =
      "Your voice is saved! I'm still downloading the models I need to "
      "see — the ring at the top left shows how far along it is.\n\n";
  if (settingsOpen) {
    return "${saved}Swipe Settings down to close them. I'll carry on as soon "
        "as that's done.";
  }
  return "${saved}I'll carry on as soon as that's done.";
}

/// Static configuration for each tutorial step (main path).
const Map<NoaTutorialStep, TutorialStepConfig> tutorialStepConfigs = {
  NoaTutorialStep.coachMark: TutorialStepConfig(
    message:
        "I'll walk you through setup so you can get Halo connected quickly.",
    action: StepAction.coachMark,
  ),
  NoaTutorialStep.welcome: TutorialStepConfig(
    message:
        "Welcome! Let's get your Halo ready in a few easy steps.\n\n"
        "$kTutorialTapBubbleMoveForwardPhrase",
    action: StepAction.tap,
  ),
  NoaTutorialStep.permissions: TutorialStepConfig(
    message:
        "To help me see, hear, and talk with you, a few phone permissions "
        "are needed.\n\n"
        "Tap here when ready — system prompts will appear one at a time.",
    action: StepAction.permissions,
    choices: [
      TutorialChoice(
        label: "I'm ready",
        kind: TutorialChoiceKind.advance,
        primary: true,
      ),
      TutorialChoice(label: 'Ask me later', kind: TutorialChoiceKind.askLater),
    ],
  ),
  NoaTutorialStep.chargeHalo: TutorialStepConfig(
    message:
        "Plug Halo into the included charging cable. The light should come "
        "on almost right away and start pulsating after a few seconds.\n\n"
        "The light stays off until the charger is attached (unless Halo is "
        "already pairing). Pairing works better with some charge on the "
        "battery.\n\n"
        "$kTutorialTapBubbleContinuePhrase",
    action: StepAction.tap,
  ),
  NoaTutorialStep.powerCheck: TutorialStepConfig(
    message:
        "Is Halo plugged in? Do you see a small light near the button? "
        "It should come on within a few seconds and start pulsating.",
    action: StepAction.choices,
    choices: [
      TutorialChoice(label: 'Yes', kind: TutorialChoiceKind.yes, primary: true),
      TutorialChoice(label: 'No', kind: TutorialChoiceKind.no),
    ],
  ),
  NoaTutorialStep.pairMode: TutorialStepConfig(
    message:
        "Keep Halo in your hand. Hold the button next to the light.\n\n"
        "${BluetoothConstants.haloPairingHoldInstruction}\n\n"
        "$kTutorialTapBubbleContinuePhrase",
    action: StepAction.tap,
  ),
  NoaTutorialStep.pairBlinkCheck: TutorialStepConfig(
    message: 'Is the light blinking now?',
    action: StepAction.choices,
    choices: [
      TutorialChoice(label: 'Yes', kind: TutorialChoiceKind.yes, primary: true),
      TutorialChoice(label: 'No', kind: TutorialChoiceKind.no),
    ],
  ),
  NoaTutorialStep.putOnHalo: TutorialStepConfig(
    message:
        "Nice — pairing mode is on. Put on Halo and keep it close to your phone.\n\n"
        "$kTutorialTapBubbleContinuePhrase",
    action: StepAction.tap,
  ),
  NoaTutorialStep.connectInApp: TutorialStepConfig(
    message:
        "Tap Halo at the bottom of the screen to open Settings.\n\n"
        "Then tap 'Scan for Devices.' Once your Halo appears, tap it to start pairing.",
    action: StepAction.settings,
  ),
  NoaTutorialStep.scanConnect: TutorialStepConfig(
    message: "Tap 'Scan for Devices' to find your Halo. Once it appears, tap it to start pairing.",
    action: StepAction.bleWait,
  ),
  NoaTutorialStep.connectionCheck: TutorialStepConfig(
    message: 'Connecting to Halo… This usually takes a few seconds.',
    action: StepAction.bleWait,
  ),
  NoaTutorialStep.connected: TutorialStepConfig(
    message: 'Perfect — your Halo is now connected and ready to use.',
    action: StepAction.auto,
  ),
  NoaTutorialStep.modelDownload: TutorialStepConfig(
    message:
        "I'm getting my brain ready — downloading the AI models I need to "
        "understand you.\n\n"
        "This may take a moment.",
    action: StepAction.modelWait,
  ),
  NoaTutorialStep.genesis: TutorialStepConfig(
    message:
        "I'm only a seed right now.\n"
        "Want to see what I can become?",
    action: StepAction.tap,
  ),
  NoaTutorialStep.haloPairMode: TutorialStepConfig(
    message:
        "Do you have a Halo?\n\n"
        "If yes, I'll help you connect it. If not, you can keep going on your phone.",
    action: StepAction.choices,
    choices: [
      TutorialChoice(label: 'Yes', kind: TutorialChoiceKind.yes, primary: true),
      TutorialChoice(
        label: "I don't have Halo",
        kind: TutorialChoiceKind.skipToPhone,
      ),
    ],
  ),
  NoaTutorialStep.haloOpenSettings: TutorialStepConfig(
    message:
        "Tap Halo at the bottom to open Settings. When you're done, swipe "
        "them down to close.",
    action: StepAction.settings,
  ),
  NoaTutorialStep.haloSpeakerEnroll: TutorialStepConfig(
    message:
        "Now teach me your voice — tap Start and read the phrase out loud. "
        "This is how I recognize you later.",
    action: StepAction.bleWait,
    choices: [kOpenNoaSettingsChoice],
  ),
  NoaTutorialStep.haloCloseSettings: TutorialStepConfig(
    message: kTutorialHaloReadyCloseSettingsMessage,
    action: StepAction.tap,
  ),
  NoaTutorialStep.phoneStartSession: TutorialStepConfig(
    message:
        "Tap Start Voice Session so I can hear you on this phone. "
        "Then swipe Settings down to close them.",
    action: StepAction.bleWait,
    choices: [kOpenNoaSettingsChoice],
  ),
};

const Map<TutorialBranchKind, TutorialBranchConfig> tutorialBranchConfigs = {
  TutorialBranchKind.permissionsDenied: TutorialBranchConfig(
    message:
        "A permission is still off, so I can't connect to Halo yet.\n\n"
        "Open Settings → Brilliant Noa and turn on Bluetooth, Location, "
        "and Notifications for this app — not just Bluetooth in Control "
        "Center — then come back.",
    choices: [
      TutorialChoice(
        label: 'Open Settings',
        kind: TutorialChoiceKind.openSettings,
        primary: true,
      ),
      TutorialChoice(label: 'Try Again', kind: TutorialChoiceKind.tryAgain),
      TutorialChoice(label: 'Ask me later', kind: TutorialChoiceKind.askLater),
    ],
  ),
  TutorialBranchKind.powerCheckNo: TutorialBranchConfig(
    message:
        "No light yet? Try this:\n\n"
        "1. Plug Halo into the charger. The light should come on almost "
        "right away and start pulsating after a few seconds.\n"
        "2. Unplugged Halo will not show a light unless it is already in "
        "pairing mode.\n\n"
        "If there is still no light after plugging in, watch the setup "
        "video below.",
    choices: [
      TutorialChoice(
        label: 'Try Again',
        kind: TutorialChoiceKind.tryAgain,
        primary: true,
      ),
      TutorialChoice(
        label: 'Open Tutorial',
        kind: TutorialChoiceKind.openTutorial,
      ),
    ],
  ),
  TutorialBranchKind.pairBlinkNo: TutorialBranchConfig(
    message:
        "Pairing mode didn't start. Try again:\n\n"
        "1. Hold Halo in your hand.\n"
        "2. ${BluetoothConstants.haloPairingHoldInstruction}\n\n"
        "Still stuck? Watch the setup video or contact support.",
    choices: [
      TutorialChoice(
        label: 'Try Again',
        kind: TutorialChoiceKind.tryAgain,
        primary: true,
      ),
      TutorialChoice(
        label: 'Open Tutorial',
        kind: TutorialChoiceKind.openTutorial,
      ),
      TutorialChoice(
        label: 'Contact Support',
        kind: TutorialChoiceKind.contactSupport,
      ),
    ],
  ),
  TutorialBranchKind.connectionNotFound: TutorialBranchConfig(
    message:
        "I couldn't find Halo.\n\n"
        "If the light is off, plug Halo in — it should light up within a "
        "few seconds. Pairing works better with some charge.\n\n"
        "${BluetoothConstants.haloPairingHoldInstruction} Keep Halo close "
        "and scan again.",
    choices: [
      TutorialChoice(
        label: 'Scan Again',
        kind: TutorialChoiceKind.scanAgain,
        primary: true,
      ),
      TutorialChoice(
        label: 'Open Tutorial',
        kind: TutorialChoiceKind.openTutorial,
      ),
      TutorialChoice(
        label: 'Contact Support',
        kind: TutorialChoiceKind.contactSupport,
      ),
    ],
  ),
  TutorialBranchKind.connectionPairingFailed: TutorialBranchConfig(
    message:
        "Pairing didn't finish.\n\n"
        "Keep Halo close, make sure the light is still blinking, and try "
        "again. If it keeps failing, restart Bluetooth on your phone.",
    choices: [
      TutorialChoice(
        label: 'Try Again',
        kind: TutorialChoiceKind.tryAgain,
        primary: true,
      ),
      TutorialChoice(
        label: 'Open Tutorial',
        kind: TutorialChoiceKind.openTutorial,
      ),
    ],
  ),
  TutorialBranchKind.modelDownloadFailed: TutorialBranchConfig(
    message:
        "I couldn't finish downloading my models.\n\n"
        "Check your Wi‑Fi connection and try again — or skip for now and "
        "I'll download later.",
    choices: [
      TutorialChoice(
        label: 'Try Again',
        kind: TutorialChoiceKind.tryAgain,
        primary: true,
      ),
      TutorialChoice(
        label: 'Skip for Now',
        kind: TutorialChoiceKind.skipModels,
      ),
    ],
  ),
};

/// Maps a persisted step index from older tutorial orderings.
///
/// 1. Pre-[connectionCheck] layout (indices 10–12 shifted by +1).
/// 2. Pre wear-after-pairing reorder (old 5=putOnHalo, 6=pairMode, 7=pairBlinkCheck).
int? migrateLegacyTutorialStepIndex(int? index) {
  if (index == null) {
    return null;
  }

  var migrated = index;

  if (migrated >= 10 && migrated <= 12) {
    migrated = migrated + 1;
  }

  // Old hardware order: putOnHalo(5) → pairMode(6) → pairBlinkCheck(7)
  // New hardware order: pairMode(5) → pairBlinkCheck(6) → putOnHalo(7)
  const preWearAfterPairing = <int, int>{5: 7, 6: 5, 7: 6};
  if (preWearAfterPairing.containsKey(migrated)) {
    migrated = preWearAfterPairing[migrated]!;
  }

  if (migrated >= 0 && migrated < NoaTutorialStep.values.length) {
    return migrated;
  }
  return null;
}

/// Ordered progression for the notifier.
const List<NoaTutorialStep> kTutorialStepOrder = NoaTutorialStep.values;

TutorialBranchKind? branchKindForStep(NoaTutorialStep step) {
  return switch (step) {
    NoaTutorialStep.permissions => TutorialBranchKind.permissionsDenied,
    NoaTutorialStep.powerCheck => TutorialBranchKind.powerCheckNo,
    NoaTutorialStep.pairBlinkCheck => TutorialBranchKind.pairBlinkNo,
    NoaTutorialStep.connectionCheck => TutorialBranchKind.connectionNotFound,
    NoaTutorialStep.modelDownload => TutorialBranchKind.modelDownloadFailed,
    _ => null,
  };
}

// ---------------------------------------------------------------------------
// Runtime state (lives here so API sync does not import the provider).
// ---------------------------------------------------------------------------

class NoaTutorialState {
  final NoaTutorialStep? currentStep;
  final Set<NoaTutorialStep> completedSteps;
  final bool isActive;
  final bool typingComplete;
  final String? overrideMessage;
  final bool hydrated;
  final bool phase2ModelsEverReady;
  final TutorialUiMode uiMode;
  final TutorialBranchKind? branchKind;

  /// Bumped on each [enterNegativeBranch] so the bubble typewriter restarts and
  /// choice buttons become tappable again after "Try Again".
  ///
  /// Nullable so hot-reload / older in-memory instances without this field do
  /// not throw; use [negativeBranchEpochValue] when reading.
  final int? negativeBranchEpoch;

  int get negativeBranchEpochValue => negativeBranchEpoch ?? 0;

  /// Halo scan/pair failures this onboarding attempt (persisted so
  /// kill/relaunch keeps the phone-mode escape). Nullable for hot-reload
  /// safety; read via [haloConnectFailCountValue].
  final int? haloConnectFailCount;

  int get haloConnectFailCountValue => haloConnectFailCount ?? 0;

  /// Journey orchestrator: skippable step has failed twice.
  final bool offerSkipThisStep;

  const NoaTutorialState({
    this.currentStep,
    this.completedSteps = const {},
    this.isActive = false,
    this.typingComplete = false,
    this.overrideMessage,
    this.hydrated = false,
    this.phase2ModelsEverReady = false,
    this.uiMode = TutorialUiMode.main,
    this.branchKind,
    this.negativeBranchEpoch,
    this.haloConnectFailCount,
    this.offerSkipThisStep = false,
  });

  NoaTutorialState copyWith({
    NoaTutorialStep? currentStep,
    Set<NoaTutorialStep>? completedSteps,
    bool? isActive,
    bool? typingComplete,
    String? overrideMessage,
    bool? hydrated,
    bool? phase2ModelsEverReady,
    TutorialUiMode? uiMode,
    TutorialBranchKind? branchKind,
    int? negativeBranchEpoch,
    int? haloConnectFailCount,
    bool? offerSkipThisStep,
    bool clearCurrentStep = false,
    bool clearOverrideMessage = false,
    bool clearBranchKind = false,
  }) {
    return NoaTutorialState(
      currentStep: clearCurrentStep ? null : (currentStep ?? this.currentStep),
      completedSteps: completedSteps ?? this.completedSteps,
      isActive: isActive ?? this.isActive,
      typingComplete: typingComplete ?? this.typingComplete,
      overrideMessage: clearOverrideMessage
          ? null
          : (overrideMessage ?? this.overrideMessage),
      hydrated: hydrated ?? this.hydrated,
      phase2ModelsEverReady:
          phase2ModelsEverReady ?? this.phase2ModelsEverReady,
      uiMode: uiMode ?? this.uiMode,
      branchKind: clearBranchKind ? null : (branchKind ?? this.branchKind),
      negativeBranchEpoch: negativeBranchEpoch ?? this.negativeBranchEpoch,
      haloConnectFailCount: haloConnectFailCount ?? this.haloConnectFailCount,
      offerSkipThisStep: offerSkipThisStep ?? this.offerSkipThisStep,
    );
  }

  /// Clears [overrideMessage] when advancing reactive BLE copy.
  NoaTutorialState clearedOverride() {
    return copyWith(clearOverrideMessage: true);
  }

  bool get isFullyDone =>
      completedSteps.contains(NoaTutorialStep.genesis) ||
      (currentStep == null && !isActive && completedSteps.isNotEmpty);

  /// Halo / phone setup has begun (or finished) on this account. A fresh
  /// account takes the page tour first; one already in setup keeps going.
  bool get hasStartedSetup =>
      isActive || currentStep != null || completedSteps.isNotEmpty;

  bool get hasCompletedPermissionsStep =>
      completedSteps.contains(NoaTutorialStep.permissions);

  bool get isCoachMarkStep => currentStep == NoaTutorialStep.coachMark;

  /// True while Halo connect / enroll / close-settings owns the screen.
  /// The steps that ask the player to open Settings: the dock shows only its
  /// Halo tile, spotlit, while the rest of the setup lock holds.
  bool get spotlightsHaloTile =>
      isActive &&
      (currentStep == NoaTutorialStep.connectInApp ||
          currentStep == NoaTutorialStep.haloOpenSettings);

  bool get isHaloCoachBlocking {
    if (!isActive) {
      return false;
    }
    switch (currentStep) {
      case NoaTutorialStep.haloPairMode:
      case NoaTutorialStep.haloOpenSettings:
      case NoaTutorialStep.haloSpeakerEnroll:
      case NoaTutorialStep.haloCloseSettings:
      case NoaTutorialStep.phoneStartSession:
      case NoaTutorialStep.connectInApp:
      case NoaTutorialStep.scanConnect:
      case NoaTutorialStep.connectionCheck:
      case NoaTutorialStep.connected:
        return true;
      default:
        return false;
    }
  }

  bool get isNegativeMode => uiMode == TutorialUiMode.negative;

  String? get currentMessage {
    if (overrideMessage != null) {
      return overrideMessage;
    }
    if (isNegativeMode && branchKind != null) {
      return tutorialBranchConfigs[branchKind]?.message;
    }
    return currentStep != null
        ? tutorialStepConfigs[currentStep!]?.message
        : null;
  }

  StepAction? get currentAction {
    if (isNegativeMode) {
      return StepAction.choices;
    }
    return currentStep != null
        ? tutorialStepConfigs[currentStep!]?.action
        : null;
  }

  List<TutorialChoice> get currentChoices {
    if (isNegativeMode && branchKind != null) {
      final base = tutorialBranchConfigs[branchKind]?.choices ?? const [];
      if (_offersPhoneEscape) {
        return [...base, kHaloPhoneEscapeChoice];
      }
      return base;
    }
    final base = currentStep != null
        ? (tutorialStepConfigs[currentStep!]?.choices ??
              const <TutorialChoice>[])
        : const <TutorialChoice>[];
    if (offerSkipThisStep) {
      return [...base, kSkipThisStepChoice];
    }
    return base;
  }

  /// After repeated connect failures, offer "Continue with phone instead"
  /// so the user is never trapped on a dead Halo step.
  ///
  /// Halo-coach only: the escape handler finishes onboarding, which must not
  /// happen from the legacy pre-genesis hardware flow.
  bool get _offersPhoneEscape {
    if (haloConnectFailCountValue < kHaloConnectFailPhoneEscapeThreshold) {
      return false;
    }
    final inHaloCoach =
        completedSteps.contains(NoaTutorialStep.haloPairMode) ||
        completedSteps.contains(NoaTutorialStep.haloOpenSettings);
    if (!inHaloCoach) {
      return false;
    }
    return branchKind == TutorialBranchKind.connectionNotFound ||
        branchKind == TutorialBranchKind.connectionPairingFailed;
  }

  bool get hasChoices => currentChoices.isNotEmpty;
}
