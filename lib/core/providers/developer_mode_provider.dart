import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/noa_env_constants.dart';
import 'package:noa/core/utils/app_log.dart';
import 'package:noa/core/utils/user_prefs.dart';

/// Developer Mode can only be unlocked in debug and `dev`-flavour builds
/// (TestFlight / internal testers). Store builds are `prod`: they ignore the
/// version-label gesture and any unlock an older build saved.
bool get developerModeAllowed =>
    developerModeAllowedFor(debug: kDebugMode, flavor: NoaEnvConstants.flavor);

/// [developerModeAllowed] for an explicit build (testable).
bool developerModeAllowedFor({required bool debug, required String flavor}) =>
    debug || flavor == 'dev';

/// True when this build allows Developer Mode and the user unlocked it.
bool get developerModeActive =>
    developerModeAllowed && UserPrefs().developerModeUnlocked;

/// Manages whether Developer Mode is unlocked (particularly relevant for release builds).
class DeveloperModeNotifier extends Notifier<bool> {
  @override
  bool build() {
    return developerModeActive;
  }

  Future<void> setUnlocked(bool unlocked) async {
    if (unlocked && !developerModeAllowed) {
      return;
    }
    state = unlocked;
    await UserPrefs().saveDeveloperModeUnlocked(unlocked);
    if (unlocked) {
      AppLog.setReleaseCapture(UserPrefs().releaseLogCaptureEnabled);
    } else {
      // Leaving Dev Mode stops release log capture and drops what was
      // captured, so nothing stays readable once the tools are hidden.
      AppLog.setReleaseCapture(false);
      ref.read(appLogProvider).clear();
    }
  }

  Future<void> toggle() async {
    await setUnlocked(!state);
  }
}

final developerModeUnlockedProvider =
    NotifierProvider<DeveloperModeNotifier, bool>(() {
      return DeveloperModeNotifier();
    });
