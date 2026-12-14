import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/game/game_inbox_payload.dart';

void main() {
  test('friend push with JSON-text user row keeps the sender avatar', () {
    // FCM sends every nested value as JSON text.
    final flat = flattenNotificationFcmData({
      'type': 'friend_request',
      'requestId': '42',
      'user': jsonEncode({
        'userId': 'u2',
        'name': 'Robot Jr',
        'avatar': 'https://cdn/u2.png',
        'avatarId': 'f1',
        'avatarVersion': 3,
      }),
    });
    expect(flat['senderId'], 'u2');
    expect(flat['senderAvatar'], 'https://cdn/u2.png');
    expect(flat['senderAvatarId'], 'f1');
    expect(flat['user'], isA<Map>());
  });
}
