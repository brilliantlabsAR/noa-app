import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/core/constants/realtime_types.dart';
import 'package:noa/services/messaging/app_message.dart';

/// Type prefixes of game messages (NPCs, encounters, PvP, shadows, advice,
/// player-made NPCs, circles, evolution, growth). Same idea as noaapi's
/// `GAME_NOTIFICATION_PREFIXES`, plus the app-side names it does not list.
const _gameTypePrefixes = [
  'npc_',
  'pve_',
  'pvc_',
  'pvp_',
  'non_combat',
  'challenge_',
  'encounter_',
  'shadow_',
  'advice_',
  'player_npc_',
  'circle_',
  'evolution_',
  'growth_',
];

/// Categories that only ever carry game messages. Not `game` itself: map,
/// search and profile replies on the socket share it.
const _gameCategories = {
  EvolutionFcmTypes.category,
  'growth',
  'growth_points_daily',
  'connection',
  'circle',
  FriendActivityFcmTypes.category,
};

/// True for a message that belongs to the game side of the app. While the
/// player has game features off (profile `gameMode`) these are dropped on
/// every channel: no toast, no inbox row, no overlay. noaapi already holds
/// such pushes back for them; this covers the socket and anything sent just
/// before the switch. Genesis is not game: a new player still makes their
/// first avatar.
bool isGameAppMessage(AppMessage message) {
  final type = message.type.trim();
  // The local map snapshot also carries friends; its NPC rows are left out
  // on the map side instead.
  if (type == RealtimeAppMessageTypes.npcDataAndNearbyUsersData) {
    return false;
  }
  final category = message.category?.trim() ?? '';
  if (_gameCategories.contains(category) || category.startsWith('challenge')) {
    return true;
  }
  if (_gameTypePrefixes.any(type.startsWith)) {
    return true;
  }
  if (StoryConnectionFcmTypes.matches(type) ||
      FriendActivityFcmTypes.all.contains(type) ||
      type == WorldChapterFcmTypes.chapter ||
      type == MonthRecapFcmTypes.recap ||
      type == GrowthFcmTypes.growthPoints) {
    return true;
  }
  return _isHaloGrowthSignal(message);
}

/// The Halo flash for the daily growth job (`activity_signal`,
/// `subtype: growth_daily`).
bool _isHaloGrowthSignal(AppMessage message) {
  if (!HaloActivityTypes.matches(
    type: message.type,
    category: message.category,
  )) {
    return false;
  }
  final nested = message.flat['data'];
  final subtype =
      message.flat['subtype'] ??
      (nested is Map ? nested['subtype'] : null) ??
      message.raw['subtype'];
  return HaloActivityTypes.isGrowthDailySubtype(subtype?.toString());
}
