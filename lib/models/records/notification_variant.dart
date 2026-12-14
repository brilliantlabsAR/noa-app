import 'dart:convert';

import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/programs/utils/miniapp_review_fcm.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/services/game/game_fcm_payload.dart';
import 'package:noa/services/game/game_fcm_routing.dart';
import 'package:noa/services/game/pve_game_inbox_payload.dart';
import 'package:noa/services/game/pvp_bootstrap_payload.dart';
import 'package:noa/services/game/pvp_session_fields.dart';

/// Type-safe parsed representation of an [InboxNotification]'s semantic
/// content.
///
/// Call [NotificationVariant.parse] once per notification — e.g. when building
/// a card or dispatching to a handler. The result is a sealed class so callers
/// can exhaustively switch without JSON string-guessing.
///
/// Never throws — falls back to [UnknownVariant] on any parse error or
/// unrecognised type combination.
sealed class NotificationVariant {
  const NotificationVariant();

  // ---------------------------------------------------------------------------
  // Factory
  // ---------------------------------------------------------------------------

  static NotificationVariant parse(InboxNotification notification) {
    try {
      return _doParse(notification);
    } catch (_) {
      return const UnknownVariant();
    }
  }

  // ---------------------------------------------------------------------------
  // Internal parsing
  // ---------------------------------------------------------------------------

  static NotificationVariant _doParse(InboxNotification n) {
    if (n.type == NotificationType.toast) {
      return const UnknownVariant();
    }

    final payloadMap = _payload(n.payload);
    final payloadType =
        payloadMap['type'] as String? ?? payloadMap['notifType'] as String?;
    if (isMiniappReviewPayload(payloadMap)) {
      return _parseProgramReview(payloadMap);
    }
    if (payloadType == GenesisFcmTypes.hatchCompleted) {
      return GenesisHatchVariant(
        meetSystemResponse:
            _genesisPayloadString(payloadMap, 'system_response') ?? '',
        nameScenario: _genesisPayloadString(payloadMap, 'scenario'),
        imagePath: _genesisPayloadString(payloadMap, 'image_path'),
      );
    }

    if (payloadType == InboxFcmTypes.miniappJob) {
      return _parseProgramRun(n.payload);
    }

    if (payloadType == GrowthFcmTypes.growthPoints ||
        payloadType == GrowthFcmTypes.growthPointsDaily) {
      return const GrowthPointsDailyVariant();
    }

    return switch (n.category) {
      NotificationCategory.assistant => const AssistantVariant(),
      NotificationCategory.device => DeviceVariant(details: n.body),
      NotificationCategory.game => _parseGame(
        n.payload,
        notificationBody: n.body,
      ),
      NotificationCategory.social => _parseSocial(n.payload),
      NotificationCategory.challenge => _parseChallenge(n.payload),
      NotificationCategory.challengeAccepted => _parseChallengeAccepted(
        n.payload,
      ),
      NotificationCategory.challengeTurn => _parseChallengeTurn(n.payload),
      NotificationCategory.challengeResult => _parseChallengeResult(n.payload),
      NotificationCategory.challengeDeclined => _parseChallengeDeclined(
        n.payload,
      ),
      NotificationCategory.store => _parseStore(n.payload),
      NotificationCategory.app => DeviceVariant(details: n.body),
      NotificationCategory.programRun => _parseProgramRun(n.payload),
    };
  }

  static NotificationVariant _parseProgramRun(String? raw) {
    final map = _payload(raw);
    if (isMiniappReviewPayload(map)) {
      return _parseProgramReview(map);
    }
    return ProgramRunVariant(
      jobRequestId: (map['jobRequestId'] ?? '').toString(),
      programId: map['programId'] as String? ?? '',
      status: map['status'] as String? ?? '',
      payload: map['payload'] as String? ?? '',
      error: map['error']?.toString(),
    );
  }

  static NotificationVariant _parseProgramReview(Map<String, dynamic> map) {
    final remarkRaw =
        map['remark'] ?? map['publishRemark'] ?? map['publish_remark'];
    final remark = remarkRaw?.toString().trim();
    return ProgramReviewVariant(
      programId: (map['programId'] ?? map['program_id'] ?? '').toString(),
      status: (map['status'] ?? '').toString().trim().toLowerCase(),
      remark: remark != null && remark.isNotEmpty ? remark : null,
    );
  }

