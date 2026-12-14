import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/services/messaging/app_message.dart';
import 'package:noa/services/messaging/app_message_deduper.dart';
import 'package:noa/services/messaging/app_message_parser.dart';

AppMessage _pictureReady(String shadowId) {
  // Same envelope as game-service kafka_consumer._announce_shadow_picture
  // (socket only, no job / message id).
  return AppMessageParser.parseFromWebSocket({
    'user_id': '42',
    'type': ShadowNpcFcmTypes.pictureReady,
    'category': 'game',
    'silent': true,
    'data': {
      'type': ShadowNpcFcmTypes.pictureReady,
      'category': 'game',
      'shadow_id': shadowId,
      'npc_id': 'npc-$shadowId',
      'image_url': 'https://example.com/$shadowId.png',
    },
  })!;
}

void main() {
  group('AppMessageDeduper — shadow picture', () {
    test('each shadow picture is processed once; a later shadow still is', () {
      final deduper = AppMessageDeduper();

      expect(deduper.shouldProcess(_pictureReady('s1')), isTrue);
      expect(deduper.shouldProcess(_pictureReady('s1')), isFalse);
      expect(deduper.shouldProcess(_pictureReady('s2')), isTrue);
    });
  });
}
