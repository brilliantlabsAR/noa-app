import 'package:flutter_test/flutter_test.dart';
import 'package:noa/models/friend_search_user.dart';

Map<String, dynamic> _pin({
  bool openChallenge = false,
  String? expiresAt,
  bool encounterActive = false,
  String? sessionId,
  int challengeCount = 1,
  Object? updatedAt = 1759830000000,
}) => {
  'userId': 'npc-1',
  'username': 'juno',
  'is_npc': true,
  'challengeCount': challengeCount,
  'open_challenge': openChallenge,
  'challenge_expires_at': expiresAt,
  'encounter_active': encounterActive,
  'active_session_id': sessionId,
  'cooldown_until': null,
  'row_type': 'npc',
  'updated_at': updatedAt,
};

void main() {
  final now = DateTime.utc(2026, 10, 7, 12);

  test('open challenge before expiry → (!)', () {
    final u = FriendSearchUser.fromJson(
      _pin(openChallenge: true, expiresAt: '2026-10-07T12:30:00+00:00'),
    );
    expect(u.npcChallengeOpenAt(now), isTrue);
    expect(u.npcHasNudgeAt(now), isTrue);
    expect(u.updatedAt, 1759830000000);
  });

  test('expired challenge → no (!)', () {
    final u = FriendSearchUser.fromJson(
      _pin(openChallenge: true, expiresAt: '2026-10-07T11:59:00+00:00'),
    );
    expect(u.npcHasNudgeAt(now), isFalse);
  });

  test('live encounter → (!) and the session id to reopen', () {
    final u = FriendSearchUser.fromJson(
      _pin(encounterActive: true, sessionId: 's-1'),
    );
    expect(u.npcHasNudgeAt(now), isTrue);
    expect(u.npcActiveSessionId, 's-1');
  });

  test('placed-not-met pin (server count 1, nothing open) → no (!)', () {
    final u = FriendSearchUser.fromJson(_pin(challengeCount: 1));
    expect(u.npcHasNudgeAt(now), isFalse);
  });

  test('open_challenge false ignores a leftover expiry time', () {
    final u = FriendSearchUser.fromJson(
      _pin(openChallenge: false, expiresAt: '2026-10-07T12:30:00+00:00'),
    );
    expect(u.npcChallengeExpiresAt, isNull);
  });

  test('saved presence JSON round-trips the pin state', () {
    final u = FriendSearchUser.fromJson(
      _pin(
        openChallenge: true,
        expiresAt: '2026-10-07T12:30:00+00:00',
        encounterActive: true,
        sessionId: 's-1',
      ),
    );
    final back = FriendSearchUser.fromJson(u.toPresenceJson());
    expect(back.presenceEquals(u), isTrue);
    expect(back.npcHasNudgeAt(now), isTrue);
    expect(back.updatedAt, u.updatedAt);
  });

  test('FCM copy sends bools as strings: "true" / "False" still read', () {
    final live = FriendSearchUser.fromJson({
      ..._pin(encounterActive: true, sessionId: 's-1'),
      'encounter_active': 'True',
      'open_challenge': 'False',
      'challenge_expires_at': '2026-10-07T12:30:00+00:00',
    });
    expect(live.npcEncounterActive, isTrue);
    expect(live.npcChallengeExpiresAt, isNull);
  });

  test('updated_at as a string from the FCM copy still parses', () {
    final u = FriendSearchUser.fromJson(_pin(updatedAt: '1759830000001'));
    expect(u.updatedAt, 1759830000001);
  });

  test('is_user_created marks a player-made NPC and survives the cache', () {
    final built = FriendSearchUser.fromJson(_pin());
    expect(built.isUserCreatedNpc, isFalse);

    final made = FriendSearchUser.fromJson({
      ..._pin(),
      'is_user_created': true,
    });
    expect(made.isUserCreatedNpc, isTrue);
    final back = FriendSearchUser.fromJson(made.toPresenceJson());
    expect(back.isUserCreatedNpc, isTrue);
    expect(back.presenceEquals(made), isTrue);
  });

  test('created_by_user_id names the creator and survives the cache', () {
    final made = FriendSearchUser.fromJson({
      ..._pin(),
      'is_user_created': true,
      'created_by_user_id': 'player-1',
    });
    expect(made.npcCreatorId, 'player-1');
    expect(made.withChallengeCount(0).npcCreatorId, 'player-1');
    final back = FriendSearchUser.fromJson(made.toPresenceJson());
    expect(back.npcCreatorId, 'player-1');

    // The server sends null when the creator is private.
    final private = FriendSearchUser.fromJson({
      ..._pin(),
      'is_user_created': true,
      'created_by_user_id': null,
    });
    expect(private.npcCreatorId, isNull);
    expect(private.presenceEquals(made), isFalse);
  });
}