  static String? _genesisPayloadString(Map<String, dynamic> map, String key) {
    final value = map[key];
    if (value is! String) {
      return null;
    }
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    return trimmed;
  }

  static String? _optionalString(Object? value) {
    if (value == null) {
      return null;
    }
    final trimmed = value.toString().trim();
    if (trimmed.isEmpty) {
      return null;
    }
    return trimmed;
  }

  static int? _optionalInt(Object? value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    if (value is String) {
      return int.tryParse(value.trim());
    }
    return null;
  }

  static Map<String, dynamic> _payload(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return {};
    }
    final decoded = jsonDecode(raw) as Object?;
    return decoded is Map ? decoded.cast<String, dynamic>() : {};
  }

  static NotificationVariant _parseGame(
    String? raw, {
    String? notificationBody,
  }) {
    final rawMap = _payload(raw);
    final map = normalizePveInboxPayload(rawMap);
    final originalType =
        map['original_invite_type'] as String? ??
        rawMap['original_invite_type'] as String? ??
        rawMap['type'] as String?;
    final fcmType = map['type'] as String?;
    if (isPvpFcmType(fcmType)) {
      final pvp = PvpInboxPayloadFields.fromMap(map);
      return PvpSilentInboxVariant(
        fcmType: fcmType!,
        challengeId: pvp.challengeId,
        sessionId: pvp.sessionId,
        payload: map,
      );
    }

    final fields = PvcInboxPayloadFields.fromMap(map);
    final routing = GameFcmRouting.fromRaw(map);
    final resolvedType = fields.type ?? fcmType;
    final slug = fields.profileSlug ?? routing.profileSlug ?? '';
    if (slug.isEmpty &&
        fields.sessionId == null &&
        routing.sessionId == null &&
        !isPvcFcmType(resolvedType) &&
        !isNonCombatInviteType(resolvedType)) {
      return const UnknownVariant();
    }

    // Every NPC invite is non-combat now — an old saved `pve_start` included.
    final nonCombat =
        originalType == GameFcmTypes.pveStart ||
        resolvedType == GameFcmTypes.nonCombatPveEncounterStarted ||
        resolvedType == GameFcmTypes.nonCombatPveRoundResult ||
        resolvedType == GameFcmTypes.nonCombatInvite ||
        map['nonCombat'] == true ||
        (map['mode'] as String?) == 'nonCombat';

    // PvE / non-combat accept Y/N only — show narrative body, not challenge_name.
    final useBodyForYn =
        originalType == GameFcmTypes.pveStart ||
        originalType == GameFcmTypes.nonCombatInvite;
    final ynText = useBodyForYn
        ? pveAcceptYnBubbleText(rawMap, notificationBody: notificationBody)
        : fields.challengeDescription;

    return EncounterVariant(
      profileSlug: slug.isNotEmpty ? slug : 'unknown',
      profileName: fields.profileName,
      sessionId: fields.sessionId ?? routing.sessionId,
      fcmType: resolvedType,
      nonCombat: nonCombat,
      challengeDescription: ynText,
      challengeName: fields.challengeName,
      declineText: fields.declineText,
      winsNeeded: fields.winsNeeded,
      npcAvatarUrl: fields.npcAvatarUrl,
    );
  }

  static NotificationVariant _parseSocial(String? raw) {
    final map = _payload(raw);
    final requestId = map['requestId']?.toString() ?? '';
    final notifType = map['notifType'] as String? ?? map['type'] as String?;

    switch (notifType) {
      case InboxFcmTypes.friendRequest:
        return FriendRequestVariant(
          requestId: requestId,
          senderId: map['senderId']?.toString() ?? '',
          senderName: map['senderName'] as String?,
          senderAvatar: map['senderAvatar'] as String?,
          senderAvatarId: _optionalString(map['senderAvatarId']),
          senderAvatarVersion: _optionalInt(map['senderAvatarVersion']),
        );
      case InboxFcmTypes.friendRequestAccepted:
        return FriendAcceptedVariant(
          requestId: requestId,
          friendId: map['friendId']?.toString() ?? '',
          friendAvatar: map['senderAvatar'] as String?,
          friendAvatarId: _optionalString(map['senderAvatarId']),
          friendAvatarVersion: _optionalInt(map['senderAvatarVersion']),
        );
      case InboxFcmTypes.friendRequestRejected:
        return FriendRejectedVariant(requestId: requestId);
    }

    if (map.containsKey('senderId')) {
      return FriendRequestVariant(
        requestId: requestId,
        senderId: map['senderId']?.toString() ?? '',
        senderName: map['senderName'] as String?,
        senderAvatar: map['senderAvatar'] as String?,
        senderAvatarId: _optionalString(map['senderAvatarId']),
        senderAvatarVersion: _optionalInt(map['senderAvatarVersion']),
      );
    }
    if (map.containsKey('friendId')) {
      return FriendAcceptedVariant(
        requestId: requestId,
        friendId: map['friendId']?.toString() ?? '',
        friendAvatar: map['senderAvatar'] as String?,
        friendAvatarId: _optionalString(map['senderAvatarId']),
        friendAvatarVersion: _optionalInt(map['senderAvatarVersion']),
      );
    }
    return FriendRejectedVariant(requestId: requestId);
  }

  static NotificationVariant _parseChallenge(String? raw) {
    final map = _payload(raw);
    final routing = GameFcmRouting.fromRaw(map);
    final pvp = PvpInboxPayloadFields.fromMap(map);
    final avatars = map['avatars'];
    var challengerAvatar = pvp.opponentAvatarUrl;
    if (challengerAvatar == null && avatars is Map) {
      challengerAvatar = avatars['challenger_avatar'] as String?;
    }
    challengerAvatar ??= map['challenger_avatar'] as String?;
    return ChallengeVariant(
      challengeId: routing.challengeId ?? pvp.challengeId ?? '',
      challengerId: routing.challengerId ?? pvp.challengerId ?? '',
      sessionId: routing.sessionId ?? pvp.sessionId,
      challengerName: pvp.challengerName,
      challengerAvatar: challengerAvatar,
      challengeDescription: pvp.challengeDescription,
      challengeText: pvp.carryoverText,
    );
  }

  static NotificationVariant _parseChallengeAccepted(String? raw) {
    final map = _payload(raw);
    final routing = GameFcmRouting.fromRaw(map);
    return ChallengeAcceptedVariant(
      sessionId: routing.sessionId ?? '',
      defenderId: routing.defenderId,
      challengeId: routing.challengeId,
      defenderName: map['defender_name'] as String?,
      defenderAvatar: map['defender_avatar'] as String?,
      challengerAvatar: map['challenger_avatar'] as String?,
    );
  }

  static NotificationVariant _parseChallengeTurn(String? raw) {
    final map = _payload(raw);
    final routing = GameFcmRouting.fromRaw(map);
    final roundRaw = map['round'];
    int? round;
    if (roundRaw is int) {
      round = roundRaw;
    } else if (roundRaw is String) {
      round = int.tryParse(roundRaw);
    }
    final avatars = map['avatars'];
    String? challengerAvatar = map['challenger_avatar'] as String?;
    if (challengerAvatar == null && avatars is Map) {
      challengerAvatar = avatars['challenger_avatar'] as String?;
    }
    return ChallengeTurnVariant(
      challengeId: routing.challengeId ?? '',
      sessionId: routing.sessionId,
      phase: map['phase'] as String?,
      round: round,
      previousRoundNarrative: map['narrative'] as String?,
      carryoverText: map['carryover_text'] as String?,
      challengerAvatar: challengerAvatar,
      responderName: map['responder_name'] as String?,
    );
  }

  static NotificationVariant _parseChallengeResult(String? raw) {
    final map = _payload(raw);
    final routing = GameFcmRouting.fromRaw(map);
    final isVictory = pvpLocalOutcomeIsVictory(map) == true;
    return ChallengeResultVariant(
      challengeId: routing.challengeId ?? '',
      sessionId: routing.sessionId,
      isVictory: isVictory,
      narrative: map['narrative'] as String?,
      endingNarrative: map['carryover_text'] as String?,
      taunt: map['taunt'] as String?,
    );
  }

  static NotificationVariant _parseChallengeDeclined(String? raw) {
    final map = normalizePvpInboxPayload(_payload(raw));
    final nested = map['data'];
    final nestedMap = nested is Map
        ? nested.cast<String, dynamic>()
        : const <String, dynamic>{};
    final routing = GameFcmRouting.fromRaw(map);
    final narrative =
        pvpString(map, 'decline_narrative') ??
        pvpString(nestedMap, 'decline_narrative');
    return ChallengeDeclinedVariant(
      challengeId: routing.challengeId ?? pvpString(map, 'challenge_id') ?? '',
      defenderId:
          pvpString(map, 'defender_id') ?? pvpString(nestedMap, 'defender_id'),
      declineNarrative: narrative,
    );
  }

  static NotificationVariant _parseStore(String? raw) {
    final map = _payload(raw);
    if (map['kind'] != 'program_update') {
      return const UnknownVariant();
    }
    return ProgramUpdateVariant(
      programName: map['programName'] as String? ?? 'Unknown App',
      storeId: map['programId'] as String? ?? '',
      newVersion: map['newVersion'] as String? ?? '',
    );
  }
}

