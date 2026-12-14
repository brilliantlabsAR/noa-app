import 'package:noa/features/onboarding/gates/onboarding_consent_gates.dart';
import 'package:noa/features/permissions/providers/permission_consent_provider.dart';

/// Overlay mount policy for onboarding-related full-screen blockers.
///
/// Priority (highest first):
/// 1. Permission consent toggle sheet
/// 2. Mandatory location gate
abstract final class OnboardingOverlayPolicy {
  /// Whether [LocationBlockerOverlay] may mount for this route / session.
  static bool shouldShowLocationGate({
    required bool isAuthOrOnboardingRoute,
    required bool isLoggedIn,
    required bool tutorialActive,
    required PermissionConsentState consent,
  }) {
    if (isAuthOrOnboardingRoute) {
      return false;
    }
    if (!isLoggedIn) {
      return false;
    }
    // Halo / conversational tutorial runs its own soft permission flows.
    if (tutorialActive) {
      return false;
    }
    // Never show location under / before the in-app toggle sheet.
    if (OnboardingConsentGates.shouldSuppressLocationGate(consent)) {
      return false;
    }
    return true;
  }
}
