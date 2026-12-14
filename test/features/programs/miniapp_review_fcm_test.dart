import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/utils/miniapp_review_fcm.dart';
import 'package:noa/services/game/game_inbox_payload.dart';

void main() {
  group('isMiniappReviewFcm', () {
    test('accepts approved review push', () {
      expect(
        isMiniappReviewFcm({
          'title': 'App Approved',
          'body': "Your mini app 'Cat Photo Frenzy' has been approved and published.",
          'programId': 'eabdbb56f26857672e5a',
          'status': 'approved',
          'remark': '',
          'in_app_notification_id': '580',
        }),
        isTrue,
      );
    });

    test('accepts rejected review push', () {
      expect(
        isMiniappReviewFcm({
          'title': 'App Rejected',
          'body': "Your mini app 'Signal Ready State' has been rejected.",
          'programId': 'dae109be9f99a74f812a',
          'status': 'rejected',
          'remark': 'Needs more polish',
          'in_app_notification_id': '582',
        }),
        isTrue,
      );
    });

    test('rejects vibe build completion with job id', () {
      expect(
        isMiniappReviewFcm({
          'requestType': 'miniapp',
          'jobRequestId': '599',
          'programId': '94321e24df7fca79a0ab',
          'status': 'completed',
        }),
        isFalse,
      );
    });

    test('rejects unrelated status values', () {
      expect(
        isMiniappReviewFcm({'programId': 'p1', 'status': 'pending'}),
        isFalse,
      );
    });
  });

  group('isMiniappJobFcm', () {
    test('does not treat review approval as build job', () {
      expect(
        isMiniappJobFcm({
          'category': 'miniapp',
          'programId': 'eabdbb56f26857672e5a',
          'status': 'approved',
          'title': 'App Approved',
        }),
        isFalse,
      );
    });
  });

  group('parseMiniappReviewFromFcm', () {
    test('parses remark when present', () {
      final review = parseMiniappReviewFromFcm({
        'programId': 'p1',
        'status': 'rejected',
        'remark': 'Policy violation',
      });
      expect(review?.programId, 'p1');
      expect(review?.status, 'rejected');
      expect(review?.remark, 'Policy violation');
      expect(review?.isRejected, isTrue);
    });
  });
}
