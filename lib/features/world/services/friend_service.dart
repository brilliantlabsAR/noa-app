import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/rate_limit.dart';
import 'package:noa/core/api/repositories/friends_repository.dart';
import 'package:noa/core/utils/avatar_cache_key.dart';
import 'package:noa/models/api/friend_stats_detail.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/services/friends/local_friend_actions.dart';
import 'package:noa/services/realtime/game_realtime_query_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// FriendProfileData — unified view-model for the profile overlay
// ─────────────────────────────────────────────────────────────────────────────

/// Unified profile data passed to [FriendProfileOverlay] and the
/// challenge wizard (via [challengeWizardProvider]) regardless of whether
/// the source was a [FriendLocation] (map) or [FriendSearchUser] (search results).
class FriendProfileData {
  final String userId;
  final String name;
  final String? avatarUrl;
  final String? avatarId;
  final int? avatarVersion;
  final FriendRequestStatus relationship;

  /// Challenge ID for a PvP challenge that this friend sent TO the current user.
  final String? incomingChallengeId;

  /// The text/description of the incoming challenge, shown in the Y/N prompt.
  final String? incomingChallengeText;

  /// Friend-request id for [FriendRequestStatus.pendingReceived] (not a PvP id).
  final String? friendRequestId;

  /// Raw `lastChallengeData` from stats API — same shape as inbox / FCM payloads.
  final Map<String, dynamic>? lastChallengeDataRaw;

  /// Friend's quote/tagline — shown on their profile when they are a friend.
  /// Null for non-friends (display as censored placeholder instead).
  final String? quote;

  /// Friend's current game level — shown on their profile when a friend.
  /// Null for non-friends (display as '??' instead).
  final int? level;

  final bool isGenesisCompleted;
  final int genesisOnboardingStep;
  final FriendLastChallengePreview? lastChallenge;

  /// Set when the card is for a map NPC: the marker it was opened from
  /// (position, slug, invite badge) — the card offers Talk and Report only.
  final FriendLocation? npc;

  /// Friend card sections from the stats response (the friend's own
  /// Attributes values); null hides that section.
  final double? pointsIntoCurrentLevel;
  final double? growthPointsToNextLevel;
  final String? characterBio;
  final List<FriendNpcSummary>? npcs;

  bool get isNpc => npc != null;

  const FriendProfileData({
    required this.userId,
    required this.name,
    this.avatarUrl,
    this.avatarId,
    this.avatarVersion,
    required this.relationship,
    this.incomingChallengeId,
    this.incomingChallengeText,
    this.friendRequestId,
    this.lastChallengeDataRaw,
    this.quote,
    this.level,
    this.isGenesisCompleted = true,
    this.genesisOnboardingStep = 0,
    this.lastChallenge,
    this.npc,
    this.pointsIntoCurrentLevel,
    this.growthPointsToNextLevel,
    this.characterBio,
    this.npcs,
  });

  String? get avatarCacheKey => buildAvatarCacheKey(avatarId, avatarVersion);

  FriendProfileData copyWith({
    String? name,
    String? avatarUrl,
    String? avatarId,
    int? avatarVersion,
    FriendRequestStatus? relationship,
    bool? isGenesisCompleted,
    int? genesisOnboardingStep,
    String? quote,
    int? level,
    String? incomingChallengeId,
    String? incomingChallengeText,
    String? friendRequestId,
    Map<String, dynamic>? lastChallengeDataRaw,
    FriendLastChallengePreview? lastChallenge,
    bool clearLastChallenge = false,
    bool clearLastChallengeDataRaw = false,
    bool clearIncomingChallenge = false,
    bool clearFriendRequestId = false,
    FriendLocation? npc,
    double? pointsIntoCurrentLevel,
    double? growthPointsToNextLevel,
    String? characterBio,
    List<FriendNpcSummary>? npcs,
  }) {
    return FriendProfileData(
      userId: userId,
      name: name ?? this.name,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      avatarId: avatarId ?? this.avatarId,
      avatarVersion: avatarVersion ?? this.avatarVersion,
      relationship: relationship ?? this.relationship,
      isGenesisCompleted: isGenesisCompleted ?? this.isGenesisCompleted,
      genesisOnboardingStep:
          genesisOnboardingStep ?? this.genesisOnboardingStep,
      incomingChallengeId: clearIncomingChallenge
          ? null
          : (incomingChallengeId ?? this.incomingChallengeId),
      incomingChallengeText: clearIncomingChallenge
          ? null
          : (incomingChallengeText ?? this.incomingChallengeText),
      friendRequestId: clearFriendRequestId
          ? null
          : (friendRequestId ?? this.friendRequestId),
      lastChallengeDataRaw: clearLastChallengeDataRaw
          ? null
          : (lastChallengeDataRaw ?? this.lastChallengeDataRaw),
      quote: quote ?? this.quote,
      level: level ?? this.level,
      lastChallenge: clearLastChallenge
          ? null
          : (lastChallenge ?? this.lastChallenge),
      npc: npc ?? this.npc,
      pointsIntoCurrentLevel:
          pointsIntoCurrentLevel ?? this.pointsIntoCurrentLevel,
      growthPointsToNextLevel:
          growthPointsToNextLevel ?? this.growthPointsToNextLevel,
      characterBio: characterBio ?? this.characterBio,
      npcs: npcs ?? this.npcs,
    );
  }

