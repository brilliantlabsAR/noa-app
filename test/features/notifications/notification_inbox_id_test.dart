import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/notifications/services/notification_inbox_id.dart';

void main() {
  test('inboxNotificationIdFromPayload reads in_app_notification_id', () {
    expect(
      inboxNotificationIdFromPayload({'in_app_notification_id': 'abc-123'}),
      'abc-123',
    );
  });

  test(
    'inboxNotificationIdFromPayload reads camelCase inAppNotificationId',
    () {
      expect(
        inboxNotificationIdFromPayload({'inAppNotificationId': 'xyz-9'}),
        'xyz-9',
      );
    },
  );

  test('inboxNotificationIdFromPayload ignores notification_id', () {
    expect(
      inboxNotificationIdFromPayload({
        'notification_id': 'old-key',
        'notificationId': 'also-old',
      }),
      isNull,
    );
  });

  test('inboxNotificationIdFromPayload trims and rejects empty', () {
    expect(
      inboxNotificationIdFromPayload({'in_app_notification_id': '  '}),
      isNull,
    );
  });

  test('resolveStagedInboxNotificationId prefers FCM over fallback', () {
    expect(
      resolveStagedInboxNotificationId({
        'in_app_notification_id': '501',
      }, fallbackInboxRowId: '100'),
      '501',
    );
    expect(
      resolveStagedInboxNotificationId({}, fallbackInboxRowId: '100'),
      '100',
    );
    expect(resolveStagedInboxNotificationId({}), isNull);
  });

  test('nextInboxStagedAfterPost clears when FCM repeats consumed id', () {
    expect(nextInboxStagedAfterPost(postedId: '10', fromFcm: '10'), isNull);
    expect(nextInboxStagedAfterPost(postedId: '10', fromFcm: '11'), '11');
    expect(nextInboxStagedAfterPost(postedId: '10', fromFcm: null), isNull);
  });

  test(
    'effectiveInboxRowIdForGamePost prefers FCM over synthetic fallback',
    () {
      expect(
        effectiveInboxRowIdForGamePost(
          fcmFlat: {'in_app_notification_id': '365'},
          fallbackRowId: 'local_non_combat_npc_binky',
          stagedRowId: 'local_non_combat_npc_binky',
        ),
        '365',
      );
    },
  );

  test(
    'effectiveInboxRowIdForGamePost uses staged numeric when FCM absent',
    () {
      expect(
        effectiveInboxRowIdForGamePost(
          fallbackRowId: 'local_non_combat_npc_binky',
          stagedRowId: '365',
        ),
        '365',
      );
    },
  );

  test(
    'effectiveInboxRowIdForGamePost uses numeric fallback from inbox tap',
    () {
      expect(effectiveInboxRowIdForGamePost(fallbackRowId: '319'), '319');
    },
  );

  test('isNumericInboxRowId rejects synthetic local ids', () {
    expect(isNumericInboxRowId('local_non_combat_npc_binky'), isFalse);
    expect(isNumericInboxRowId('365'), isTrue);
  });
}
