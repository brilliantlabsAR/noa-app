import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/core/utils/avatar_cache_key.dart';
import 'package:noa/models/api/user_profile_detail.dart';
import 'package:noa/models/game/pvp_relation.dart';
import 'package:noa/models/user_wave.dart';

/// Relationship status between the searching user and a found user.
enum FriendRequestStatus {
  /// No relationship — show "Add Friend".
  none,

  /// Caller has already sent a request — show "Request Sent" (disabled).
  pendingSent,

  /// The found user sent a request to the caller — show "Accept".
  pendingReceived,

  /// Already friends — show "Friends ✓" (disabled).
  friends,
}

/// A user returned from discover / leaderboard / map presence APIs.
class FriendSearchUser {
  final String userId;
  final String username;
  final String? name;
  final String? avatar;

  /// Stable avatar identity for [NoaAvatar] cache (`avatarId@version`).
  final String? avatarId;
  final int? avatarVersion;

  /// NPC pins only: signed URL of the 256 px portrait (`avatar_thumb`). Null
  /// when the server has no small copy of the picture [avatar] shows.
  final String? avatarThumb;

  /// Bucket path of [avatarThumb] (`avatar_thumb_id`), stable across re-signs.
  final String? avatarThumbId;

  /// The player's own freed shadow whose picture is still being drawn
  /// (`origin: shadow`, `generation_status: pending`): its `shadow_id`, so the
  /// pin draws the shadow shape until `player_npc_pin_ready`.
  final String? pendingShadowId;

  /// Soft character/avatar key from game APIs.
  final String? avatarName;
  final String? requestStatus;
  final double? latitude;
  final double? longitude;

  /// Soft Growth points when present on discovery/leaderboard payloads.
  final double? growth;

  final bool isGenesisCompleted;
  final int genesisOnboardingStep;
  final int challengeCount;

  /// Has a live post right now (`hasLivePost` / `has_live_post` on map
  /// users): their face leads Global piles, even ahead of friends.
  final bool hasLivePost;

  /// Server per-viewer PvP state (`pvp.state`: `your_turn`, `waiting`, …) when
  /// the gateway / game service sent one. Null on legacy payloads.
  final String? pvpState;

  /// The full per-viewer `pvp` object as a relation (challenge id, whose turn)
  /// — lets the app know a friend's live match right after a restart.
  /// Runtime only: not saved by [toJson] and not part of equality.
  final PvpRelation? pvpRelation;

  /// Optional world/friends rank from leaderboard API (`rank`, `worldRank`, …).
  final int? rank;

  /// Soft win/loss for leaderboard UI.
  final int? wins;
  final int? losses;

  /// True when this row is an NPC (soft API).
  final bool isNpc;

  /// A player made this NPC (`is_user_created` on its map pin). Only these
  /// can be reported; built-in NPCs are not user content.
  final bool isUserCreatedNpc;

  /// The player who made this NPC (`created_by_user_id` on its pin). Null for
  /// a built-in NPC, and when the server keeps the creator private.
  final String? npcCreatorId;

  /// Incoming friend-request row id for `POST /api/friends/request/{id}/respond/`.
  final String? friendRequestId;

  /// NPC pin state from the server (map row builder, 2026-10-07): the NPC has
  /// come to the player (open challenge) until this time (UTC). Null when no
  /// challenge is open.
  final DateTime? npcChallengeExpiresAt;

  /// NPC pin state: an encounter with this NPC is live ([npcActiveSessionId]).
  final bool npcEncounterActive;
  final String? npcActiveSessionId;

  /// Row version (epoch ms, server build time). A row equal to or older than
  /// the one held is dropped.
  final int? updatedAt;

  /// Whether the viewer can wave 👋 at this player (`wave` on the profile
  /// read only). Runtime only: not saved and not part of equality.
  final UserWaveState? wave;

