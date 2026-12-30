import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase_storekit/store_kit_2_wrappers.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/billing/models/noa_entitlement.dart';
import 'package:noa/features/billing/models/noa_plan_labels.dart';
import 'package:noa/features/billing/models/noa_plan_product.dart';
import 'package:noa/features/billing/services/app_store_billing_service.dart';
import 'package:noa/features/billing/services/billing_api.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/providers/quota_provider.dart';
import 'package:noa/services/realtime/realtime_connection_service.dart';
import 'package:noa/widgets/subscription_limit_dialog.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_store_billing_provider.g.dart';

final _log = Logger('AppStoreBilling');

/// Whether this build can sell App Store subscriptions (iOS only; Android
/// has no in-app purchases). Whether they are offered is the server's call:
/// plan screens show only once the server returns a plan, so an environment
/// with Apple IAP switched off shows none.
bool get isNoaPaywallEnabled =>
    debugNoaPaywallEnabledOverride ?? AppStoreBillingService.isSupported;

/// Tests run on the host, not iOS; they turn subscriptions on here.
@visibleForTesting
bool? debugNoaPaywallEnabledOverride;

/// Whether this build shows plans without selling them (Android): the plan
/// status and what each plan includes, but no prices, purchase or website
/// link. Never true on iOS.
bool get isNoaPlansViewOnly =>
    debugNoaPlansViewOnlyOverride ?? Platform.isAndroid;

/// Tests run on the host, not Android; they turn view-only plans on here.
@visibleForTesting
bool? debugNoaPlansViewOnlyOverride;

/// Whether this build shows plan screens at all: the App Store paywall on
/// iOS, view-only plans on Android. As with [isNoaPaywallEnabled], the
/// server decides whether a plan is shown.
bool get isNoaPlansEnabled => isNoaPaywallEnabled || isNoaPlansViewOnly;

/// One plan as the App Store sells it in the user's storefront.
class NoaPlanOffer {
  const NoaPlanOffer({required this.plan, required this.product});

  final NoaPlanProduct plan;
  final SK2Product product;
}

class NoaPlanOffers {
  const NoaPlanOffers({required this.offers, required this.storefront});

  final List<NoaPlanOffer> offers;

  /// App Store country, ISO 3166-1 alpha-3 (e.g. `USA`).
  final String storefront;

  NoaPlanOffer? find(NoaPlanTier tier, NoaBillingPeriod period) {
    for (final o in offers) {
      if (o.plan.tier == tier && o.plan.period == period) {
        return o;
      }
    }
    return null;
  }
}

@Riverpod(keepAlive: true)
BillingApi billingApi(Ref ref) => BillingApi(ref.read(apiClientProvider));

@Riverpod(keepAlive: true)
AppStoreBillingService appStoreBillingService(Ref ref) {
  return AppStoreBillingService(
    deliver: (transaction) async {
      final appState = ref.read(appStateManagerProvider);
      final userId = appState.userId;
      if (!appState.isLoggedIn || userId == null || userId.isEmpty) {
        // Sent again after the next sign-in.
        return const AppStoreDeliveryResult.retryLater();
      }
      if (!await _belongsToSignedInAccount(ref, transaction)) {
        // Another Noa account's renewal or unconfirmed purchase on this
        // phone: keep it for that account instead of sending it as this one.
        return const AppStoreDeliveryResult.retryLater();
      }
      try {
        final entitlement = await ref
            .read(billingApiProvider)
            .submitTransaction(transaction);
        ref
            .read(noaEntitlementNotifierProvider.notifier)
            .applyFromServer(entitlement, userId: userId);
        return const AppStoreDeliveryResult.confirmed();
      } catch (e) {
        if (BillingApi.isPermanent(e)) {
          final api = e as ApiException;
          return AppStoreDeliveryResult.rejected(
            errorCode: api.errorCode,
            message: api.message,
          );
        }
        _log.info('Transaction ${transaction.id} will be retried: $e');
        return const AppStoreDeliveryResult.retryLater();
      }
    },
  );
}

