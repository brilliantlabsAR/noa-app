/// Stable API ``errorCode`` values shared with noaapi.
///
/// Prefer mapping by these codes in [userFacingApiMessage] instead of
/// substring-matching English server text.
abstract final class ApiErrorCodes {
  static const quotaExceeded = 'quota_exceeded';
  static const validationError = 'validation_error';
  static const serverError = 'server_error';
  static const gameEnqueueFailed = 'game_enqueue_failed';
  static const narrativeUnavailable = 'narrative_unavailable';

  /// HTTP 413: the request body was over the server limit (noaapi#642).
  static const requestTooLarge = 'request_too_large';

  static const playerNpcUserNotFound = 'player_npc_user_not_found';
  static const playerNpcNotFriend = 'player_npc_not_friend';
  static const playerNpcNoLocation = 'player_npc_no_location';
  static const playerNpcEnqueueFailed = 'player_npc_enqueue_failed';

  /// Delete: not the caller's NPC, or no such NPC (already gone).
  static const playerNpcNotFound = 'player_npc_not_found';

  /// HTTP 403 on game actions (PvE, PvP, shadow, Story Mode, player NPC)
  /// while the player has game features off (noaapi#781).
  static const gameModeOff = 'game_mode_off';
}