  const FriendSearchUser({
    required this.userId,
    required this.username,
    this.name,
    this.avatar,
    this.avatarId,
    this.avatarVersion,
    this.avatarThumb,
    this.avatarThumbId,
    this.pendingShadowId,
    this.avatarName,
    this.requestStatus,
    this.friendRequestId,
    this.latitude,
    this.longitude,
    this.growth,
    this.isGenesisCompleted = false,
    this.genesisOnboardingStep = 0,
    this.challengeCount = 0,
    this.hasLivePost = false,
    this.pvpState,
    this.pvpRelation,
    this.rank,
    this.wins,
    this.losses,
    this.isNpc = false,
    this.isUserCreatedNpc = false,
    this.npcCreatorId,
    this.npcChallengeExpiresAt,
    this.npcEncounterActive = false,
    this.npcActiveSessionId,
    this.updatedAt,
    this.wave,
  });

  /// The NPC's challenge to the player is open at [now].
  bool npcChallengeOpenAt(DateTime now) {
    final until = npcChallengeExpiresAt;
    return until != null && now.toUtc().isBefore(until);
  }

  /// The map (!) on an NPC: it has come to the player (open challenge) or an
  /// encounter with it is live — both straight from the server's pin.
  bool npcHasNudgeAt(DateTime now) =>
      npcEncounterActive || npcChallengeOpenAt(now);

  String get displayName => UserProfileDetail.displayNameFrom(name);

  /// Stable cache key `avatarId@version` for [NoaAvatar].
  String? get avatarCacheKey => buildAvatarCacheKey(avatarId, avatarVersion);

  /// `GET /api/users/` `requestStatus` values: `none`, `pending_sent`,
  /// `pending_received`, `accepted`.
  FriendRequestStatus get relationship {
    switch (requestStatus) {
      case 'pending_sent':
        return FriendRequestStatus.pendingSent;
      case 'pending_received':
        return FriendRequestStatus.pendingReceived;
      case 'accepted':
        return FriendRequestStatus.friends;
      case 'none':
      default:
        return FriendRequestStatus.none;
    }
  }

  /// Local cache patch — uses the same strings as the users API.
  FriendSearchUser withRelationship(
    FriendRequestStatus status, {
    String? friendRequestId,
    bool clearFriendRequestId = false,
    String? name,
    String? avatar,
    String? avatarId,
    int? avatarVersion,
  }) {
    final String statusValue = switch (status) {
      FriendRequestStatus.none => 'none',
      FriendRequestStatus.pendingSent => 'pending_sent',
      FriendRequestStatus.pendingReceived => 'pending_received',
      FriendRequestStatus.friends => 'accepted',
    };
    final trimmedName = name?.trim();
    final trimmedAvatar = avatar?.trim();
    final trimmedAvatarId = avatarId?.trim();
    final resolvedRequestId = clearFriendRequestId
        ? null
        : (friendRequestId ?? this.friendRequestId);
    return FriendSearchUser(
      userId: userId,
      username: username,
      name: (trimmedName != null && trimmedName.isNotEmpty)
          ? trimmedName
          : this.name,
      avatar: (trimmedAvatar != null && trimmedAvatar.isNotEmpty)
          ? trimmedAvatar
          : this.avatar,
      avatarId: (trimmedAvatarId != null && trimmedAvatarId.isNotEmpty)
          ? trimmedAvatarId
          : this.avatarId,
      avatarVersion: avatarVersion ?? this.avatarVersion,
      avatarThumb: avatarThumb,
      avatarThumbId: avatarThumbId,
      pendingShadowId: pendingShadowId,
      avatarName: avatarName,
      requestStatus: statusValue,
      latitude: latitude,
      longitude: longitude,
      growth: growth,
      isGenesisCompleted: isGenesisCompleted,
      genesisOnboardingStep: genesisOnboardingStep,
      challengeCount: challengeCount,
      hasLivePost: hasLivePost,
      pvpState: pvpState,
      pvpRelation: pvpRelation,
      rank: rank,
      wins: wins,
      losses: losses,
      isNpc: isNpc,
      isUserCreatedNpc: isUserCreatedNpc,
      npcCreatorId: npcCreatorId,
      friendRequestId: resolvedRequestId,
      npcChallengeExpiresAt: npcChallengeExpiresAt,
      npcEncounterActive: npcEncounterActive,
      npcActiveSessionId: npcActiveSessionId,
      updatedAt: updatedAt,
    );
  }

