import 'package:noa/features/permissions/providers/permission_consent_provider.dart';

/// Shared consent readiness — single source for shell / hatch / tour / location.
///
/// The in-app toggle sheet must finish before mandatory OS gates
/// and Halo / Genesis progression. Keep these pure so call sites stay thin.
abstract final class OnboardingConsentGates {
  /// True when the consent sheet is fully done and not mid-evaluate / visible.
  static bool isReady(PermissionConsentState consent) {
    return consent.sheetCompleted &&
        !consent.showSheet &&
        !consent.isEvaluating;
  }

  /// True while consent still owns the screen (or is about to).
  ///
  /// Used to suppress [LocationBlockerOverlay] so location cannot flash under /
  /// replace the notification toggle sheet on first login.
  static bool shouldSuppressLocationGate(PermissionConsentState consent) {
    return !isReady(consent);
  }

  /// True while the shell should treat consent as a blocking overlay.
  static bool locksShell(PermissionConsentState consent) {
    return consent.showSheet || consent.isEvaluating;
  }
}
