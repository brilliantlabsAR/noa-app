import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/repositories/profile_repository.dart';
import 'package:noa/core/state/app_state.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/billing/models/noa_entitlement.dart';
import 'package:noa/features/billing/providers/app_store_billing_provider.dart';
import 'package:noa/features/billing/services/app_store_billing_service.dart';
import 'package:noa/features/billing/services/billing_api.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/models/api/user_profile_detail.dart';
import 'package:noa/providers/quota_provider.dart';

class _FakeAppState extends AppStateManager {
  @override
  AppState build() =>
      const AppState(authStatus: AppAuthStatus.authenticated, userId: 'user-a');

  void signInAs(String? userId) {
    state = userId == null
        ? const AppState()
        : AppState(authStatus: AppAuthStatus.authenticated, userId: userId);
  }
}

class _FakeProfile extends Profile {
  int reloads = 0;

  @override
  Future<UserProfileDetail?> build() async => null;

  @override
  Future<UserProfileDetail> reload() async {
    reloads++;
    return const UserProfileDetail();
  }
}

class _FakeApi implements BillingApi {
  final requests = <Completer<NoaEntitlement>>[];
  Object? submitError;
  NoaEntitlement submitted = _plan('plus');

  @override
  Future<NoaEntitlement> entitlement() {
    final c = Completer<NoaEntitlement>();
    requests.add(c);
    return c.future;
  }

  @override
  Future<NoaEntitlement> submitTransaction(AppStoreTransaction t) async {
    if (submitError != null) {
      throw submitError!;
    }
    return submitted;
  }
}

NoaEntitlement _plan(String plan) =>
    NoaEntitlement.fromJson({'plan': plan, 'source': 'apple'});

const _mine = '6f1c2a3b-4d5e-4f60-8a7b-9c0d1e2f3a4b';

const _tx = AppStoreTransaction(
  id: 1,
  productId: 'xyz.brilliant.noa.plus.monthly',
  jws: 'jws',
  reason: AppStoreTransactionReason.purchase,
);