  FriendSearchUser withChallengeCount(int count) {
    final next = count < 0 ? 0 : count;
    if (next == challengeCount) {
      return this;
    }
    return FriendSearchUser(
      userId: userId,
      username: username,
      name: name,
      avatar: avatar,
      avatarId: avatarId,
      avatarVersion: avatarVersion,
      avatarThumb: avatarThumb,
      avatarThumbId: avatarThumbId,
      pendingShadowId: pendingShadowId,
      avatarName: avatarName,
      requestStatus: requestStatus,
      friendRequestId: friendRequestId,
      latitude: latitude,
      longitude: longitude,
      growth: growth,
      isGenesisCompleted: isGenesisCompleted,
      genesisOnboardingStep: genesisOnboardingStep,
      challengeCount: next,
      hasLivePost: hasLivePost,
      pvpState: pvpState,
      pvpRelation: pvpRelation,
      rank: rank,
      wins: wins,
      losses: losses,
      isNpc: isNpc,
      isUserCreatedNpc: isUserCreatedNpc,
      npcCreatorId: npcCreatorId,
      npcChallengeExpiresAt: npcChallengeExpiresAt,
      npcEncounterActive: npcEncounterActive,
      npcActiveSessionId: npcActiveSessionId,
      updatedAt: updatedAt,
    );
  }

  /// Lean JSON for [MapPresenceStore] MMKV — map pin fields only.
  Map<String, dynamic> toPresenceJson() => {
    'userId': userId,
    'username': username,
    if (name != null) 'name': name,
    if (avatar != null) 'avatar': avatar,
    if (avatarId != null) 'avatarId': avatarId,
    if (avatarVersion != null) 'avatarVersion': avatarVersion,
    if (avatarThumb != null) 'avatar_thumb': avatarThumb,
    if (avatarThumbId != null) 'avatar_thumb_id': avatarThumbId,
    if (pendingShadowId != null) ...{
      'origin': 'shadow',
      'shadow_id': pendingShadowId,
      'generation_status': 'pending',
    },
    if (avatarName != null) 'avatarName': avatarName,
    if (requestStatus != null) 'requestStatus': requestStatus,
    if (friendRequestId != null) 'friendRequestId': friendRequestId,
    if (latitude != null) 'latitude': latitude,
    if (longitude != null) 'longitude': longitude,
    if (growth != null) 'growth': growth,
    'isGenesisCompleted': isGenesisCompleted,
    'genesisOnboardingStep': genesisOnboardingStep,
    'challengeCount': challengeCount,
    if (hasLivePost) 'hasLivePost': true,
    if (pvpState != null) 'pvpState': pvpState,
    if (rank != null) 'rank': rank,
    if (wins != null) 'wins': wins,
    if (losses != null) 'losses': losses,
    'isNpc': isNpc,
    if (isUserCreatedNpc) 'is_user_created': true,
    if (npcCreatorId != null) 'created_by_user_id': npcCreatorId,
    if (npcChallengeExpiresAt != null)
      'challenge_expires_at': npcChallengeExpiresAt!.toIso8601String(),
    if (npcEncounterActive) 'encounter_active': true,
    if (npcActiveSessionId != null) 'active_session_id': npcActiveSessionId,
    if (updatedAt != null) 'updated_at': updatedAt,
  };

  /// Map-relevant fields — skip MMKV write when equal.
  bool presenceEquals(FriendSearchUser other) {
    return userId == other.userId &&
        username == other.username &&
        name == other.name &&
        avatar == other.avatar &&
        avatarId == other.avatarId &&
        avatarVersion == other.avatarVersion &&
        avatarThumb == other.avatarThumb &&
        avatarThumbId == other.avatarThumbId &&
        pendingShadowId == other.pendingShadowId &&
        avatarName == other.avatarName &&
        requestStatus == other.requestStatus &&
        friendRequestId == other.friendRequestId &&
        latitude == other.latitude &&
        longitude == other.longitude &&
        growth == other.growth &&
        isGenesisCompleted == other.isGenesisCompleted &&
        genesisOnboardingStep == other.genesisOnboardingStep &&
        challengeCount == other.challengeCount &&
        hasLivePost == other.hasLivePost &&
        pvpState == other.pvpState &&
        rank == other.rank &&
        wins == other.wins &&
        losses == other.losses &&
        isNpc == other.isNpc &&
        isUserCreatedNpc == other.isUserCreatedNpc &&
        npcCreatorId == other.npcCreatorId &&
        npcChallengeExpiresAt == other.npcChallengeExpiresAt &&
        npcEncounterActive == other.npcEncounterActive &&
        npcActiveSessionId == other.npcActiveSessionId;
  }

