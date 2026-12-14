import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/notifications/services/foreground_user_alert_banner.dart';
import 'package:noa/services/messaging/app_message_channel.dart';
import 'package:noa/services/messaging/app_message_parser.dart';
import 'package:noa/services/messaging/gifted_player_npc.dart';

/// FCM data exactly as noaapi sends it for a gifted NPC: notification
/// title/body copied into data, plus the fields from
/// narrative `player_npc_notifications.py`.
Map<String, dynamic> _backendData({String slug = 'lantern-fox-3f2a'}) => {
  'title': 'A new NPC for you',
  'body': 'Alex created Lantern Fox for you, go check it out!',
  'npc_id': '1234',
  'npc_name': 'Lantern Fox',
  'slug': slug,
  'creator_user_id': 'creator-uuid',
  'creator_display_name': 'Alex',
  'assign_id': 'friend-uuid',
  'type': 'player_npc_created_for_you',
  'category': 'game',
};

void main() {
  group('gifted NPC push tap', () {
    test('type constant matches what the backend sends', () {
      expect(
        PlayerNpcFcmTypes.playerNpcCreatedForYou,
        'player_npc_created_for_you',
      );
      // Not on the data path's player-NPC list: only the tap acts on it.
      expect(
        PlayerNpcFcmTypes.matches(PlayerNpcFcmTypes.playerNpcCreatedForYou),
        isFalse,
      );
    });

    // Foreground: the in-app banner's tap and the local-notification tap
    // both go through parseFromTapPayload.
    test('tap payload parses as a tap of the gifted type with its slug', () {
      final message = AppMessageParser.parseFromTapPayload(_backendData());
      expect(message, isNotNull);
      expect(message!.channel, AppMessageChannel.fcmTap);
      expect(message.type, PlayerNpcFcmTypes.playerNpcCreatedForYou);
      expect(giftedPlayerNpcStartSlug(message.flat), 'lantern-fox-3f2a');
    });

    // Background / killed: onMessageOpenedApp / getInitialMessage use the
    // same FCM parser with the tap channel.
    test('background and cold-start taps parse the same way', () {
      final message = AppMessageParser.parseFromFcm(
        _backendData(),
        channel: AppMessageChannel.fcmTap,
      );
      expect(message, isNotNull);
      expect(message!.channel, AppMessageChannel.fcmTap);
      expect(message.type, PlayerNpcFcmTypes.playerNpcCreatedForYou);
      expect(giftedPlayerNpcStartSlug(message.flat), 'lantern-fox-3f2a');
    });

    test('foreground banner is shown (not suppressed) for this type', () {
      expect(
        shouldSuppressForegroundAlertBanner(
          PlayerNpcFcmTypes.playerNpcCreatedForYou,
        ),
        isFalse,
      );
    });
  });

  group('giftedPlayerNpcStartSlug', () {
    test('prefers slug and trims it', () {
      expect(
        giftedPlayerNpcStartSlug({'slug': '  fox  ', 'npc_id': '9'}),
        'fox',
      );
    });

    test('falls back to npc_id, as text or number', () {
      expect(giftedPlayerNpcStartSlug({'npc_id': '9'}), '9');
      expect(giftedPlayerNpcStartSlug({'slug': '', 'npc_id': 9}), '9');
    });

    test('null when the push names no NPC', () {
      expect(giftedPlayerNpcStartSlug({}), isNull);
      expect(giftedPlayerNpcStartSlug({'slug': '   '}), isNull);
    });
  });
}
