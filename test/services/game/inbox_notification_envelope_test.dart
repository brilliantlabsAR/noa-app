import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/mappers/notification_api_mapper.dart';
import 'package:noa/features/notifications/services/notification_parser.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/models/records/notification_variant.dart';
import 'package:noa/services/game/game_fcm_payload.dart';
import 'package:noa/services/game/game_inbox_payload.dart';
import 'package:noa/services/messaging/app_message_channel.dart';
import 'package:noa/services/messaging/app_message_parser.dart';

/// Sample rows from GET /api/notifications/ (Django paginated `results`).
Map<String, dynamic> _apiRow(Map<String, dynamic> row) => {
  'title': 'Notification',
  'body': '',
  ...row,
};

Map<String, dynamic> _payloadMap(InboxNotification n) {
  return jsonDecode(n.payload!) as Map<String, dynamic>;
}

void main() {
  group('flattenInAppNotificationEnvelope', () {
    test('merges metadata when top-level type is set (challenge_turn)', () {
      final flat = flattenInAppNotificationEnvelope(
        _apiRow({
          'id': 279,
          'type': 'challenge_turn',
          'title': 'Your Turn',
          'metadata': {
            'type': 'challenge_turn',
            'phase': 'responder_turn',
            'round': '2',
            'avatars': {
              'challenger_avatar': 'https://example.com/challenger.png',
              'defender_avatar': 'https://example.com/defender.png',
            },
            'narrative': 'Round narrative',
            'session_id': 'sess-1135',
            'challenge_id': 'dd806c96-327e-4e90-8a9b-1dab08cd03a4',
            'carryover_text': 'Carryover block',
            'responder_name': '123456',
          },
        }),
      );

      expect(flat['type'], 'challenge_turn');
      expect(flat['narrative'], 'Round narrative');
      expect(flat['session_id'], 'sess-1135');
      expect(flat['challenge_id'], 'dd806c96-327e-4e90-8a9b-1dab08cd03a4');
      expect(flat['challenger_avatar'], 'https://example.com/challenger.png');
      expect(flat['defender_avatar'], 'https://example.com/defender.png');
    });

    test('merges friend metadata and related_user', () {
      final flat = flattenInAppNotificationEnvelope(
        _apiRow({
          'id': 272,
          'type': 'friend_request_accepted',
          'metadata': {'friendId': 'b2c3d4e5f6071829304b', 'requestId': 10},
          'related_user': {
            'userId': 'b2c3d4e5f6071829304b',
            'username': 'friend_alpha',
            'name': 'friend_alpha',
            'avatar': 'https://example.com/avatar.png',
            'avatarId': 'b2c3d4e5f6071829304b/avatar_update.png',
            'avatarVersion': 20,
          },
        }),
      );

      expect(flat['type'], 'friend_request_accepted');
      expect(flat['friendId'], 'b2c3d4e5f6071829304b');
      expect(flat['requestId'], 10);
      expect(flat['senderName'], 'friend_alpha');
      expect(flat['senderAvatar'], 'https://example.com/avatar.png');
      expect(flat['senderAvatarId'], 'b2c3d4e5f6071829304b/avatar_update.png');
      expect(flat['senderAvatarVersion'], 20);
    });

    test('merges genesis hatch metadata', () {
      final flat = flattenInAppNotificationEnvelope(
        _apiRow({
          'id': 255,
          'type': 'genesis_hatch_completed',
          'metadata': {
            'type': 'genesis_hatch_completed',
            'image_path': 'appwrite://avatars/6a109b720032bf4b8a6f',
            'system_response': 'Meet your avatar',
          },
        }),
      );

      expect(flat['type'], 'genesis_hatch_completed');
      expect(flat['image_path'], 'appwrite://avatars/6a109b720032bf4b8a6f');
      expect(flat['system_response'], 'Meet your avatar');
    });

    test('preserves metadata semantic type when top-level type is in_app', () {
      final flat = flattenInAppNotificationEnvelope(
        _apiRow({
          'id': 1399,
          'type': 'in_app',
          'metadata': {
            'type': 'genesis_hatch_completed',
            'system_response': 'Your avatar is ready',
          },
        }),
      );

      expect(flat['type'], 'genesis_hatch_completed');
      expect(flat['system_response'], 'Your avatar is ready');
    });

    test('merges pvp_generation_complete job fields', () {
      final flat = flattenInAppNotificationEnvelope(
        _apiRow({
          'id': 273,
          'type': 'pvp_generation_complete',
          'metadata': {
            'type': 'pvp_generation_complete',
            'jobRequestId': 299,
            'move_narration': 'What do you do?',
            'challenge_description': 'Fight description',
          },
        }),
      );

      expect(flat['type'], 'pvp_generation_complete');
      expect(flat['jobRequestId'], 299);
      expect(flat['move_narration'], 'What do you do?');
      expect(flat['challenge_description'], 'Fight description');
    });
  });

  group('REST inbox end-to-end (normalize → parse → variant)', () {
    test('challenge_turn → ChallengeTurnVariant', () {
      final items = parseNotificationRows([
        normalizeNotificationApiJson(
          _apiRow({
            'id': 279,
            'type': 'challenge_turn',
            'title': 'Your Turn',
            'body': 'Tap to respond',
            'metadata': {
              'session_id': 'sess-1',
              'challenge_id': 'chal-1',
              'narrative': 'Narrative',
              'carryover_text': 'Carry',
              'round': '2',
              'avatars': {'challenger_avatar': 'https://a/ch.png'},
            },
          }),
        ),
      ]);

      expect(items, hasLength(1));
      expect(items.first.category, NotificationCategory.challengeTurn);
      expect(items.first.type, NotificationType.inApp);

      final variant = NotificationVariant.parse(items.first);
      expect(variant, isA<ChallengeTurnVariant>());
      final v = variant as ChallengeTurnVariant;
      expect(v.challengeId, 'chal-1');
      expect(v.sessionId, 'sess-1');
      expect(v.previousRoundNarrative, 'Narrative');
      expect(v.carryoverText, 'Carry');
      expect(v.challengerAvatar, 'https://a/ch.png');
      expect(v.round, 2);
    });

    test('challenge_round_resolved your_turn → ChallengeTurnVariant', () {
      final items = parseNotificationRows([
        normalizeNotificationApiJson(
          _apiRow({
            'id': 301,
            'type': 'challenge_round_resolved',
            'category': 'game',
            'metadata': {
              'session_id': 'sess-3',
              'challenge_id': 'chal-3',
              'your_turn': true,
              'awaiting_name': 'Alex',
              'narrative': 'Round narrative',
              'carryover_text': 'Carry',
            },
          }),
        ),
      ]);

      expect(items.first.category, NotificationCategory.challengeTurn);
      final v = NotificationVariant.parse(items.first);
      expect(v, isA<ChallengeTurnVariant>());
      expect((v as ChallengeTurnVariant).sessionId, 'sess-3');
    });

    test('challenge_round_resolved push tap, not your turn → waiting', () {
      final n = notificationFromFcmData(
        data: {
          'type': 'challenge_round_resolved',
          'category': 'game',
          'session_id': 'sess-4',
          'challenge_id': 'chal-4',
          'your_turn': 'false',
          'awaiting_user_id': 'u-rider',
          'awaiting_name': 'Rider',
        },
        title: 'Round resolved',
        body: 'Waiting for Rider',
      );

      expect(n.category, NotificationCategory.challengeAccepted);
      final v = NotificationVariant.parse(n);
      expect(v, isA<ChallengeAcceptedVariant>());
      expect((v as ChallengeAcceptedVariant).defenderName, 'Rider');
    });

    test('challenge_accepted → ChallengeAcceptedVariant', () {
      final items = parseNotificationRows([
        normalizeNotificationApiJson(
          _apiRow({
            'id': 275,
            'type': 'challenge_accepted',
            'metadata': {
              'session_id': 'sess-2',
              'challenge_id': 'chal-2',
              'defender_id': 'def-1',
              'defender_name': 'Alpha',
            },
          }),
        ),
      ]);

      expect(items.first.category, NotificationCategory.challengeAccepted);
      final v = NotificationVariant.parse(items.first);
      expect(v, isA<ChallengeAcceptedVariant>());
      expect((v as ChallengeAcceptedVariant).sessionId, 'sess-2');
      expect(v.defenderName, 'Alpha');
    });

    test('pvp_generation_complete → PvpSilentInboxVariant (game category)', () {
      final items = parseNotificationRows([
        normalizeNotificationApiJson(
          _apiRow({
            'id': 273,
            'type': 'pvp_generation_complete',
            'metadata': {
              'type': 'pvp_generation_complete',
              'jobRequestId': 299,
            },
          }),
        ),
      ]);

      expect(items.first.category, NotificationCategory.game);
      final payload = _payloadMap(items.first);
      expect(payload['type'], 'pvp_generation_complete');
      expect(payload['jobRequestId'], 299);

      final v = NotificationVariant.parse(items.first);
      expect(v, isA<PvpSilentInboxVariant>());
      expect((v as PvpSilentInboxVariant).fcmType, 'pvp_generation_complete');
    });

    test('friend_request_accepted → FriendAcceptedVariant', () {
      final items = parseNotificationRows([
        normalizeNotificationApiJson(
          _apiRow({
            'id': 272,
            'type': 'friend_request_accepted',
            'metadata': {'friendId': 'friend-1', 'requestId': 10},
            'related_user': {'userId': 'friend-1', 'name': 'Talib'},
          }),
        ),
      ]);

      expect(items.first.category, NotificationCategory.social);
      final v = NotificationVariant.parse(items.first);
      expect(v, isA<FriendAcceptedVariant>());
      expect((v as FriendAcceptedVariant).friendId, 'friend-1');
    });

    test('genesis_hatch_completed → GenesisHatchVariant', () {
      final items = parseNotificationRows([
        normalizeNotificationApiJson(
          _apiRow({
            'id': 255,
            'type': 'genesis_hatch_completed',
            'metadata': {
              'type': 'genesis_hatch_completed',
              'system_response': 'Hatched!',
              'image_path': 'appwrite://avatars/x',
            },
          }),
        ),
      ]);

      expect(items.first.category, NotificationCategory.assistant);
      final v = NotificationVariant.parse(items.first);
      expect(v, isA<GenesisHatchVariant>());
      expect((v as GenesisHatchVariant).meetSystemResponse, 'Hatched!');
    });

    test(
      'in_app delivery type + genesis_hatch metadata → GenesisHatchVariant',
      () {
        final items = parseNotificationRows([
          normalizeNotificationApiJson(
            _apiRow({
              'id': 1399,
              'type': 'in_app',
              'category': 'assistant',
              'metadata': {
                'type': 'genesis_hatch_completed',
                'system_response': 'Your avatar is ready',
              },
            }),
          ),
        ]);

        expect(items.first.category, NotificationCategory.assistant);
        final v = NotificationVariant.parse(items.first);
        expect(v, isA<GenesisHatchVariant>());
        expect(
          (v as GenesisHatchVariant).meetSystemResponse,
          'Your avatar is ready',
        );
      },
    );

    test('miniapp_job → ProgramRunVariant', () {
      final items = parseNotificationRows([
        normalizeNotificationApiJson(
          _apiRow({
            'id': 100,
            'type': 'miniapp_job',
            'metadata': {
              'type': 'miniapp_job',
              'jobRequestId': 42,
              'programId': 'prog-1',
              'status': 'completed',
            },
          }),
        ),
      ]);

      expect(items.first.category, NotificationCategory.programRun);
      final v = NotificationVariant.parse(items.first);
      expect(v, isA<ProgramRunVariant>());
      expect((v as ProgramRunVariant).jobRequestId, '42');
    });

    test('pvc_encounter_started → EncounterVariant (PvE)', () {
      final items = parseNotificationRows([
        normalizeNotificationApiJson(
          _apiRow({
            'id': 50,
            'type': 'pvc_encounter_started',
            'metadata': {
              'type': 'pvc_encounter_started',
              'profile_slug': 'forest_wolf',
              'session_id': 'pve-sess-1',
              'challenge_description': 'A wolf blocks the path',
            },
          }),
        ),
      ]);

      expect(items.first.category, NotificationCategory.game);
      final v = NotificationVariant.parse(items.first);
      expect(v, isA<EncounterVariant>());
      final ev = v as EncounterVariant;
      expect(ev.profileSlug, 'forest_wolf');
      expect(ev.sessionId, 'pve-sess-1');
      expect(ev.nonCombat, isFalse);
      expect(ev.isNpcInvite, isFalse);
    });

    test('non_combat_pve_encounter_started → EncounterVariant nonCombat', () {
      final items = parseNotificationRows([
        normalizeNotificationApiJson(
          _apiRow({
            'id': 51,
            'type': 'non_combat_pve_encounter_started',
            'metadata': {
              'type': 'non_combat_pve_encounter_started',
              'profile_slug': 'mentor_scene',
              'session_id': 'nc-sess-1',
            },
          }),
        ),
      ]);

      expect(items.first.category, NotificationCategory.game);
      final v = NotificationVariant.parse(items.first);
      expect(v, isA<EncounterVariant>());
      expect((v as EncounterVariant).nonCombat, isTrue);
    });

    test('pve_start invite → EncounterVariant with challenge + avatar', () {
      final items = parseNotificationRows([
        normalizeNotificationApiJson(
          _apiRow({
            'id': 1832,
            'category': 'game',
            'type': 'in_app',
            'title': 'New Encounter!',
            'metadata': {
              'type': 'pve_start',
              'profile_slug': 'marla',
              'profile_name': 'Marla',
              'challenge_name': 'Tennis with Teeth',
              'image_url': 'https://storage.googleapis.com/example-bucket/storage/npc/Marla_fights.png',
              'risk_style': 'honorable',
              'total_rounds': '5',
              'slot_index': '100',
              'category': 'game',
              'in_app_notification_id': '1832',
            },
          }),
        ),
      ]);

      expect(items.first.category, NotificationCategory.game);
      final payload = _payloadMap(items.first);
      expect(payload['type'], 'pvc_challenge_received');
      // Short title stays on challenge_name — not copied into description.
      expect(payload['challenge_name'], 'Tennis with Teeth');
      expect(payload.containsKey('challenge_description'), isFalse);
      expect(payload['npc_avatar_url'], contains('Marla_fights.png'));

      final v = NotificationVariant.parse(items.first);
      expect(v, isA<EncounterVariant>());
      final ev = v as EncounterVariant;
      expect(ev.profileSlug, 'marla');
      expect(ev.profileName, 'Marla');
      // No body/desc — Y/N last-resort may still use challenge_name.
      expect(ev.challengeDescription, 'Tennis with Teeth');
      expect(ev.challengeName, 'Tennis with Teeth');
      // Classic PvC is removed: an old saved pve_start opens non-combat.
      expect(ev.nonCombat, isTrue);
      expect(ev.isNpcInvite, isTrue);
      expect(ev.fcmType, 'pvc_challenge_received');
    });

    test('non_combat invite → EncounterVariant nonCombat', () {
      final items = parseNotificationRows([
        normalizeNotificationApiJson(
          _apiRow({
            'id': 1832,
            'category': 'game',
            'type': 'in_app',
            'title': 'New Encounter!',
            'metadata': {
              'type': 'non_combat',
              'profile_slug': 'marla',
              'profile_name': 'Marla',
              'image_url': 'https://storage.googleapis.com/example-bucket/storage/npc/Marla_fights.png',
              'slot_index': '100',
              'category': 'game',
              'in_app_notification_id': '1832',
            },
          }),
        ),
      ]);

      expect(items.first.category, NotificationCategory.game);
      final payload = _payloadMap(items.first);
      expect(payload['type'], 'non_combat');
      expect(payload['nonCombat'], isTrue);

      final v = NotificationVariant.parse(items.first);
      expect(v, isA<EncounterVariant>());
      final ev = v as EncounterVariant;
      expect(ev.profileSlug, 'marla');
      expect(ev.profileName, 'Marla');
      expect(ev.nonCombat, isTrue);
      expect(ev.isNpcInvite, isTrue);
    });

    // 10-06 tester: a map tap read these saved rows as the NPC's invite —
    // "Rin is too far away" Y/N → old PvC fight, "The story has progressed."
    // Y/N → no image. Same profile_slug, but never an invite.
    for (final row in [
      (
        type: 'encounter_conflict',
        title: 'Too far',
        body: 'Rin is too far away. Get closer to talk to them.',
        slug: 'rin',
      ),
      (
        type: 'non_combat_pve_round_result',
        title: 'Your Turn',
        body: 'The story has progressed.',
        slug: 'gizmo',
      ),
    ]) {
      test('${row.type} row with profile_slug is not an NPC invite', () {
        final items = parseNotificationRows([
          normalizeNotificationApiJson(
            _apiRow({
              'id': 1900,
              'category': 'game',
              'type': row.type,
              'title': row.title,
              'body': row.body,
              'metadata': {
                'type': row.type,
                'category': 'game',
                'profile_slug': row.slug,
                'session_id': 'nc-sess-9',
              },
            }),
          ),
        ]);

        final v = NotificationVariant.parse(items.first);
        expect(v, isA<EncounterVariant>());
        expect((v as EncounterVariant).profileSlug, row.slug);
        expect(v.isNpcInvite, isFalse);
      });
    }

    test(
      'WS nested pve_start envelope → parse + EncounterVariant (invite)',
      () {
        final raw = {
          'type': 'pve_start',
          'category': 'game',
          'title': 'New challenge!',
          'body': 'Your Halo glasses see too much, but can they focus on my outfit before this Delhi pharmacy becomes my runway?',
          'data': {
            'profile_slug': 'baby_cthulhu',
            'profile_name': 'Baby Cthulhu',
            'challenge_name': 'Little Doom Battle',
            'image_url': 'https://storage.googleapis.com/example-bucket/storage/npc/BabyCthulhu_fights.png',
            'total_rounds': '3',
            'type': 'pve_start',
            'category': 'game',
          },
        };

        final message = AppMessageParser.parseFromWebSocket(raw);
        expect(message, isNotNull);
        expect(message!.channel, AppMessageChannel.websocket);
        // Raw invite type preserved; flatten aliases for routing fields.
        expect(message.raw['type'], 'pve_start');
        expect(message.flat['profile_slug'], 'baby_cthulhu');
        expect(message.flat['challenge_name'], 'Little Doom Battle');
        // Flatten rewrites invite alias for variant/inbox fields.
        expect(message.flat['type'], 'pvc_challenge_received');
        // Game dispatcher must see raw invite type (no auto Y/N bootstrap).
        expect(gameFcmType(raw), 'pve_start');
        // Backend invites mirror into the notification list like other rows.
        expect(shouldUpsertInboxFromFcm(raw), isTrue);

        final inbox = notificationFromFcmData(
          data: raw,
          title: message.title,
          body: message.body,
        );
        expect(inbox.category, NotificationCategory.game);
        expect(inbox.title, 'New challenge!');

        final v = NotificationVariant.parse(inbox);
        expect(v, isA<EncounterVariant>());
        final ev = v as EncounterVariant;
        expect(ev.profileSlug, 'baby_cthulhu');
        expect(ev.profileName, 'Baby Cthulhu');
        // Invite Y/N prefers outer body over short challenge_name.
        expect(
          ev.challengeDescription,
          'Your Halo glasses see too much, but can they focus on my outfit before this Delhi pharmacy becomes my runway?',
        );
        expect(ev.challengeName, 'Little Doom Battle');
        expect(ev.nonCombat, isTrue);
        expect(ev.isNpcInvite, isTrue);
        expect(ev.winsNeeded, 3);
        expect(ev.npcAvatarUrl, contains('BabyCthulhu_fights.png'));
      },
    );

    test('WS nested non_combat envelope → EncounterVariant nonCombat', () {
      final raw = {
        'type': 'non_combat',
        'category': 'game',
        'title': 'Story beat',
        'body': 'A quiet moment with Marla.',
        'data': {
          'profile_slug': 'marla',
          'profile_name': 'Marla',
          'image_url': 'https://storage.googleapis.com/example-bucket/storage/npc/Marla_fights.png',
          'type': 'non_combat',
          'category': 'game',
        },
      };

      final message = AppMessageParser.parseFromWebSocket(raw);
      expect(message, isNotNull);
      expect(gameFcmType(raw), 'non_combat');
      expect(shouldUpsertInboxFromFcm(raw), isTrue);

      final inbox = notificationFromFcmData(
        data: raw,
        title: message!.title,
        body: message.body,
      );
      final v = NotificationVariant.parse(inbox);
      expect(v, isA<EncounterVariant>());
      expect((v as EncounterVariant).nonCombat, isTrue);
      expect(v.profileSlug, 'marla');
    });

    test('notificationFromFcmData maps pve_start push like inbox row', () {
      final inbox = notificationFromFcmData(
        data: {
          'title': 'New Encounter!',
          'body': 'Challenge body',
          'category': 'game',
          'type': 'pve_start',
          'profile_slug': 'marla',
          'profile_name': 'Marla',
          'challenge_name': 'Tennis with Teeth',
          'image_url': 'https://storage.googleapis.com/example-bucket/storage/npc/Marla_fights.png',
          'in_app_notification_id': '1832',
        },
      );

      expect(inbox.category, NotificationCategory.game);
      final payload = _payloadMap(inbox);
      expect(payload['type'], 'pvc_challenge_received');
      expect(payload['challenge_name'], 'Tennis with Teeth');
      // Outer FCM body is bubble copy; short title is not aliased into description.
      expect(payload['challenge_description'], isNull);

      final v = NotificationVariant.parse(inbox);
      expect(v, isA<EncounterVariant>());
      final ev = v as EncounterVariant;
      expect(ev.profileSlug, 'marla');
      expect(ev.challengeDescription, 'Challenge body');
      expect(ev.challengeName, 'Tennis with Teeth');
    });
  });
}