  /// Soft-refresh identity — ignores rotating signed [avatar] URLs.
  ///
  /// Global WS re-signs avatar URLs every hour; comparing full URLs falsely
  /// forces a bucket clear (empty flash) on every Global refetch.
  bool presenceIdentityEquals(FriendSearchUser other) {
    return userId == other.userId &&
        username == other.username &&
        name == other.name &&
        avatarId == other.avatarId &&
        avatarVersion == other.avatarVersion &&
        avatarThumbId == other.avatarThumbId &&
        pendingShadowId == other.pendingShadowId &&
        avatarName == other.avatarName &&
        requestStatus == other.requestStatus &&
        friendRequestId == other.friendRequestId &&
        latitude == other.latitude &&
        longitude == other.longitude &&
        growth == other.growth &&
        isGenesisCompleted == other.isGenesisCompleted &&
        genesisOnboardingStep == other.genesisOnboardingStep &&
        challengeCount == other.challengeCount &&
        pvpState == other.pvpState &&
        rank == other.rank &&
        wins == other.wins &&
        losses == other.losses &&
        isNpc == other.isNpc &&
        npcCreatorId == other.npcCreatorId;
  }

  /// Local WS is mostly snake_case; global/map is camelCase. Count may be a
  /// string. Missing / unparsable → 0 (no nudge).
  static int _parseChallengeCount(Map<String, dynamic> json) {
    final raw = json['challengeCount'] ?? json['challenge_count'];
    int parsed = 0;
    if (raw is num) {
      parsed = raw.toInt();
    } else if (raw != null) {
      parsed = int.tryParse(raw.toString().trim()) ?? 0;
    }
    if (parsed < 0) {
      return 0;
    }
    return parsed;
  }

