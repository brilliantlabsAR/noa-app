import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/avatar/genesis/genesis_inbox.dart';
import 'package:noa/models/api/user_profile_detail.dart';

/// True when a player who finished avatar setup has no name: the server
/// cleared it (name moderation), or it was saved as the text "null".
///
/// A player still in avatar setup is left out: its naming step sets the name.
bool profileNeedsNewName(UserProfileDetail? profile) {
  if (profile == null || !profile.isUserOnboarded) {
    return false;
  }
  if (!profileGenesisNamingComplete(profile)) {
    return false;
  }
  final name = profile.name.trim();
  return name.isEmpty || name.toLowerCase() == 'null';
}

/// The avatar's next line after a name failed to save ([error] from
/// `PATCH /api/users/me/`).
///
/// - 422 `name_refused`: the AI check said no.
/// - 422 `validation_error`: the blocked phrase list said no.
/// - 503 `name_check_unavailable`: the check could not run (fails closed).
/// - Anything else (no connection, server error): ask again.
String namePromptLineForSaveError(Object error) {
  if (error is ApiException) {
    switch (error.errorCode) {
      case 'name_refused':
      case 'validation_error':
        return InteractionConstants.namePromptRefused;
      case 'name_check_unavailable':
        return InteractionConstants.namePromptCheckUnavailable;
    }
    if (error.statusCode == 422) {
      return InteractionConstants.namePromptRefused;
    }
    if (error.statusCode == 503) {
      return InteractionConstants.namePromptCheckUnavailable;
    }
  }
  return InteractionConstants.namePromptSaveFailed;
}
