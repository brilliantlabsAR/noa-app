import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/rate_limit.dart';
import 'package:noa/core/api/repositories/friends_repository.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/services/realtime/game_realtime_query_service.dart';

const _http429 = ApiException(
  type: ApiExceptionType.server,
  message: 'Too many requests',
  statusCode: 429,
  errors: {'code': 'rate_limited', 'retryAfter': 7},
);

class _FakeRepository implements FriendsRepository {
  _FakeRepository(this.error);

  final Object error;

  @override
  Future<List<FriendSearchUser>> searchGameUsers(String query) async =>
      throw error;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSocketQueries implements GameRealtimeQueryService {
  int searches = 0;

  @override
  Future<List<FriendSearchUser>> searchUsers(String query) async {
    searches++;
    return const [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('isRateLimited', () {
    test('HTTP 429 and realtime rate_limited count', () {
      expect(isRateLimited(_http429), isTrue);
      expect(isRateLimited(const RateLimitedException()), isTrue);
    });

    test('other failures do not', () {
      expect(isRateLimited(ApiException.server(statusCode: 503)), isFalse);
      expect(isRateLimited(StateError('failed')), isFalse);
    });
  });

  group('rateLimitRetryDelay', () {
    test('uses the server retryAfter, kept between 1 s and 60 s', () {
      expect(rateLimitRetryDelay(_http429), const Duration(seconds: 7));
      expect(
        rateLimitRetryDelay(
          const RateLimitedException(retryAfter: Duration(milliseconds: 200)),
        ),
        const Duration(seconds: 1),
      );
      expect(
        rateLimitRetryDelay(
          const RateLimitedException(retryAfter: Duration(hours: 1)),
        ),
        const Duration(minutes: 1),
      );
    });

    test('3 s when the server gave no wait', () {
      expect(
        rateLimitRetryDelay(const RateLimitedException()),
        const Duration(seconds: 3),
      );
    });

    test('reads retryAfter and retry_after in seconds', () {
      expect(
        retryAfterFrom({'retryAfter': 2.5}),
        const Duration(milliseconds: 2500),
      );
      expect(retryAfterFrom({'retry_after': '4'}), const Duration(seconds: 4));
      expect(retryAfterFrom({'retryAfter': 'soon'}), isNull);
      expect(retryAfterFrom(null), isNull);
    });
  });

  group('FriendService.searchGameUsers', () {
    ProviderContainer containerFor(
      Object httpError,
      _FakeSocketQueries socket,
    ) {
      final container = ProviderContainer(
        overrides: [
          friendsRepositoryProvider.overrideWithValue(
            _FakeRepository(httpError),
          ),
          gameRealtimeQueryServiceProvider.overrideWithValue(socket),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('a rate-limited HTTP search is not retried over the socket', () async {
      final socket = _FakeSocketQueries();
      final service = containerFor(
        _http429,
        socket,
      ).read(friendServiceProvider);

      await expectLater(
        service.searchGameUsers('al'),
        throwsA(isA<ApiException>()),
      );
      expect(socket.searches, 0);
    });

    test('other HTTP failures still fall back to the socket', () async {
      final socket = _FakeSocketQueries();
      final service = containerFor(
        ApiException.network(),
        socket,
      ).read(friendServiceProvider);

      expect(await service.searchGameUsers('al'), isEmpty);
      expect(socket.searches, 1);
    });
  });
}
