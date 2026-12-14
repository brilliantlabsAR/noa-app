/// Parsed preview of `lastChallengeData` from GET `/api/friends/{id}/stats/`.
class FriendLastChallengePreview {
  const FriendLastChallengePreview({
    required this.challengeId,
    this.challengerId,
    this.challengerName,
    this.challengerAvatarUrl,
    this.challengeDescription,
    this.carryoverText,
    this.inAppNotificationId,
  });

  final String challengeId;
  final String? challengerId;
  final String? challengerName;
  final String? challengerAvatarUrl;
  final String? challengeDescription;
  final String? carryoverText;
  final String? inAppNotificationId;

  String? get displayText {
    final carry = carryoverText?.trim();
    if (carry != null && carry.isNotEmpty) {
      return carry;
    }
    final desc = challengeDescription?.trim();
    if (desc != null && desc.isNotEmpty) {
      return desc;
    }
    return null;
  }
}

/// One NPC a friend created (`npcs` on the friend stats response). The
/// [imageUrl] is signed for about an hour: refetch, never cache it; null
/// while the NPC has no image yet. [lat] / [long] are the pin's location;
/// null when the server leaves them out (the tile then stays inert).
class FriendNpcSummary {
  const FriendNpcSummary({
    required this.id,
    required this.name,
    this.imageUrl,
    this.profileSlug,
    this.lat,
    this.long,
  });

  final String id;
  final String name;
  final String? imageUrl;
  final String? profileSlug;
  final double? lat;
  final double? long;
}

/// Friend profile from GET `/api/friends/{friendId}/stats/`.
///
/// The server leaves out any part it cannot read (not sent empty): the
/// nullable fields are null then and the card hides that section.
class FriendStatsDetail {
  const FriendStatsDetail({
    this.quote = '',
    this.level = 0,
    this.lastChallenge,
    this.lastChallengeDataRaw,
    this.pointsIntoCurrentLevel,
    this.growthPointsToNextLevel,
    this.characterBio,
    this.npcs,
  });

  final String quote;
  final int level;
  final FriendLastChallengePreview? lastChallenge;
  final Map<String, dynamic>? lastChallengeDataRaw;

  /// Level progress, same values as the friend's own Attributes page.
  final double? pointsIntoCurrentLevel;
  final double? growthPointsToNextLevel;
  final String? characterBio;
  final List<FriendNpcSummary>? npcs;
}
