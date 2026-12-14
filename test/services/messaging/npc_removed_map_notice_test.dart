import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/realtime_types.dart';
import 'package:noa/services/messaging/app_message_channel.dart';
import 'package:noa/services/messaging/app_message_parser.dart';

void main() {
  // Exactly what narrative publish_npc_removed_from_map sends over the
  // socket when a creator deletes an NPC (ddb9e268).
  const wsEnvelope = {
    'user_id': 'creator-uuid',
    'realtime': true,
    'persist': false,
    'fcm': false,
    'type': 'map.users.changed',
    'category': 'game',
    'data': {
      'event': 'map.users.changed',
      'map': 'local',
      'reason': 'npc_removed',
      'removed_ids': ['5f0c2c1e-0000-4000-8000-000000000001'],
      'changeId': 'abc123',
    },
  };

  test('npc_removed notice reaches the map handler with its removed id', () {
    final message = AppMessageParser.parseFromWebSocket(
      Map<String, dynamic>.from(wsEnvelope),
    );
    expect(message, isNotNull);
    expect(message!.channel, AppMessageChannel.websocket);
    expect(message.type, RealtimeAppMessageTypes.mapUsersChanged);
    // handleMapUsersChanged reads these two keys from flat.
    expect(message.flat['map'], 'local');
    expect(message.flat['removed_ids'], [
      '5f0c2c1e-0000-4000-8000-000000000001',
    ]);
  });
}