  factory FriendSearchUser.fromJson(Map<String, dynamic> json) {
    final loc = json['location'] as Map<String, dynamic>?;
    final lat =
        (loc?['latitude'] as num?)?.toDouble() ??
        (loc?['lat'] as num?)?.toDouble() ??
        (json['latitude'] as num?)?.toDouble() ??
        (json['lat'] as num?)?.toDouble();
    final lng =
        (loc?['longitude'] as num?)?.toDouble() ??
        (loc?['long'] as num?)?.toDouble() ??
        (loc?['lng'] as num?)?.toDouble() ??
        (json['longitude'] as num?)?.toDouble() ??
        (json['long'] as num?)?.toDouble() ??
        (json['lng'] as num?)?.toDouble();

    final genesisStep = json['genesisOnboardingStep'];
    int parsedGenesisStep = 0;
    if (genesisStep is num) {
      parsedGenesisStep = genesisStep.toInt().clamp(
        0,
        AvatarConstants.maxEmbryoStageAssetIndex,
      );
    }

    final growthRaw = json['growth'];
    final growth = growthRaw is num ? growthRaw.toDouble() : null;

    final challengeCount = _parseChallengeCount(json);
    final pvpRaw = json['pvp'];
    final pvpStateRaw = pvpRaw is Map ? pvpRaw['state'] : json['pvpState'];
    final pvpStateText = pvpStateRaw?.toString().trim() ?? '';
    final pvpState = pvpStateText.isEmpty ? null : pvpStateText;
    final pvpRelation = pvpRaw is Map
        ? PvpRelation.fromPvpObject(Map<String, dynamic>.from(pvpRaw))
        : null;

    final rankRaw = json['rank'];
    final rank = rankRaw is num ? rankRaw.toInt() : null;

    final winsRaw = json['wins'] ?? json['win'];
    final lossesRaw = json['losses'] ?? json['loss'];
    final wins = winsRaw is num ? winsRaw.toInt() : null;
    final losses = lossesRaw is num ? lossesRaw.toInt() : null;

    final isNpc = json['is_npc'] == true || json['isNpc'] == true;
    final isUserCreatedNpc = isNpc && _isTruthy(json['is_user_created']);

    final requestIdRaw =
        json['requestId'] ?? json['request_id'] ?? json['friendRequestId'];

    final userId =
        (json['userId'] as String?)?.trim() ??
        (json['user_id'] as String?)?.trim() ??
        (json['id'] as String?)?.trim() ??
        '';

    final username = (json['username'] as String?)?.trim() ?? '';
    // Soft local NPC placements use snake_case `avatar_name`.
    final avatarName =
        (json['avatarName'] as String?)?.trim() ??
        (json['avatar_name'] as String?)?.trim();
    final avatar = json['avatar'] as String?;

    // Local WS (narrative) uses snake_case; global/map (noaapi) uses camelCase.
    final avatarIdRaw = json['avatarId'] ?? json['avatar_id'];
    final avatarId = avatarIdRaw?.toString().trim();
    final resolvedAvatarId = (avatarId != null && avatarId.isNotEmpty)
        ? avatarId
        : null;

    final avatarVersionRaw = json['avatarVersion'] ?? json['avatar_version'];
    int? avatarVersion;
    if (avatarVersionRaw is num) {
      avatarVersion = avatarVersionRaw.toInt();
    } else if (avatarVersionRaw != null) {
      avatarVersion = int.tryParse(avatarVersionRaw.toString());
    }

    return FriendSearchUser(
      userId: userId,
      username: username.isNotEmpty ? username : (avatarName ?? ''),
      name: json['name'] as String?,
      avatar: avatar,
      avatarId: resolvedAvatarId,
      avatarVersion: avatarVersion,
      avatarThumb: _nonEmptyString(json['avatar_thumb'] ?? json['avatarThumb']),
      avatarThumbId: _nonEmptyString(
        json['avatar_thumb_id'] ?? json['avatarThumbId'],
      ),
      pendingShadowId:
          json['origin'] == 'shadow' && json['generation_status'] == 'pending'
          ? _nonEmptyString(json['shadow_id'])
          : null,
      avatarName: avatarName,
      requestStatus: json['requestStatus'] as String?,
      latitude: lat,
      longitude: lng,
      growth: growth,
      isGenesisCompleted: json['isGenesisCompleted'] as bool? ?? false,
      genesisOnboardingStep: parsedGenesisStep,
      challengeCount: challengeCount,
      hasLivePost: json['hasLivePost'] == true || json['has_live_post'] == true,
      pvpState: pvpState,
      pvpRelation: pvpRelation,
      rank: rank,
      wins: wins,
      losses: losses,
      isNpc: isNpc,
      isUserCreatedNpc: isUserCreatedNpc,
      npcCreatorId: isUserCreatedNpc
          ? _nonEmptyString(json['created_by_user_id'])
          : null,
      friendRequestId: requestIdRaw?.toString(),
      npcChallengeExpiresAt: _parseNpcChallengeExpiresAt(json),
      npcEncounterActive: _isTruthy(json['encounter_active']),
      npcActiveSessionId: _nonEmptyString(json['active_session_id']),
      updatedAt: _parseUpdatedAt(json['updated_at']),
      wave: UserWaveState.tryParse(json['wave']),
    );
  }

  /// `challenge_expires_at` only counts while `open_challenge` is not false
  /// (saved rows carry the time alone).
  static DateTime? _parseNpcChallengeExpiresAt(Map<String, dynamic> json) {
    final open = json['open_challenge'];
    if (open != null && !_isTruthy(open)) {
      return null;
    }
    final raw = _nonEmptyString(json['challenge_expires_at']);
    return raw == null ? null : DateTime.tryParse(raw)?.toUtc();
  }

  /// Socket sends a bool; the FCM data copy sends every value as a string.
  static bool _isTruthy(Object? value) {
    if (value is bool) {
      return value;
    }
    final text = value?.toString().trim().toLowerCase() ?? '';
    return text == 'true' || text == '1';
  }

  static String? _nonEmptyString(Object? value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  /// Epoch ms; a non-number (e.g. an ISO time on another row type) is ignored.
  static int? _parseUpdatedAt(Object? value) {
    if (value is num) {
      return value.toInt();
    }
    return int.tryParse(value?.toString().trim() ?? '');
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FriendSearchUser && other.userId == userId;

  @override
  int get hashCode => userId.hashCode;
}