// ---------------------------------------------------------------------------
// Concrete variants
// ---------------------------------------------------------------------------

class AssistantVariant extends NotificationVariant {
  const AssistantVariant();
}

/// Daily growth earned — opens Attributes (Growth HUD) on tap.
class GrowthPointsDailyVariant extends NotificationVariant {
  const GrowthPointsDailyVariant();
}

class DeviceVariant extends NotificationVariant {
  final String? details;
  const DeviceVariant({this.details});
}

/// Persisted [genesis_hatch_completed] — opens step 5 (name your avatar).
class GenesisHatchVariant extends NotificationVariant {
  /// Blue meet bubble (`system_response` on hatch FCM / inbox).
  final String meetSystemResponse;

  /// White name prompt (`scenario` on hatch FCM — backend may add later).
  final String? nameScenario;
  final String? imagePath;

  const GenesisHatchVariant({
    required this.meetSystemResponse,
    this.nameScenario,
    this.imagePath,
  });
}

class PvpSilentInboxVariant extends NotificationVariant {
  final String fcmType;
  final String? challengeId;
  final String? sessionId;
  final Map<String, dynamic> payload;

  const PvpSilentInboxVariant({
    required this.fcmType,
    this.challengeId,
    this.sessionId,
    required this.payload,
  });
}