  factory FriendProfileData.fromFriendLocation(FriendLocation f) =>
      FriendProfileData(
        userId: f.userId,
        name: f.name,
        avatarUrl: f.avatar,
        avatarId: f.avatarId,
        avatarVersion: f.avatarVersion,
        relationship: f.relationship,
        incomingChallengeId: f.pendingChallengeId,
        incomingChallengeText: f.lastChallengeText,
        friendRequestId: f.friendRequestId,
        quote: f.quote,
        level: f.level,
        isGenesisCompleted: f.isGenesisCompleted,
        genesisOnboardingStep: f.genesisOnboardingStep,
        npc: f.isNpc ? f : null,
      );

  factory FriendProfileData.fromSearchUser(FriendSearchUser u) =>
      FriendProfileData(
        userId: u.userId,
        name: u.displayName,
        avatarUrl: u.avatar,
        avatarId: u.avatarId,
        avatarVersion: u.avatarVersion,
        relationship: u.relationship,
        friendRequestId: u.friendRequestId,
        isGenesisCompleted: u.isGenesisCompleted,
        genesisOnboardingStep: u.genesisOnboardingStep,
      );

  /// Soft-merge after `GET /api/users/{id}/` while the overlay stays open.
  ///
  /// Keeps map/search fields when the detail payload omits them (empty avatar)
  /// so the card never blanks while refreshing.
  static FriendProfileData mergeFromSearchUser(
    FriendProfileData base,
    FriendSearchUser user,
  ) {
    final apiAvatar = user.avatar?.trim();
    final apiName = user.displayName.trim();
    return base.copyWith(
      name: apiName.isNotEmpty ? apiName : base.name,
      avatarUrl: (apiAvatar != null && apiAvatar.isNotEmpty)
          ? apiAvatar
          : base.avatarUrl,
      avatarId: user.avatarId ?? base.avatarId,
      avatarVersion: user.avatarVersion ?? base.avatarVersion,
      relationship: user.relationship,
      friendRequestId: user.friendRequestId ?? base.friendRequestId,
      isGenesisCompleted: user.isGenesisCompleted,
      genesisOnboardingStep: user.genesisOnboardingStep,
    );
  }

  static FriendProfileData mergeStats(
    FriendProfileData base,
    FriendStatsDetail detail,
  ) {
    final last = detail.lastChallenge;
    return base.copyWith(
      quote: detail.quote.isNotEmpty ? detail.quote : base.quote,
      level: detail.level > 0 ? detail.level : base.level,
      lastChallenge: last,
      lastChallengeDataRaw:
          detail.lastChallengeDataRaw ?? base.lastChallengeDataRaw,
      incomingChallengeId: last?.challengeId ?? base.incomingChallengeId,
      incomingChallengeText: last?.displayText ?? base.incomingChallengeText,
      pointsIntoCurrentLevel: detail.pointsIntoCurrentLevel,
      growthPointsToNextLevel: detail.growthPointsToNextLevel,
      characterBio: detail.characterBio,
      npcs: detail.npcs,
    );
  }
}

/// Exception thrown when FriendService operations fail.
/// What to tell the player when a friend request fails. noaapi answers
/// `{"error": "blocked"}` (403) when either side blocked the other; the
/// copy never says who blocked whom.
String friendRequestFailureMessage(Object error) {
  if (error is FriendServiceException) {
    final message = error.message.trim().toLowerCase();
    if (error.statusCode == 403 || message == 'blocked') {
      return "You can't add this person.";
    }
    if (error.statusCode == 409 || message == 'already_friends') {
      return "You're already friends.";
    }
  }
  return "Couldn't send the friend request. Please try again.";
}

class FriendServiceException implements Exception {
  final String message;
  final int? statusCode;

  const FriendServiceException(this.message, {this.statusCode});

  @override
  String toString() {
    final status = statusCode != null ? ' (HTTP $statusCode)' : '';
    return 'FriendServiceException$status: $message';
  }
}

/// Social graph and location via game HTTP + realtime WS fallbacks.
class FriendService {
  final FriendsRepository _repository;
  final Ref _ref;
  static final _log = Logger('FriendService');

  FriendService(this._repository, this._ref);

  GameRealtimeQueryService get _wsQueries =>
      _ref.read(gameRealtimeQueryServiceProvider);

