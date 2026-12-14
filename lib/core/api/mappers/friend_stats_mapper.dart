import 'package:noa/features/notifications/services/notification_inbox_id.dart';
import 'package:noa/models/api/friend_stats_detail.dart';
import 'package:noa/models/game/pvp_relation.dart';
import 'package:noa/services/game/game_fcm_routing.dart';
import 'package:noa/services/game/game_inbox_payload.dart';
import 'package:noa/services/game/pve_game_inbox_payload.dart';

FriendStatsDetail friendStatsDetailFromJson(Map<String, dynamic> json) {
  final lastRaw = json['lastChallengeData'] ?? <String, dynamic>{};
  Map<String, dynamic>? lastMap;
  if (lastRaw is Map<String, dynamic>) {
    lastMap = lastRaw;
  } else if (lastRaw is Map) {
    lastMap = Map<String, dynamic>.from(lastRaw);
  }

  return FriendStatsDetail(
    quote: json['quote']?.toString() ?? '',
    level: _readInt(json['level']),
    lastChallenge: parseLastChallengeData(lastMap),
    lastChallengeDataRaw: lastMap,
    pointsIntoCurrentLevel: _readDouble(json['pointsIntoCurrentLevel']),
    growthPointsToNextLevel: _readDouble(json['growthPointsToNextLevel']),
    characterBio: json['characterBio'] is String
        ? json['characterBio'] as String
        : null,
    npcs: _readNpcs(json['npcs']),
  );
}

/// Null when the field is absent (or not a number).
double? _readDouble(Object? raw) {
  if (raw is num) {
    return raw.toDouble();
  }
  if (raw == null) {
    return null;
  }
  return double.tryParse(raw.toString());
}

List<FriendNpcSummary>? _readNpcs(Object? raw) {
  if (raw is! List) {
    return null;
  }
  final npcs = <FriendNpcSummary>[];
  for (final item in raw) {
    if (item is! Map) {
      continue;
    }
    final id = item['id']?.toString().trim() ?? '';
    if (id.isEmpty) {
      continue;
    }
    final image = item['imageUrl']?.toString().trim() ?? '';
    final slug = item['profileSlug']?.toString().trim() ?? '';
    npcs.add(
      FriendNpcSummary(
        id: id,
        name: item['name']?.toString().trim() ?? '',
        imageUrl: image.isEmpty ? null : image,
        profileSlug: slug.isEmpty ? null : slug,
        lat: _readDouble(item['lat']),
        long: _readDouble(item['long']),
      ),
    );
  }
  return npcs;
}

int _readInt(Object? raw) {
  if (raw is num) {
    return raw.toInt();
  }
  return int.tryParse(raw?.toString() ?? '') ?? 0;
}

/// Maps `lastChallengeData` to overlay / PvP entry fields.
FriendLastChallengePreview? parseLastChallengeData(Map<String, dynamic>? raw) {
  if (raw == null || raw.isEmpty) {
    return null;
  }
  // Per-viewer `pvp` object: the card reads it as a [PvpRelation], not as an
  // incoming-challenge notification preview.
  if (PvpRelation.isPvpObject(raw)) {
    return null;
  }

  final flat = normalizeGamePayloadKeys(flattenNotificationFcmData(raw));
  final routing = GameFcmRouting.fromRaw(flat);
  final pvp = PvpInboxPayloadFields.fromMap(flat);

  final challengeId =
      routing.challengeId?.trim() ?? pvp.challengeId?.trim() ?? '';
  if (challengeId.isEmpty) {
    return null;
  }

  final challengerId = routing.challengerId?.trim() ?? pvp.challengerId?.trim();
  final inAppId = inboxNotificationIdFromPayload(flat);

  return FriendLastChallengePreview(
    challengeId: challengeId,
    challengerId: challengerId?.isNotEmpty == true ? challengerId : null,
    challengerName: pvp.challengerName,
    challengerAvatarUrl: pvp.opponentAvatarUrl,
    challengeDescription: pvp.challengeDescription,
    carryoverText: pvp.carryoverText,
    inAppNotificationId: inAppId,
  );
}
