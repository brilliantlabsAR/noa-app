import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/repositories/profile_repository.dart';
import 'package:noa/features/profile/providers/usage_breakdown_provider.dart';
import 'package:noa/providers/quota_provider.dart';

import '../usage_today_fixtures.dart';

const _unavailable = ApiException(
  type: ApiExceptionType.server,
  message: 'usage service unavailable',
  statusCode: 503,
  errorCode: 'quota_unavailable',
);

const _notFound = ApiException(
  type: ApiExceptionType.notFound,
  message: 'Resource not found',
  statusCode: 404,
);

/// Answers `fetchUsageToday` from [replies] in order (the last one repeats):
/// a body map, or an exception to throw.
class _FakeRepo implements ProfileRepository {
  _FakeRepo(this.replies);

  final List<Object> replies;
  int calls = 0;

  @override
  Future<Map<String, dynamic>> fetchUsageToday() async {
    final reply = replies[calls < replies.length ? calls : replies.length - 1];
    calls++;
    if (reply is Exception) {
      throw reply;
    }
    return reply as Map<String, dynamic>;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeRepo repo;
  late ProviderContainer container;

  ProviderContainer make(List<Object> replies) {
    repo = _FakeRepo(replies);
    container = ProviderContainer(
      overrides: [profileRepositoryProvider.overrideWithValue(repo)],
    );
    return container;
  }

  tearDown(() => container.dispose());

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test(
    'opening fetches once and moves the total bar to the same usage',
    () async {
      make([usageTodayBody()]);
      container.listen(usageBreakdownProvider, (_, _) {});
      await settle();

      final state = container.read(usageBreakdownProvider);
      expect(repo.calls, 1);
      expect(state.loading, isFalse);
      expect(state.stale, isFalse);
      expect(state.data?.areas, hasLength(4));
      expect(container.read(quotaNotifierProvider).usage, 0.33);
      expect(container.read(usageTodayAvailableProvider), isTrue);
    },
  );

  test('a 503 keeps the last numbers and marks them stale', () async {
    make([usageTodayBody(), _unavailable]);
    container.listen(usageBreakdownProvider, (_, _) {});
    await settle();

    await container.read(usageBreakdownProvider.notifier).refresh();

    final state = container.read(usageBreakdownProvider);
    expect(repo.calls, 2);
    expect(state.stale, isTrue);
    expect(state.data?.usage, 0.33);
    expect(state.data?.areas.first.detail, '4 chats');
    expect(container.read(quotaNotifierProvider).usage, 0.33);
    expect(container.read(usageTodayAvailableProvider), isTrue);
  });

  test('a 404 turns the breakdown off', () async {
    make([_notFound]);
    container.listen(usageBreakdownProvider, (_, _) {});
    await settle();

    expect(container.read(usageTodayAvailableProvider), isFalse);
    expect(container.read(usageBreakdownProvider).data, isNull);
  });

  test('the probe asks once and remembers a 404', () async {
    make([_notFound]);
    final notifier = container.read(usageTodayAvailableProvider.notifier);

    await Future.wait([notifier.probeIfUnknown(), notifier.probeIfUnknown()]);
    await notifier.probeIfUnknown();

    expect(repo.calls, 1);
    expect(container.read(usageTodayAvailableProvider), isFalse);
  });

  test('the probe counts a 503 as available', () async {
    make([_unavailable]);
    await container.read(usageTodayAvailableProvider.notifier).probeIfUnknown();

    expect(container.read(usageTodayAvailableProvider), isTrue);
  });

  test('quota.updated refetches at most once per interval', () {
    fakeAsync((async) {
      make([
        usageTodayBody(updatedAt: '2026-12-11T10:00:00+00:00'),
        usageTodayBody(usage: 0.50, updatedAt: '2026-12-11T10:00:30+00:00'),
      ]);
      container.listen(usageBreakdownProvider, (_, _) {});
      async.flushMicrotasks();
      expect(repo.calls, 1);

      final quota = container.read(quotaNotifierProvider.notifier);
      quota.applyServerQuota({
        'usage': 0.40,
        'updated_at': '2026-12-11T10:00:05+00:00',
      }, source: 'ws');
      async.elapse(const Duration(seconds: 2));
      quota.applyServerQuota({
        'usage': 0.45,
        'updated_at': '2026-12-11T10:00:07+00:00',
      }, source: 'ws');
      async.flushMicrotasks();
      expect(repo.calls, 1, reason: 'still inside the 10 s window');

      async.elapse(const Duration(seconds: 8));
      expect(repo.calls, 2, reason: 'one trailing refresh for both changes');
      expect(container.read(usageBreakdownProvider).data?.usage, 0.50);

      // Our own reading applied to the bar does not trigger another fetch.
      async.elapse(const Duration(seconds: 30));
      expect(repo.calls, 2);
    });
  });

  test('a change after the window refetches straight away', () {
    fakeAsync((async) {
      make([
        usageTodayBody(updatedAt: '2026-12-11T10:00:00+00:00'),
        usageTodayBody(usage: 0.60, updatedAt: '2026-12-11T10:01:00+00:00'),
      ]);
      container.listen(usageBreakdownProvider, (_, _) {});
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 15));

      container.read(quotaNotifierProvider.notifier).applyServerQuota({
        'usage': 0.55,
        'updated_at': '2026-12-11T10:00:50+00:00',
      }, source: 'ws');
      async.flushMicrotasks();

      expect(repo.calls, 2);
    });
  });
}