  Future<FriendSearchUser> fetchDiscoverUser(String userId) async {
    try {
      return await _repository.fetchDiscoverUser(userId);
    } catch (e, st) {
      _log.warning('fetchDiscoverUser failed', e, st);
      throw FriendServiceException(e.toString());
    }
  }

  Future<String> sendFriendRequest(String receiverId) async {
    try {
      return await _repository.sendFriendRequest(receiverId);
    } catch (e, st) {
      _log.warning('sendFriendRequest failed', e, st);
      throw FriendServiceException(
        e is ApiException ? e.message : e.toString(),
        statusCode: e is ApiException ? e.statusCode : null,
      );
    }
  }

  Future<void> acceptFriendRequest(String requestId) async {
    // Before the call: the server's `friend_request_accepted` echo (worded
    // for the requester) can land before the response; the accepter must
    // not see it as a toast, whichever screen accepted.
    LocalFriendActions.noteAccepted(requestId);
    try {
      await _repository.acceptFriendRequest(requestId);
    } catch (e, st) {
      if (_isAlreadyResolvedFriendRequest(e)) {
        _log.info('acceptFriendRequest: already resolved ($requestId)');
        return;
      }
      _log.warning('acceptFriendRequest failed', e, st);
      throw FriendServiceException(
        e.toString(),
        statusCode: e is ApiException ? e.statusCode : null,
      );
    }
  }

  Future<void> rejectFriendRequest(String requestId) async {
    try {
      await _repository.rejectFriendRequest(requestId);
    } catch (e, st) {
      if (_isAlreadyResolvedFriendRequest(e)) {
        _log.info('rejectFriendRequest: already resolved ($requestId)');
        return;
      }
      _log.warning('rejectFriendRequest failed', e, st);
      throw FriendServiceException(
        e.toString(),
        statusCode: e is ApiException ? e.statusCode : null,
      );
    }
  }

  Future<void> cancelFriendRequest(String requestId) async {
    try {
      await _repository.cancelFriendRequest(requestId);
    } catch (e, st) {
      if (_isAlreadyResolvedFriendRequest(e)) {
        _log.info('cancelFriendRequest: already resolved ($requestId)');
        return;
      }
      _log.warning('cancelFriendRequest failed', e, st);
      throw FriendServiceException(
        e.toString(),
        statusCode: e is ApiException ? e.statusCode : null,
      );
    }
  }

  /// 409 `request_not_pending` — already accepted/rejected elsewhere.
  bool _isAlreadyResolvedFriendRequest(Object e) {
    if (e is! ApiException) {
      return false;
    }
    final code = (e.errorCode ?? '').toLowerCase();
    if (code == 'request_not_pending') {
      return true;
    }
    return e.statusCode == 409 &&
        e.message.toLowerCase().contains('request_not_pending');
  }

  Future<void> friendAction(
    String userId,
    String action, {
    String? reason,
  }) async {
    try {
      await _repository.friendAction(
        userId: userId,
        action: action,
        reason: reason,
      );
    } catch (e, st) {
      _log.warning('friendAction failed', e, st);
      throw FriendServiceException(e.toString());
    }
  }

  Future<void> updateLocation(double latitude, double longitude) async {
    try {
      await _repository.updateLocation(latitude, longitude);
    } catch (e, st) {
      _log.fine('updateLocation failed (non-fatal)', e, st);
    }
  }

  Future<FriendStatsDetail> fetchFriendStats(String friendId) async {
    try {
      return await _repository.fetchFriendStats(friendId);
    } catch (e, st) {
      _log.warning('fetchFriendStats failed', e, st);
      throw FriendServiceException(e.toString());
    }
  }

  /// Search: `GET /api/game/users/search/`, WS `users.search` fallback.
  Future<List<FriendSearchUser>> searchGameUsers(String query) async {
    try {
      return await _repository.searchGameUsers(query);
    } catch (e, st) {
      if (isRateLimited(e)) {
        // The socket search shares this limit: trying it would only use up
        // more of it. The caller keeps its results and tries again later.
        rethrow;
      }
      _log.fine('HTTP search failed — WS fallback', e, st);
      try {
        return await _wsQueries.searchUsers(query);
      } catch (wsError, wsSt) {
        _log.warning('Search HTTP+WS failed', wsError, wsSt);
        rethrow;
      }
    }
  }
}

final friendServiceProvider = Provider<FriendService>((ref) {
  return FriendService(ref.watch(friendsRepositoryProvider), ref);
});

// ─────────────────────────────────────────────────────────────────────────────
// Friend Location model
// ─────────────────────────────────────────────────────────────────────────────

/// A user with optional real-time location data and PvP challenge state.
///
/// Used for ALL users on the map — both friends and non-friends.
class FriendLocation {
  final String userId;
  final String name;
  final String? avatar;
  final String? avatarId;
  final int? avatarVersion;

