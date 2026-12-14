import 'package:noa/models/friend_search_user.dart';

/// Parses `player_npc_pin_ready` → `placement` into a local map NPC row.
///
/// Wire shape (nested under `data`, then flattened):
/// ```json
/// { "placement": { "user_id": "...", "location": {...}, "is_npc": true, ... } }
/// ```
FriendSearchUser? parsePlayerNpcPinPlacement(Map<String, dynamic> flat) {
  final raw = flat['placement'];
  if (raw is! Map) {
    return null;
  }

  final map = Map<String, dynamic>.from(raw.cast<String, dynamic>());
  // Pin-ready rows are always player-made NPCs (local bucket only).
  map['is_npc'] = true;
  map['is_user_created'] = true;

  final user = FriendSearchUser.fromJson(map);
  if (user.userId.isEmpty) {
    return null;
  }
  if (user.latitude == null || user.longitude == null) {
    return null;
  }
  return user;
}

/// Toast / UI label from pin-ready envelope or nested placement.
String playerNpcPinDisplayName(Map<String, dynamic> flat) {
  final fromTop =
      flat['npc_name']?.toString().trim() ??
      flat['npcName']?.toString().trim() ??
      '';
  if (fromTop.isNotEmpty) {
    return fromTop;
  }

  final placement = flat['placement'];
  if (placement is! Map) {
    return '';
  }
  final name = placement['name']?.toString().trim() ?? '';
  if (name.isNotEmpty) {
    return name;
  }
  final avatarName =
      placement['avatar_name']?.toString().trim() ??
      placement['avatarName']?.toString().trim() ??
      '';
  if (avatarName.isNotEmpty) {
    return avatarName;
  }
  final username = placement['username']?.toString().trim() ?? '';
  return username;
}
