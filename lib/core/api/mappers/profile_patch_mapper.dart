import 'package:noa/services/profile/profile_prefs_sync.dart';

const _removedAgentPatchKeys = {'agentId', 'selectedAgent', 'selectedAgents'};

/// Builds `PATCH /api/users/me/` body. Duplicates language/voice to API aliases.
Map<String, dynamic> toProfilePatchBody(Map<String, dynamic> updates) {
  final body = <String, dynamic>{};

  for (final entry in updates.entries) {
    final key = entry.key;
    final value = entry.value;

    if (_removedAgentPatchKeys.contains(key)) {
      continue;
    }

    switch (key) {
      case 'languageCode':
        body['languageCode'] = value;
        body['selectedLanguage'] = value;
      case 'voice':
        body['voice'] = value;
        body['selectedVoice'] = value;
      case 'photosEnabled':
        body.addAll(ProfilePrefsSync.photoCapturePatch(enabled: value as bool));
      default:
        body[key] = value;
    }
  }

  return body;
}
