import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/endpoints.dart';

void main() {
  group('API-aligned critical paths', () {
    test('account delete uses DELETE /api/users/me/', () {
      expect(ApiEndpoints.userAccountDelete, '/api/users/me/');
      expect(ApiEndpoints.userProfile, ApiEndpoints.userAccountDelete);
    });

    test('friend respond embeds request id in path', () {
      const requestId = 'req_abc123';
      expect(
        ApiEndpoints.friendsRequestRespond(requestId),
        '/api/friends/request/$requestId/respond/',
      );
    });

    test('discover user detail encodes user id in path', () {
      expect(ApiEndpoints.userDiscover('user-42'), '/api/users/user-42/');
    });

    test('notification read uses PATCH .../read/ suffix only', () {
      const id = 'notif_xyz';
      expect(
        ApiEndpoints.notificationMarkRead(id),
        '/api/notifications/$id/read/',
      );
    });
  });
}