/// Updates and renewals carry the token of the Noa account that bought them.
/// A restore is sent as asked (the server answers an ownership conflict) and
/// a purchase always carries this account's token.
Future<bool> _belongsToSignedInAccount(
  Ref ref,
  AppStoreTransaction transaction,
) async {
  final token = transaction.appAccountToken;
  if (transaction.reason != AppStoreTransactionReason.update ||
      token == null ||
      token.isEmpty) {
    return true;
  }
  try {
    final entitlement = await ref
        .read(noaEntitlementNotifierProvider.future)
        .timeout(const Duration(seconds: 20));
    final mine = entitlement?.appAccountToken;
    return mine != null && mine.toLowerCase() == token.toLowerCase();
  } catch (_) {
    // Plan not loaded: decide on the next attempt.
    return false;
  }
}

/// The signed-in account's plan, or null when signed out or subscriptions
/// are off. Rebuilds for each account.
@Riverpod(keepAlive: true)
class NoaEntitlementNotifier extends _$NoaEntitlementNotifier {
  String? _userId;

  /// Bumped by every fetch and server answer, so an older fetch that
  /// finishes late never replaces a newer plan (e.g. right after a purchase).
  int _version = 0;

  /// This account's newest server answer since [build] started; never a
  /// previous account's plan.
  NoaEntitlement? _latest;

  /// The server has subscriptions off: no plan, and no asking again until
  /// the next launch or sign-in.
  bool _serviceOff = false;

  @override
  Future<NoaEntitlement?> build() async {
    final userId = ref.watch(
      appStateManagerProvider.select((s) => s.isLoggedIn ? s.userId : null),
    );
    _userId = userId;
    final version = ++_version;
    _latest = null;
    _serviceOff = false;
    if (!isNoaPlansEnabled || userId == null || userId.isEmpty) {
      return null;
    }
    final NoaEntitlement fetched;
    try {
      fetched = await ref.read(billingApiProvider).entitlement();
    } catch (e) {
      if (BillingApi.isServiceOff(e)) {
        _log.info('App Store subscriptions are off on this server');
        _serviceOff = true;
        return null;
      }
      rethrow;
    }
    // A purchase answer or refresh for this account landed meanwhile.
    final latest = _latest;
    return version != _version && latest != null ? latest : fetched;
  }

  /// Fetches the plan again. A failed refresh keeps the last known plan.
  Future<void> refresh() async {
    final userId = _userId;
    if (!isNoaPlansEnabled || _serviceOff || userId == null || userId.isEmpty) {
      return;
    }
    final version = ++_version;
    try {
      final entitlement = await ref.read(billingApiProvider).entitlement();
      if (version == _version && _userId == userId) {
        _show(entitlement);
      }
    } catch (e, st) {
      _log.info('Entitlement refresh failed: $e');
      if (version == _version && _userId == userId && state.value == null) {
        state = AsyncError(e, st);
      }
    }
  }

  /// Takes a plan the server returned for [userId]; ignored when another
  /// account signed in meanwhile.
  void applyFromServer(NoaEntitlement entitlement, {required String userId}) {
    if (_userId != userId) {
      return;
    }
    _version++;
    _show(entitlement);
  }

  void _show(NoaEntitlement entitlement) {
    final previous = state.value;
    _latest = entitlement;
    state = AsyncData(entitlement);
    if (previous != null &&
        _planRank(entitlement.plan) > _planRank(previous.plan)) {
      // A user blocked by the daily limit just paid for more: without this
      // the app keeps dropping their input until the agent reports again.
      ref.read(quotaNotifierProvider.notifier).clearExceededAfterUpgrade();
      SubscriptionLimitPrompt.notifyAccessUnblocked();
      // The fraction against the new limit.
      unawaited(ref.read(quotaNotifierProvider.notifier).refreshFromServer());
    }
    if (previous != null &&
        (previous.plan != entitlement.plan ||
            previous.expiresAt != entitlement.expiresAt ||
            previous.inGraceUntil != entitlement.inGraceUntil)) {
      // `/me/` carries plan and planExpiry too. Best effort: a failure here
      // must never turn a confirmed purchase into a retry.
      try {
        unawaited(
          ref
              .read(profileProvider.notifier)
              .reload()
              .then<void>(
                (_) {},
                onError: (Object e) => _log.info('Profile reload failed: $e'),
              ),
        );
      } catch (e) {
        _log.info('Profile reload failed: $e');
      }
    }
  }
}

int _planRank(String plan) => switch (plan) {
  'pro' => 2,
  'plus' => 1,
  _ => 0,
};

