import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/world/utils/player_npc_pin_placement.dart';
import 'package:noa/services/messaging/app_message_parser.dart';

void main() {
  group('parsePlayerNpcPinPlacement', () {
    test('parses nested pin_ready placement into local NPC row', () {
      final message = AppMessageParser.parseFromWebSocket({
        'user_id': 'a1b2c3d4e5f60718293a',
        'fcm': false,
        'silent': true,
        'realtime': true,
        'persist': false,
        'type': PlayerNpcFcmTypes.playerNpcPinReady,
        'category': 'game',
        'data': {
          'event': 'player_npc_pin_ready',
          'user_id': 'a1b2c3d4e5f60718293a',
          'placement': {
            'user_id': 'a45d7064-311d-45d4-bfee-7dd81007eafb',
            'username': 'u_a1b2c3d4_0f0f0f0f',
            'name': 'latent',
            'avatar_name': 'u_a1b2c3d4_0f0f0f0f',
            'avatar': 'https://example.com/npc.png',
            'avatar_id': 'storage/npc/a45d7064-311d-45d4-bfee-7dd81007eafb/npc_game_base.png',
            'location': {'latitude': 28.5041696, 'longitude': -80.7733179},
            'is_npc': true,
            'is_user_created': true,
            'created_by_user_id': 'a1b2c3d4e5f60718293a',
            'challengeCount': 0,
          },
        },
      });

      expect(message, isNotNull);
      expect(message!.type, PlayerNpcFcmTypes.playerNpcPinReady);
      expect(message.flat['placement'], isA<Map>());

      final npc = parsePlayerNpcPinPlacement(message.flat);
      expect(npc, isNotNull);
      expect(npc!.userId, 'a45d7064-311d-45d4-bfee-7dd81007eafb');
      expect(npc.isNpc, isTrue);
      expect(npc.name, 'latent');
      expect(npc.avatarName, 'u_a1b2c3d4_0f0f0f0f');
      expect(npc.latitude, closeTo(28.5041696, 1e-7));
      expect(npc.longitude, closeTo(-80.7733179, 1e-7));
      expect(
        npc.avatarId,
        'storage/npc/a45d7064-311d-45d4-bfee-7dd81007eafb/npc_game_base.png',
      );
    });

    test('forces isNpc even when is_npc omitted', () {
      final npc = parsePlayerNpcPinPlacement({
        'placement': {
          'user_id': 'npc-1',
          'name': 'Guard',
          'location': {'latitude': 1.0, 'longitude': 2.0},
        },
      });
      expect(npc, isNotNull);
      expect(npc!.isNpc, isTrue);
    });

    test('returns null without placement or coordinates', () {
      expect(parsePlayerNpcPinPlacement(const {}), isNull);
      expect(
        parsePlayerNpcPinPlacement({
          'placement': {'user_id': 'npc-1', 'name': 'X'},
        }),
        isNull,
      );
      expect(
        parsePlayerNpcPinPlacement({
          'placement': {
            'name': 'X',
            'location': {'latitude': 1.0, 'longitude': 2.0},
          },
        }),
        isNull,
      );
    });
  });

  group('playerNpcPinDisplayName', () {
    test('prefers placement name', () {
      expect(
        playerNpcPinDisplayName({
          'placement': {
            'name': 'latent',
            'avatar_name': 'u_x',
            'username': 'u_x',
          },
        }),
        'latent',
      );
    });

    test('falls back to npc_name then avatar_name', () {
      expect(playerNpcPinDisplayName({'npc_name': 'Custom'}), 'Custom');
      expect(
        playerNpcPinDisplayName({
          'placement': {'avatar_name': 'slug'},
        }),
        'slug',
      );
    });
  });
}
