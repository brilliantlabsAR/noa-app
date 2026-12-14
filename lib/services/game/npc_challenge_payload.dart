import 'dart:convert';

import 'package:noa/models/records/notification.dart';
import 'package:noa/services/game/pve_session_fields.dart';

/// NPC challenge fields on a `non_combat` invite (the NPC came to the player).
///
/// `challenge` is a bool over the socket / inbox but the string `"true"` in
/// FCM data. `expires_at` is ISO 8601 UTC; until then the server starts this
/// NPC from any distance, after it the normal reach rule (409 `too_far`).
bool isNpcChallengePayload(Map<String, dynamic> flat) {
  return pveBool(flat, 'challenge');
}

DateTime? npcChallengeExpiresAt(Map<String, dynamic> flat) {
  if (!isNpcChallengePayload(flat)) {
    return null;
  }
  final raw = pveString(flat, 'expires_at');
  return raw == null ? null : DateTime.tryParse(raw);
}

/// True when [n]'s payload is an NPC challenge (`challenge: true`) — the only
/// invite the server starts from any distance. A plain walk-past invite has
/// no expiry and still needs the normal reach.
bool isNpcChallengeRow(InboxNotification n) {
  final raw = n.payload;
  if (raw == null || raw.isEmpty) {
    return false;
  }
  try {
    final decoded = jsonDecode(raw);
    return decoded is Map<String, dynamic> && isNpcChallengePayload(decoded);
  } catch (_) {
    return false;
  }
}

/// Copies a challenge's `expires_at` onto [InboxNotification.expiresAt] so
/// [InboxNotification.isExpired] / `isActive` drop it like any expired row.
/// Every other row is returned unchanged.
InboxNotification withNpcChallengeExpiry(InboxNotification n) {
  if (n.expiresAt != null) {
    return n;
  }
  final raw = n.payload;
  if (raw == null || raw.isEmpty) {
    return n;
  }
  Map<String, dynamic> flat;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      return n;
    }
    flat = decoded;
  } catch (_) {
    return n;
  }
  final expiry = npcChallengeExpiresAt(flat);
  if (expiry == null) {
    return n;
  }
  return n.copyWith(expiresAt: expiry.toUtc().toIso8601String());
}