void main() {
  late _FakeApi api;
  late ProviderContainer container;

  setUp(() {
    debugNoaPaywallEnabledOverride = true;
    api = _FakeApi();
    container = ProviderContainer(
      overrides: [
        appStateManagerProvider.overrideWith(_FakeAppState.new),
        billingApiProvider.overrideWithValue(api),
        profileProvider.overrideWith(_FakeProfile.new),
        profileRepositoryProvider.overrideWithValue(_QuotaUnavailableRepo()),
      ],
    );
  });

  tearDown(() {
    container.dispose();
    debugNoaPaywallEnabledOverride = null;
    debugNoaPlansViewOnlyOverride = null;
  });

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  NoaEntitlement? current() =>
      container.read(noaEntitlementNotifierProvider).value;

  test('loads the plan for the signed-in account', () async {
    container.listen(noaEntitlementNotifierProvider, (_, _) {});
    await settle();
    api.requests.single.complete(_plan('pro'));
    await settle();
    expect(current()?.plan, 'pro');
  });

  test('signed out or subscriptions off: no plan and no request', () async {
    debugNoaPaywallEnabledOverride = false;
    container.listen(noaEntitlementNotifierProvider, (_, _) {});
    await settle();
    expect(api.requests, isEmpty);
    expect(current(), isNull);
  });

  test(
    'view-only plans (Android) load the plan without the App Store',
    () async {
      debugNoaPaywallEnabledOverride = false;
      debugNoaPlansViewOnlyOverride = true;
      expect(isNoaPlansEnabled, isTrue);
      container.listen(noaEntitlementNotifierProvider, (_, _) {});
      await settle();
      api.requests.single.complete(
        NoaEntitlement.fromJson({'plan': 'plus', 'source': 'airwallex'}),
      );
      await settle();
      final summary = container.read(noaPlanSummaryProvider);
      expect(summary?.isAppStore, isFalse);
      expect(summary?.detail, 'Billed outside the app');
    },
  );

  test('the App Store build is never view-only', () {
    debugNoaPlansViewOnlyOverride = false;
    expect(isNoaPlansEnabled, isTrue);
    expect(isNoaPlansViewOnly, isFalse);
  });

  test(
    'a server with subscriptions off shows no plan and is not re-asked',
    () async {
      container.listen(noaEntitlementNotifierProvider, (_, _) {});
      await settle();
      api.requests.single.completeError(
        const ApiException(
          type: ApiExceptionType.server,
          message: 'Apple subscriptions are not enabled.',
          statusCode: 503,
          errorCode: 'apple_iap_disabled',
        ),
      );
      await settle();
      final state = container.read(noaEntitlementNotifierProvider);
      expect(state.hasError, isFalse);
      expect(state.value, isNull);
      expect(container.read(noaPlanSummaryProvider), isNull);
      await container.read(noaEntitlementNotifierProvider.notifier).refresh();
      expect(api.requests, hasLength(1));
    },
  );

  test('an outage is an error, so the plan can be retried', () async {
    container.listen(noaEntitlementNotifierProvider, (_, _) {});
    await settle();
    api.requests.single.completeError(ApiException.network());
    await settle();
    expect(container.read(noaEntitlementNotifierProvider).hasError, isTrue);
  });

  test('a late fetch does not replace the plan a purchase returned', () async {
    container.listen(noaEntitlementNotifierProvider, (_, _) {});
    await settle();
    container
        .read(noaEntitlementNotifierProvider.notifier)
        .applyFromServer(_plan('plus'), userId: 'user-a');
    api.requests.single.complete(_plan('free'));
    await settle();
    expect(current()?.plan, 'plus');
  });

  test('a refresh that lands during the first load is kept', () async {
    container.listen(noaEntitlementNotifierProvider, (_, _) {});
    await settle();
    final refresh = container
        .read(noaEntitlementNotifierProvider.notifier)
        .refresh();
    api.requests.last.complete(_plan('pro'));
    await refresh;
    api.requests.first.complete(_plan('free'));
    await settle();
    expect(current()?.plan, 'pro');
  });

  test(
    'a failed refresh during an account switch never shows the old plan',
    () async {
      container.listen(noaEntitlementNotifierProvider, (_, _) {});
      await settle();
      api.requests.single.complete(_plan('pro'));
      await settle();
      (container.read(appStateManagerProvider.notifier) as _FakeAppState)
          .signInAs('user-b');
      await settle();
      final refresh = container
          .read(noaEntitlementNotifierProvider.notifier)
          .refresh();
      api.requests.last.completeError(ApiException.network());
      await refresh;
      api.requests[1].complete(_plan('free'));
      await settle();
      expect(current()?.plan, 'free');
    },
  );

  test('a server answer for the previous account is ignored', () async {
    container.listen(noaEntitlementNotifierProvider, (_, _) {});
    await settle();
    api.requests.single.complete(_plan('free'));
    await settle();
    (container.read(appStateManagerProvider.notifier) as _FakeAppState)
        .signInAs('user-b');
    await settle();
    container
        .read(noaEntitlementNotifierProvider.notifier)
        .applyFromServer(_plan('pro'), userId: 'user-a');
    api.requests.last.complete(_plan('free'));
    await settle();
    expect(current()?.plan, 'free');
  });

  test('signing out clears the plan', () async {
    container.listen(noaEntitlementNotifierProvider, (_, _) {});
    await settle();
    api.requests.single.complete(_plan('pro'));
    await settle();
    (container.read(appStateManagerProvider.notifier) as _FakeAppState)
        .signInAs(null);
    await settle();
    expect(current(), isNull);
  });

  test('a failed refresh keeps the last known plan', () async {
    container.listen(noaEntitlementNotifierProvider, (_, _) {});
    await settle();
    api.requests.single.complete(_plan('pro'));
    await settle();
    final refresh = container
        .read(noaEntitlementNotifierProvider.notifier)
        .refresh();
    api.requests.last.completeError(ApiException.network());
    await refresh;
    expect(current()?.plan, 'pro');
  });

  group('delivery', () {
    Future<AppStoreDeliveryResult> deliver() async {
      container.listen(noaEntitlementNotifierProvider, (_, _) {});
      await settle();
      api.requests.single.complete(_plan('free'));
      await settle();
      return container.read(appStoreBillingServiceProvider).deliverForTest(_tx);
    }

    test('success confirms and shows the new plan', () async {
      final result = await deliver();
      expect(result.status, AppStoreDeliveryStatus.confirmed);
      expect(current()?.plan, 'plus');
      // `/me/` plan and planExpiry follow the new plan.
      expect(
        (container.read(profileProvider.notifier) as _FakeProfile).reloads,
        1,
      );
    });

    test('an upgrade lifts the daily-limit block on the phone', () async {
      container.read(quotaNotifierProvider.notifier).markExceeded(usage: 1);
      expect(container.read(quotaNotifierProvider).exceeded, isTrue);
      await deliver();
      expect(container.read(quotaNotifierProvider).exceeded, isFalse);
    });

    test('an ownership error is rejected with the server text', () async {
      api.submitError = const ApiException(
        type: ApiExceptionType.unknown,
        message: 'Linked to another Noa account.',
        statusCode: 409,
        errorCode: 'apple_subscription_linked_to_other_account',
      );
      final result = await deliver();
      expect(result.status, AppStoreDeliveryStatus.rejected);
      expect(result.message, 'Linked to another Noa account.');
      expect(current()?.plan, 'free');
    });

    test('an outage is retried later', () async {
      api.submitError = const ApiException(
        type: ApiExceptionType.server,
        message: 'Apple subscriptions are not enabled.',
        statusCode: 503,
        errorCode: 'apple_iap_disabled',
      );
      final result = await deliver();
      expect(result.status, AppStoreDeliveryStatus.retryLater);
    });

    AppStoreTransaction update(String? token) => AppStoreTransaction(
      id: 2,
      productId: 'xyz.brilliant.noa.plus.monthly',
      jws: 'jws',
      reason: AppStoreTransactionReason.update,
      appAccountToken: token,
    );

    Future<AppStoreDeliveryResult> deliverUpdate(String? token) async {
      container.listen(noaEntitlementNotifierProvider, (_, _) {});
      await settle();
      api.requests.single.complete(
        NoaEntitlement.fromJson({
          'plan': 'free',
          'apple_app_account_token': _mine,
        }),
      );
      await settle();
      return container
          .read(appStoreBillingServiceProvider)
          .deliverForTest(update(token));
    }

    test("another account's renewal is kept, not sent as this one", () async {
      final result = await deliverUpdate(
        'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee',
      );
      expect(result.status, AppStoreDeliveryStatus.retryLater);
    });

    test("this account's renewal is sent (token case ignored)", () async {
      expect(
        (await deliverUpdate(_mine.toUpperCase())).status,
        AppStoreDeliveryStatus.confirmed,
      );
    });

    test('a tokenless renewal is sent', () async {
      expect(
        (await deliverUpdate(null)).status,
        AppStoreDeliveryStatus.confirmed,
      );
    });

    test('nothing is sent while signed out', () async {
      (container.read(appStateManagerProvider.notifier) as _FakeAppState)
          .signInAs(null);
      final result = await container
          .read(appStoreBillingServiceProvider)
          .deliverForTest(_tx);
      expect(result.status, AppStoreDeliveryStatus.retryLater);
    });
  });
}

/// The upgrade re-reads the quota; the usage service is down here, so the
/// last value must stay.
class _QuotaUnavailableRepo implements ProfileRepository {
  @override
  Future<Map<String, dynamic>> fetchQuota() async {
    throw const ApiException(
      type: ApiExceptionType.server,
      message: 'usage service unavailable',
      statusCode: 503,
      errorCode: 'quota_unavailable',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