class EncounterVariant extends NotificationVariant {
  final String profileSlug;

  final String? profileName;

  /// Non-combat NPC row (every NPC invite now — classic PvC is removed).
  final bool nonCombat;

  /// FCM `type` when delivered via async game push (`pvc_challenge_received`, …).
  final String? fcmType;

  final String? sessionId;

  final String? challengeDescription;

  /// Short title from wire (`challenge_name` / `encounter_name`).
  final String? challengeName;

  final String? declineText;

  final int? winsNeeded;

  final String npcAvatarUrl;

  const EncounterVariant({
    required this.profileSlug,
    this.profileName,
    this.nonCombat = false,
    this.fcmType,
    this.sessionId,
    this.challengeDescription,
    this.challengeName,
    this.declineText,
    this.winsNeeded,
    this.npcAvatarUrl = AvatarConstants.pvcNpcDefaultAvatarAsset,
  });

  /// True only for an NPC invite (`non_combat`, or the old `pve_start` that
  /// [normalizePveInboxPayload] renames to `pvc_challenge_received`). Saved
  /// refusals (`encounter_conflict`), round results and errors carry the same
  /// profile_slug but must never open the Y/N prompt.
  bool get isNpcInvite =>
      fcmType == GameFcmTypes.nonCombatInvite ||
      fcmType == GameFcmTypes.pveStart ||
      fcmType == GameFcmTypes.pvcChallengeReceived;
}

class FriendRequestVariant extends NotificationVariant {
  final String requestId;
  final String senderId;
  final String? senderName;
  final String? senderAvatar;
  final String? senderAvatarId;
  final int? senderAvatarVersion;

  const FriendRequestVariant({
    required this.requestId,
    required this.senderId,
    this.senderName,
    this.senderAvatar,
    this.senderAvatarId,
    this.senderAvatarVersion,
  });
}

class FriendAcceptedVariant extends NotificationVariant {
  final String requestId;
  final String friendId;
  final String? friendAvatar;
  final String? friendAvatarId;
  final int? friendAvatarVersion;

  const FriendAcceptedVariant({
    required this.requestId,
    required this.friendId,
    this.friendAvatar,
    this.friendAvatarId,
    this.friendAvatarVersion,
  });
}

class FriendRejectedVariant extends NotificationVariant {
  final String requestId;
  const FriendRejectedVariant({required this.requestId});
}

