import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/realtime_types.dart';
import 'package:noa/services/messaging/app_message_parser.dart';

void main() {
  group('game query WS types', () {
    test('client event constants match team samples', () {
      expect(RealtimeClientTypes.usersSearch, 'users.search');
      expect(RealtimeClientTypes.userMeGet, 'user.me.get');
    });

    test('parser accepts event when type missing', () {
      final message = AppMessageParser.parseFromWebSocket({
        RealtimePayloadKeys.event: RealtimeClientTypes.usersSearch,
        RealtimePayloadKeys.clientRequestId: 'gq_1',
        'users': [
          {'userId': 'u1', 'username': 'alex'},
        ],
      });
      expect(message, isNotNull);
      expect(message!.type, RealtimeClientTypes.usersSearch);
      expect(message.flat[RealtimePayloadKeys.clientRequestId], 'gq_1');
    });
  });
}
