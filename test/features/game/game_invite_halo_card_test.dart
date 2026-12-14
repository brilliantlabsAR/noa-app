import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/game/notifications/game_invite_halo_card.dart';
import 'package:noa/models/records/notification_variant.dart';

void main() {
  const me = 'user-me';

  test('NPC invite → NPC avatar under a wave', () {
    const variant = EncounterVariant(
      profileSlug: 'mira',
      profileName: ' Mira ',
      fcmType: GameFcmTypes.nonCombatInvite,
      npcAvatarUrl: 'https://cdn/mira.png',
    );
    expect(GameInviteHaloCard.cardFor(variant, myUserId: me), (
      avatarUrl: 'https://cdn/mira.png',
      name: '\u{1F44B}',
    ));
  });

  test('NPC round result is not an invite', () {
    const variant = EncounterVariant(
      profileSlug: 'mira',
      fcmType: GameFcmTypes.nonCombatPveRoundResult,
      npcAvatarUrl: 'https://cdn/mira.png',
    );
    expect(GameInviteHaloCard.cardFor(variant, myUserId: me), isNull);
  });

  test('PvP challenge → challenger avatar under "<name> challenges you"', () {
    const variant = ChallengeVariant(
      challengeId: 'c1',
      challengerId: 'user-sam',
      challengerName: 'Sam',
      challengerAvatar: 'https://cdn/sam.png',
    );
    expect(GameInviteHaloCard.cardFor(variant, myUserId: me), (
      avatarUrl: 'https://cdn/sam.png',
      name: 'Sam challenges you \u2694\uFE0F',
    ));
  });

  test('my own challenge_created row shows nothing', () {
    const variant = ChallengeVariant(
      challengeId: 'c1',
      challengerId: me,
      challengerName: 'Me',
      challengerAvatar: 'https://cdn/me.png',
    );
    expect(GameInviteHaloCard.cardFor(variant, myUserId: me), isNull);
  });

  test('no avatar url → nothing', () {
    const variant = ChallengeVariant(
      challengeId: 'c1',
      challengerId: 'user-sam',
      challengerName: 'Sam',
    );
    expect(GameInviteHaloCard.cardFor(variant, myUserId: me), isNull);
  });

  test('other variants show nothing', () {
    expect(
      GameInviteHaloCard.cardFor(const AssistantVariant(), myUserId: me),
      isNull,
    );
  });
}