  /// NPC pins only: 256 px portrait for the map pin; [avatar] stays full size
  /// for the profile card. See [FriendSearchUser.avatarThumb].
  final String? avatarThumb;
  final String? avatarThumbId;

  /// See [FriendSearchUser.pendingShadowId].
  final String? pendingShadowId;
  final double latitude;
  final double longitude;
  final bool isActive;

  /// Relationship between the current user and this user.
  /// Defaults to [FriendRequestStatus.friends] for backwards compatibility
  /// with users sourced from the friends-only list.
  final FriendRequestStatus relationship;

  /// Pending challenge text sent by this friend (defender sees this).
  final String? lastChallengeText;

  /// Challenge ID needed to accept / decline via `/challenge/respond`.
  final String? pendingChallengeId;

  /// Session challenge nudge (0/1 from WS). Map `!` uses this, not inbox.
  final int challengeCount;

  /// Has a live post right now: leads Global piles, even ahead of friends.
  final bool hasLivePost;

  /// Legacy unread inbox field — must not drive the map nudge.
  final int notificationCount;

  /// Friend's quote/tagline shown on their profile card.
  /// Optional — backend may omit it; UI falls back to empty string.
  final String? quote;

  /// Friend's current game level shown on their profile card.
  /// Optional — backend may omit it; UI displays 'Lv ??' when null.
  final int? level;

  final bool isGenesisCompleted;
  final int genesisOnboardingStep;

  final String? friendRequestId;

  /// Soft Growth field (replaces XP in UI when present).
  final double? growth;

  /// Optional world/friends rank from soft map API.
  final int? rank;

  /// Soft win/loss for map UI.
  final int? wins;
  final int? losses;

  /// True when this row is an NPC (soft API).
  final bool isNpc;

  /// A player made this NPC; only these can be reported.
  final bool isUserCreatedNpc;

  /// The player who made this NPC; null when built-in or kept private.
  final String? npcCreatorId;

  /// PvE `profile_slug` (e.g. milton). Map NPCs send this as username,
  /// not as the UUID in user_id.
  final String? profileSlug;

  const FriendLocation({
    required this.userId,
    required this.name,
    this.avatar,
    this.avatarId,
    this.avatarVersion,
    this.avatarThumb,
    this.avatarThumbId,
    this.pendingShadowId,
    required this.latitude,
    required this.longitude,
    this.isActive = false,
    this.relationship = FriendRequestStatus.friends,
    this.lastChallengeText,
    this.pendingChallengeId,
    this.challengeCount = 0,
    this.hasLivePost = false,
    this.notificationCount = 0,
    this.quote,
    this.level,
    this.isGenesisCompleted = false,
    this.genesisOnboardingStep = 0,
    this.friendRequestId,
    this.growth,
    this.rank,
    this.wins,
    this.losses,
    this.isNpc = false,
    this.isUserCreatedNpc = false,
    this.npcCreatorId,
    this.profileSlug,
  });

  String? get avatarCacheKey => buildAvatarCacheKey(avatarId, avatarVersion);

  /// Paint-only shift used by Global declutter. Does not change server GPS.
  FriendLocation movedTo({required double lat, required double lng}) {
    return FriendLocation(
      userId: userId,
      name: name,
      avatar: avatar,
      avatarId: avatarId,
      avatarVersion: avatarVersion,
      avatarThumb: avatarThumb,
      avatarThumbId: avatarThumbId,
      pendingShadowId: pendingShadowId,
      latitude: lat,
      longitude: lng,
      isActive: isActive,
      relationship: relationship,
      lastChallengeText: lastChallengeText,
      pendingChallengeId: pendingChallengeId,
      challengeCount: challengeCount,
      hasLivePost: hasLivePost,
      notificationCount: notificationCount,
      quote: quote,
      level: level,
      isGenesisCompleted: isGenesisCompleted,
      genesisOnboardingStep: genesisOnboardingStep,
      friendRequestId: friendRequestId,
      growth: growth,
      rank: rank,
      wins: wins,
      losses: losses,
      isNpc: isNpc,
      isUserCreatedNpc: isUserCreatedNpc,
      npcCreatorId: npcCreatorId,
      profileSlug: profileSlug,
    );
  }
}

/// The NPC card reads these from its marker: the invite badge decides Talk
/// vs distance, the position the distance, the creator id the "Created by"
/// line.
bool npcCardFieldsChanged(FriendLocation a, FriendLocation b) =>
    a.challengeCount != b.challengeCount ||
    a.pendingChallengeId != b.pendingChallengeId ||
    a.lastChallengeText != b.lastChallengeText ||
    a.npcCreatorId != b.npcCreatorId ||
    a.latitude != b.latitude ||
    a.longitude != b.longitude;
