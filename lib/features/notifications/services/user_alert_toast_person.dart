import 'package:noa/core/utils/avatar_cache_key.dart';
import 'package:noa/services/game/pvp_session_fields.dart';

/// The person a foreground alert is about, for the avatar on its toast.
/// Friend events embed them as `user` (a JSON string over FCM), the inbox
/// as `related_user`; already-flattened rows carry `senderAvatar*`. Null
/// when the alert names nobody or they have no picture.
({String url, String? cacheKey})? userAlertToastPerson(
  Map<String, dynamic> flat,
) {
  final user =
      pvpJsonObject(flat, 'user') ?? pvpJsonObject(flat, 'related_user');
  final url = _text(user?['avatar']) ?? _text(flat['senderAvatar']);
  if (url == null) {
    return null;
  }
  final id = _text(user?['avatarId']) ?? _text(flat['senderAvatarId']);
  final version =
      _int(user?['avatarVersion']) ?? _int(flat['senderAvatarVersion']);
  return (url: url, cacheKey: buildAvatarCacheKey(id, version));
}

String? _text(Object? value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

int? _int(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse(value?.toString().trim() ?? '');
}
