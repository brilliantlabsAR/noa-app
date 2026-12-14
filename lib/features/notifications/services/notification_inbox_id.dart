/// True when [id] is a numeric Django inbox row (not `local_*` / `fcm_*` synth).
bool isNumericInboxRowId(String? id) {
  if (id == null) {
    return false;
  }
  final trimmed = id.trim();
  if (trimmed.isEmpty) {
    return false;
  }
  return int.tryParse(trimmed) != null;
}

/// Picks the inbox row id to send as `in_app_notification_id` on game POSTs.
///
/// Prefers FCM `in_app_notification_id`, then any already-staged numeric id,
/// then [fallbackRowId] when it is numeric (real inbox tap).
String? effectiveInboxRowIdForGamePost({
  Map<String, dynamic>? fcmFlat,
  String? fallbackRowId,
  String? stagedRowId,
}) {
  final fromFcm = fcmFlat != null
      ? inboxNotificationIdFromPayload(fcmFlat)
      : null;
  if (isNumericInboxRowId(fromFcm)) {
    return fromFcm;
  }
  if (isNumericInboxRowId(stagedRowId)) {
    return stagedRowId;
  }
  if (isNumericInboxRowId(fallbackRowId)) {
    return fallbackRowId;
  }
  return fromFcm ?? stagedRowId ?? fallbackRowId;
}

/// Resolves the server inbox row id from FCM / challenge payloads.
String? inboxNotificationIdFromPayload(Map<String, dynamic> flat) {
  final id = flat[inAppNotificationIdKey] ?? flat['inAppNotificationId'];
  if (id == null) {
    return null;
  }
  final s = id.toString().trim();
  if (s.isEmpty) {
    return null;
  }
  return s;
}

/// Prefer [in_app_notification_id] from a game FCM payload; else REST inbox row id.
String? resolveStagedInboxNotificationId(
  Map<String, dynamic> flat, {
  String? fallbackInboxRowId,
}) {
  final fromFcm = inboxNotificationIdFromPayload(flat);
  if (fromFcm != null) {
    return fromFcm;
  }
  final fallback = fallbackInboxRowId?.trim();
  if (fallback == null || fallback.isEmpty) {
    return null;
  }
  return fallback;
}

const String inAppNotificationIdKey = 'in_app_notification_id';

/// Next inbox row to stage after a POST consumed [postedId] (never re-stage posted).
String? nextInboxStagedAfterPost({
  required String? postedId,
  required String? fromFcm,
}) {
  final next = fromFcm?.trim();
  if (next == null || next.isEmpty) {
    return null;
  }
  final posted = postedId?.trim();
  if (posted != null && posted == next) {
    return null;
  }
  return next;
}
