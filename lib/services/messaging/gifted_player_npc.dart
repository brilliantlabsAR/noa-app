import 'package:noa/services/game/pve_session_fields.dart';

/// Start key for a `player_npc_created_for_you` push: its `slug` (what the
/// non-combat start takes), else `npc_id`. Null when the push has neither.
String? giftedPlayerNpcStartSlug(Map<String, dynamic> flat) {
  final slug = pveString(flat, 'slug') ?? pveIdString(flat, 'npc_id');
  if (slug == null || slug.isEmpty) {
    return null;
  }
  return slug;
}
