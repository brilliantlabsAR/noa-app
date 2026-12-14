import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/services/messaging/app_message_parser.dart';

void main() {
  test('Halo wear award frame parses as a silent growth_points_awarded', () {
    // Shape published by image-caption-processor (wear_award.py).
    final message = AppMessageParser.parseFromWebSocket({
      'user_id': 'u1',
      'realtime': true,
      'persist': false,
      'fcm': false,
      'silent': true,
      'type': 'growth_points_awarded',
      'category': 'growth_points',
      'data': {
        'event': 'growth_points_awarded',
        'source': 'halo_wear',
        'points': 0.1,
        'total_points': 1.1,
        'level': 1,
        'previous_level': 1,
        'level_changed': false,
        'points_into_current_level': 1.1,
        'points_to_next_level': 18.9,
        'awarded_at': '2026-10-19T08:00:00+00:00',
      },
    });

    expect(message, isNotNull);
    expect(message!.type, GrowthFcmTypes.growthPointsAwarded);
    expect(message.silent, isTrue);
  });
}
