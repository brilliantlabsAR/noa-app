import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/notifications/services/user_alert_toast_person.dart';

void main() {
  test('friend event: user map gives avatar and cache key', () {
    final person = userAlertToastPerson({
      'type': 'friend_request',
      'user': {
        'userId': 'u1',
        'avatar': 'https://x/a.png',
        'avatarId': 'a1',
        'avatarVersion': 4,
      },
    });
    expect(person?.url, 'https://x/a.png');
    expect(person?.cacheKey, 'a1@4');
  });

  test('FCM: user arrives as JSON text, version as text', () {
    final person = userAlertToastPerson({
      'user':
          '{"userId":"u1","avatar":"https://x/a.png","avatarId":"a1",'
          '"avatarVersion":"7"}',
    });
    expect(person?.url, 'https://x/a.png');
    expect(person?.cacheKey, 'a1@7');
  });

  test('flattened inbox row: senderAvatar keys', () {
    final person = userAlertToastPerson({
      'senderAvatar': 'https://x/s.png',
      'senderAvatarId': 's1',
    });
    expect(person?.url, 'https://x/s.png');
    // No version: the URL is the key.
    expect(person?.cacheKey, isNull);
  });

  test('nobody, or a person without a picture: no avatar', () {
    expect(userAlertToastPerson({'type': 'daily_chapter'}), isNull);
    expect(
      userAlertToastPerson({
        'user': {'userId': 'u1', 'avatar': ''},
      }),
      isNull,
    );
  });
}