class ChallengeVariant extends NotificationVariant {
  final String challengeId;
  final String challengerId;
  final String? sessionId;
  final String? challengerName;
  final String? challengerAvatar;
  final String? defenderAvatar;
  final String? challengeDescription;
  final String? challengeText;
  const ChallengeVariant({
    required this.challengeId,
    required this.challengerId,
    this.sessionId,
    this.challengerName,
    this.challengerAvatar,
    this.defenderAvatar,
    this.challengeDescription,
    this.challengeText,
  });
}

class ChallengeAcceptedVariant extends NotificationVariant {
  final String sessionId;
  final String? defenderId;
  final String? challengeId;

  /// Display name of the defender — extracted from the payload so the handler
  /// does not have to parse it out of the notification body text.
  final String? defenderName;

  /// Avatar URL of the defender (the player who accepted the challenge).
  final String? defenderAvatar;

  /// Avatar URL of the challenger (the player who sent the challenge).
  final String? challengerAvatar;

  const ChallengeAcceptedVariant({
    required this.sessionId,
    this.defenderId,
    this.challengeId,
    this.defenderName,
    this.defenderAvatar,
    this.challengerAvatar,
  });
}

class ChallengeTurnVariant extends NotificationVariant {
  final String challengeId;
  final String? sessionId;
  final String? phase;
  final int? round;
  final String? previousRoundNarrative;
  final String? initiatorNarrative;
  final String? carryoverText;
  final String? challengerAvatar;
  final String? defenderAvatar;
  final String? responderName;

  /// Full context dict from the last completed round — only present in
  /// `send_round_turn` (the Round N complete → opponent's turn notification).
  /// Null for Phase A (`send_initiator_submitted`) notifications.
  final Map<String, dynamic>? lastRoundContext;

  const ChallengeTurnVariant({
    required this.challengeId,
    this.sessionId,
    this.phase,
    this.round,
    this.previousRoundNarrative,
    this.initiatorNarrative,
    this.carryoverText,
    this.challengerAvatar,
    this.defenderAvatar,
    this.responderName,
    this.lastRoundContext,
  });
}

class ChallengeResultVariant extends NotificationVariant {
  final String challengeId;
  final String? sessionId;

  /// Populated only when parsed from legacy payloads; prefer GET on handle.
  final bool isVictory;

  /// Previous-round narrative shown as a context bubble before the outcome
  /// overlay appears.
  final String? narrative;

  /// Victory or defeat story text shown after the outcome animation.
  final String? endingNarrative;

  /// Taunt shown only for a **loss** — displayed below "You Lose", then fades.
  final String? taunt;

  const ChallengeResultVariant({
    required this.challengeId,
    this.sessionId,
    required this.isVictory,
    this.narrative,
    this.endingNarrative,
    this.taunt,
  });
}

class ChallengeDeclinedVariant extends NotificationVariant {
  final String challengeId;
  final String? defenderId;
  final String? declineNarrative;

  const ChallengeDeclinedVariant({
    this.challengeId = '',
    this.defenderId,
    this.declineNarrative,
  });
}

/// Returned when parsing fails or the combination is unrecognised.
/// The UI renders it with the lightest fallback colour.
class UnknownVariant extends NotificationVariant {
  const UnknownVariant();
}

/// Sent to installers when the creator publishes a new version of an app
/// they have installed from the Store.
///
/// Backend FCM payload:
/// ```json
/// {
///   "kind": "program_update",
///   "programId": "<store-program-id>",
///   "programName": "My App",
///   "newVersion": "1.0.5"
/// }
/// ```
class ProgramUpdateVariant extends NotificationVariant {
  final String programName;
  final String storeId;
  final String newVersion;

  const ProgramUpdateVariant({
    required this.programName,
    required this.storeId,
    required this.newVersion,
  });
}

/// Miniapp job status pushed via FCM (`type: miniapp_job`, `category: miniapp`).
class ProgramRunVariant extends NotificationVariant {
  final String jobRequestId;
  final String programId;
  final String status;
  final String payload;
  final String? error;

  const ProgramRunVariant({
    required this.jobRequestId,
    required this.programId,
    required this.status,
    this.payload = '',
    this.error,
  });
}

/// Store moderation outcome for a creator-owned mini-app.
class ProgramReviewVariant extends NotificationVariant {
  final String programId;
  final String status;
  final String? remark;

  const ProgramReviewVariant({
    required this.programId,
    required this.status,
    this.remark,
  });
}
