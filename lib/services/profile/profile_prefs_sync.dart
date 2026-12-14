import 'package:logging/logging.dart';

import 'package:noa/core/utils/audio_route_device_mode.dart';
import 'package:noa/core/utils/user_prefs.dart';

import 'package:noa/models/api/user_profile_detail.dart';

final _log = Logger('ProfilePrefsSync');

/// Keeps [UserPrefs] and local UI prefs aligned with the server profile (`GET/PATCH /users/me/`).

abstract final class ProfilePrefsSync {
  /// Writes profile fields into local prefs (source of truth on login / refresh).

  static Future<void> applyProfileToUserPrefs(
    UserPrefs prefs,

    UserProfileDetail profile,
  ) async {
    final language = profile.resolvedLanguageCode;

    if (language.isNotEmpty) {
      await prefs.saveLanguageCode(language);
    }

    final voice = profile.resolvedVoice;

    if (voice.isNotEmpty) {
      await prefs.saveVoice(voice);
    }

    if (profile.tunePrompt.isNotEmpty) {
      await prefs.saveTunePrompt(profile.tunePrompt);
    }

    await prefs.saveTuneTemperature(profile.tuneTemperature);

    await prefs.saveTuneLength(profile.tuneLength);

    await prefs.saveTextToSpeech(profile.textToSpeech);

    await prefs.savePromptless(profile.promptless);

    await prefs.saveCustomServer(profile.customServer);

    if (profile.apiEndpoint != null && profile.apiEndpoint!.isNotEmpty) {
      await prefs.saveApiEndpoint(profile.apiEndpoint!);
    }

    // apiHeader / apiToken stay in the profile from the server only: they are
    // credentials, never kept in MMKV.

    if (profile.isUserOnboarded) {
      await prefs.saveHasCompletedOnboarding(true);
    }

    if (AudioRouteDeviceMode.shouldApplyProfileAudioRoute(
      localRoute: prefs.audioOutputRoute,
      profileRoute: profile.audioOutputRoute,
    )) {
      await prefs.saveAudioOutputRoute(profile.audioOutputRoute);
    }

    await prefs.savePhotosEnabled(profile.photoCapture);

    _log.fine(
      'Applied profile to UserPrefs (lang=$language, voice=$voice, '
      'audio=${profile.audioOutputRoute}, photo=${profile.photoCapture})',
    );
  }

  /// `PATCH` body when toggling automatic photos. No interval: the app's
  /// cadence is fixed per session phase and the server value is unused.
  static Map<String, dynamic> photoCapturePatch({required bool enabled}) {
    return {'photoCapture': enabled};
  }

  /// Preference keys that map 1:1 to `PATCH /api/users/me/`.

  static Map<String, dynamic> preferenceUpdatesToProfilePatch(
    Map<String, dynamic> updates,
  ) {
    final patch = <String, dynamic>{};

    for (final entry in updates.entries) {
      switch (entry.key) {
        case 'languageCode':
          patch['languageCode'] = entry.value;

          patch['selectedLanguage'] = entry.value;

        case 'voice':
          patch['voice'] = entry.value;

          patch['selectedVoice'] = entry.value;

        case 'photosEnabled':
          patch.addAll(photoCapturePatch(enabled: entry.value as bool));

        default:
          patch[entry.key] = entry.value;
      }
    }

    return patch;
  }
}
