/// Client-side switch for Noa tutorial + tab coach-mark onboarding.
const bool kTutorialOnboardingEnabled = true;

/// Pause so map / tab chrome can settle before the next product-tour instruction.
const Duration kTourUiSettle = Duration(milliseconds: 1000);

const String kTourOverlaySkipLabel = 'SKIP';

/// `PATCH /api/users/me/onboarding/` — `userOnboardingStep` is `1`..10.
///
/// Step 9: connect → scan → check → connected → optional VAS model download.
/// Step 10: Genesis; [isUserOnboarded] marks full completion.
const int kMaxUserOnboardingApiStep = 10;

/// Support contact for tutorial negative flows (placeholder).
const String kTutorialSupportMailto = 'mailto:hello@brilliant.xyz';

/// Tap hint for the welcome [StepAction.tap] step.
const String kTutorialTapBubbleMoveForwardPhrase =
    'Tap the bubble to move forward.';

/// Tap hint appended to other [StepAction.tap] tutorial steps.
const String kTutorialTapBubbleContinuePhrase = 'Tap the bubble to continue.';

/// Tap hint on product-tour coach marks that wait for a tap (no auto-advance).
const String kTutorialTapAnywhereContinuePhrase = 'Tap anywhere to continue.';

/// Tap hint when a map region is spotlighted (Global world view).
const String kTutorialTapHighlightedMapPhrase =
    'Tap the highlighted map to continue.';
