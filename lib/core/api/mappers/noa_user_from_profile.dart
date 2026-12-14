import 'package:noa/models/api/user_profile_detail.dart';
import 'package:noa/services/noa_api.dart';

/// Maps [UserProfileDetail] to [NoaUser] used by app state.
NoaUser noaUserFromProfile(
  UserProfileDetail profile, {
  required String userId,
}) {
  return NoaUser(
    email: profile.email,
    username: profile.username,
    fullName: profile.resolvedDisplayName,
    plan: profile.plan,
    languageCode: profile.resolvedLanguageCode,
    voice: profile.resolvedVoice,
    tunePrompt: profile.tunePrompt,
    tuneTemperature: profile.tuneTemperature,
    tuneLength: profile.tuneLength,
    textToSpeech: profile.textToSpeech,
    promptless: profile.promptless,
    customServer: profile.customServer,
    apiEndpoint: profile.apiEndpoint,
    apiHeader: profile.apiHeader,
    apiToken: profile.apiToken,
    profileUserId: userId.isNotEmpty ? userId : profile.userId,
    deviceIds: const [],
  );
}