/// What other screens show about the account's plan.
class NoaPlanSummary {
  const NoaPlanSummary({
    required this.title,
    required this.detail,
    required this.hasPaymentProblem,
    required this.isAppStore,
    required this.canBuyInApp,
    required this.renewsWithAppStore,
  });

  /// e.g. `Noa Plus`.
  final String title;

  /// e.g. `Monthly · Renews on Dec 1, 2026`.
  final String? detail;
  final bool hasPaymentProblem;

  /// Billed by Apple: manage and cancel in the Apple Account.
  final bool isAppStore;
  final bool canBuyInApp;

  /// Apple keeps charging after the Noa account is deleted.
  final bool renewsWithAppStore;
}

/// Null while the plan is unknown (loading, error, signed out, or
/// subscriptions are off).
@riverpod
NoaPlanSummary? noaPlanSummary(Ref ref) {
  final entitlement = ref.watch(noaEntitlementNotifierProvider).value;
  if (entitlement == null) {
    return null;
  }
  return NoaPlanSummary(
    title: NoaPlanLabels.planName(entitlement),
    detail: isNoaPlansViewOnly && entitlement.isWebsitePlan
        ? 'Billed outside the app'
        : NoaPlanLabels.statusLine(entitlement),
    hasPaymentProblem: entitlement.hasPaymentProblem,
    isAppStore: entitlement.isAppStore && entitlement.isPaid,
    canBuyInApp: !entitlement.blocksPurchase,
    renewsWithAppStore: entitlement.hasRenewingAppStorePlan,
  );
}

/// Starts App Store transaction handling for a signed-in account and sends
/// unconfirmed purchases again when the app returns to the foreground. On
/// Android (view-only plans) it only fetches the plan again, so a plan
/// bought elsewhere shows up.
final appStoreBillingBootstrapProvider = Provider<void>((ref) {
  if (!isNoaPlansEnabled) {
    return;
  }
  if (isNoaPaywallEnabled) {
    ref.listen<String?>(
      appStateManagerProvider.select((s) => s.isLoggedIn ? s.userId : null),
      (previous, userId) {
        if (userId == null || userId.isEmpty) {
          return;
        }
        // Each sign-in (also an account switch) re-sends what is unconfirmed.
        unawaited(ref.read(appStoreBillingServiceProvider).start());
      },
      fireImmediately: true,
    );
  }
  // Resume and socket reconnect often fire together: one refresh. Missed
  // plan-change messages are not replayed, so the plan is fetched again.
  Timer? debounce;
  void catchUp() {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 800), () {
      if (!ref.read(appStateManagerProvider).isLoggedIn) {
        return;
      }
      if (isNoaPaywallEnabled) {
        unawaited(
          ref.read(appStoreBillingServiceProvider).redeliverUnfinished(),
        );
      }
      unawaited(ref.read(noaEntitlementNotifierProvider.notifier).refresh());
    });
  }

  ref.listen<bool>(appStateManagerProvider.select((s) => s.isForeground), (
    previous,
    isForeground,
  ) {
    if (previous == false && isForeground) {
      catchUp();
    }
  });
  // `container.listen`: the realtime service reads the message router, which
  // reads the plan notifier — no graph edge back to this provider.
  final socketSub = ref.container.listen<bool>(
    realtimeConnectionServiceProvider.select((s) => s.isConnected),
    (previous, connected) {
      if (connected && previous == false) {
        catchUp();
      }
    },
  );
  ref.onDispose(() {
    debounce?.cancel();
    socketSub.close();
  });
});

/// Products from the App Store, in [NoaPlanCatalog] order. Missing products
/// (not yet approved, or the Paid Applications Agreement is inactive) are
/// left out.
@riverpod
Future<NoaPlanOffers> noaPlanOffers(Ref ref) async {
  final service = ref.watch(appStoreBillingServiceProvider);
  final products = await service.loadProducts();
  // Only US-only extras depend on it; without it, show the plans in the
  // default layout.
  var storefront = '';
  try {
    storefront = await service.storefrontCountry();
  } catch (e) {
    _log.info('Reading the App Store country failed: $e');
  }
  final byId = {for (final p in products) p.id: p};
  final offers = <NoaPlanOffer>[
    for (final plan in NoaPlanCatalog.all)
      if (byId[plan.id] != null)
        NoaPlanOffer(plan: plan, product: byId[plan.id]!),
  ];
  return NoaPlanOffers(offers: offers, storefront: storefront);
}
