import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:in_app_purchase_storekit/store_kit_2_wrappers.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/billing/models/noa_plan_product.dart';
import 'package:url_launcher/url_launcher.dart';

/// Why a transaction is sent to the server.
enum AppStoreTransactionReason { purchase, restore, update }

/// A signed App Store transaction for the server to verify (JWS from StoreKit).
class AppStoreTransaction {
  const AppStoreTransaction({
    required this.id,
    required this.productId,
    required this.jws,
    required this.reason,
    this.appAccountToken,
  });

  final int id;
  final String productId;
  final String jws;
  final AppStoreTransactionReason reason;
  final String? appAccountToken;
}

enum AppStoreDeliveryStatus {
  /// The server stored the transaction; it is finished with the App Store.
  confirmed,

  /// Offline, signed out or a server/Apple outage. The transaction stays
  /// unfinished and is sent again later.
  retryLater,

  /// The server can never accept it (e.g. linked to another Noa account).
  /// It is finished so StoreKit stops handing it back.
  rejected,
}

class AppStoreDeliveryResult {
  const AppStoreDeliveryResult._(this.status, {this.errorCode, this.message});

  const AppStoreDeliveryResult.confirmed()
    : this._(AppStoreDeliveryStatus.confirmed);

  const AppStoreDeliveryResult.retryLater()
    : this._(AppStoreDeliveryStatus.retryLater);

  const AppStoreDeliveryResult.rejected({String? errorCode, String? message})
    : this._(
        AppStoreDeliveryStatus.rejected,
        errorCode: errorCode,
        message: message,
      );

  final AppStoreDeliveryStatus status;
  final String? errorCode;

  /// Server text written for the user, when it sent one.
  final String? message;
}

/// Sends a transaction to the server and reports what it said.
typedef AppStoreTransactionDelivery = Future<AppStoreDeliveryResult> Function(
  AppStoreTransaction transaction,
);

enum AppStorePurchaseOutcome {
  /// Paid and confirmed by the server.
  confirmed,

  /// Waiting on Ask to Buy or a payment step outside the app.
  pending,
  cancelled,

  /// Paid, but the server has not confirmed it yet. It is retried in the
  /// background and the plan turns on when it is.
  awaitingServer,

  /// Paid, but the server refused it; see [AppStorePurchaseResult.delivery].
  rejected,

  /// Another purchase is still open; this one was not started.
  inProgress,
  failed,
}

class AppStorePurchaseResult {
  const AppStorePurchaseResult(this.outcome, {this.delivery});

  final AppStorePurchaseOutcome outcome;
  final AppStoreDeliveryResult? delivery;
}

class AppStoreRestoreResult {
  const AppStoreRestoreResult(this.deliveries);

  final List<AppStoreDeliveryResult> deliveries;

  AppStoreDeliveryResult? get firstRejection {
    for (final d in deliveries) {
      if (d.status == AppStoreDeliveryStatus.rejected) {
        return d;
      }
    }
    return null;
  }

  bool get anyRetryLater =>
      deliveries.any((d) => d.status == AppStoreDeliveryStatus.retryLater);
}

/// The StoreKit 2 calls [AppStoreBillingService] uses. Replaced in tests.
abstract interface class StoreKitGateway {
  void listen(InAppPurchase2CallbackAPI callback);
  Future<List<SK2Product>> products(List<String> ids);
  Future<String> storefrontCountry();
  Future<SK2ProductPurchaseResult> purchase(
    String productId, {
    required String appAccountToken,
  });
  Future<List<SK2Transaction>> unfinishedTransactions();

  /// Every transaction of this Apple Account for the app (Transaction.all).
  Future<List<SK2Transaction>> transactions();
  Future<void> sync();
  Future<void> restorePurchases();
  Future<void> finish(int id);
  Future<void> showManageSubscriptions();
}

class StoreKit2Gateway implements StoreKitGateway {
  const StoreKit2Gateway();

  @override
  void listen(InAppPurchase2CallbackAPI callback) {
    InAppPurchase2CallbackAPI.setUp(callback);
    SK2Transaction.startListeningToTransactions();
  }

  @override
  Future<List<SK2Product>> products(List<String> ids) =>
      SK2Product.products(ids);

  @override
  Future<String> storefrontCountry() => Storefront().countryCode();

  @override
  Future<SK2ProductPurchaseResult> purchase(
    String productId, {
    required String appAccountToken,
  }) {
    return SK2Product.purchase(
      productId,
      options: SK2ProductPurchaseOptions(appAccountToken: appAccountToken),
    );
  }

  @override
  Future<List<SK2Transaction>> unfinishedTransactions() =>
      SK2Transaction.unfinishedTransactions();

  @override
  Future<List<SK2Transaction>> transactions() => SK2Transaction.transactions();

  @override
  Future<void> sync() => AppStore().sync();

  @override
  Future<void> restorePurchases() => SK2Transaction.restorePurchases();

  @override
  Future<void> finish(int id) => SK2Transaction.finish(id);

  @override
  Future<void> showManageSubscriptions() =>
      AppStore().showManageSubscriptions();
}

/// StoreKit 2 purchases for the Noa Plans subscription group (iOS only).
///
/// A transaction is finished only after the server confirmed or permanently
/// refused it. Until then StoreKit keeps it unfinished and it is sent again
/// on the next [start], [redeliverUnfinished] or StoreKit update, so a crash,
/// lost network or server outage never loses a paid purchase. The routine
/// catch-up ([redeliverUnfinished]) backs off per transaction after the
/// server asks to retry, so one that keeps failing is not re-posted on every
/// resume.
class AppStoreBillingService implements InAppPurchase2CallbackAPI {
  AppStoreBillingService({
    required AppStoreTransactionDelivery deliver,
    StoreKitGateway gateway = const StoreKit2Gateway(),
    this.confirmTimeout = const Duration(seconds: 30),
    this.restoreSettle = const Duration(milliseconds: 600),
    this.purchaseSettle = const Duration(seconds: 1),
    this.clock = DateTime.now,
  }) : _deliver = deliver,
       _gateway = gateway;

  static final _log = Logger('AppStoreBillingService');

  final AppStoreTransactionDelivery _deliver;
  final StoreKitGateway _gateway;

  /// How long [buy] waits for the server before reporting
  /// [AppStorePurchaseOutcome.awaitingServer]; delivery carries on after.
  final Duration confirmTimeout;

  /// Time for StoreKit's restore callbacks to arrive after it returns.
  final Duration restoreSettle;

  /// Time for the purchased transaction to arrive after the purchase sheet
  /// returns (StoreKit posts it on a separate main-thread task).
  final Duration purchaseSettle;

  final DateTime Function() clock;

  /// First catch-up delay after a retry; doubles per retry up to
  /// [maxRetryBackoff].
  static const retryBackoff = Duration(minutes: 1);
  static const maxRetryBackoff = Duration(minutes: 30);

  /// Error code for a purchase refused before Apple's sheet opened.
  static const linkedToOtherAccount =
      'apple_subscription_linked_to_other_account';

  final Map<int, Future<AppStoreDeliveryResult>> _inFlight = {};
  final Map<int, int> _retries = {};
  final Map<int, DateTime> _retryAfter = {};
  bool _started = false;
  _PendingPurchase? _pendingPurchase;
  List<Future<AppStoreDeliveryResult?>>? _restoreDeliveries;

  static bool get isSupported => Platform.isIOS;

  /// Runs only the server delivery callback, without StoreKit.
  @visibleForTesting
  Future<AppStoreDeliveryResult> deliverForTest(
    AppStoreTransaction transaction,
  ) => _deliver(transaction);

  /// Listens for transaction updates (renewals, Ask to Buy approvals,
  /// purchases on another device) and sends unconfirmed transactions.
  /// Later calls (e.g. after signing in again) only re-send.
  Future<void> start() async {
    if (!_started) {
      _started = true;
      _gateway.listen(this);
    }
    // Sign-in can turn a retry into a confirm, so it skips the backoff.
    await _deliverUnfinished(AppStoreTransactionReason.update);
  }

  Future<List<SK2Product>> loadProducts() {
    return _gateway.products(NoaPlanCatalog.ids.toList());
  }

  /// ISO 3166-1 alpha-3 code of the App Store country (e.g. `USA`).
  Future<String> storefrontCountry() => _gateway.storefrontCountry();

  /// Shows Apple's purchase sheet and waits for the server to confirm.
  ///
  /// [appAccountToken] links the subscription to this Noa account; without
  /// it a purchase could not be recovered, so there is no tokenless buy.
  Future<AppStorePurchaseResult> buy(
    String productId, {
    required String appAccountToken,
  }) async {
    if (_pendingPurchase != null) {
      return const AppStorePurchaseResult(AppStorePurchaseOutcome.inProgress);
    }
    final pending = _PendingPurchase(productId);
    _pendingPurchase = pending;
    try {
      if (await _ownedByAnotherAccount(appAccountToken)) {
        // Apple would charge a plan change on a subscription the server then
        // refuses for this account.
        return const AppStorePurchaseResult(
          AppStorePurchaseOutcome.rejected,
          delivery: AppStoreDeliveryResult.rejected(
            errorCode: linkedToOtherAccount,
          ),
        );
      }
      final result = await _gateway.purchase(
        productId,
        appAccountToken: appAccountToken,
      );
      switch (result) {
        case SK2ProductPurchaseResult.pending:
          return const AppStorePurchaseResult(AppStorePurchaseOutcome.pending);
        case SK2ProductPurchaseResult.userCancelled:
          return const AppStorePurchaseResult(
            AppStorePurchaseOutcome.cancelled,
          );
        case SK2ProductPurchaseResult.success:
        case SK2ProductPurchaseResult.unverified:
          // StoreKit sends the signed transaction through
          // [onTransactionsUpdated]; the server decides whether it is valid.
          break;
      }
      final delivery = await _awaitPurchaseDelivery(pending);
      return AppStorePurchaseResult(switch (delivery.status) {
        AppStoreDeliveryStatus.confirmed => AppStorePurchaseOutcome.confirmed,
        AppStoreDeliveryStatus.rejected => AppStorePurchaseOutcome.rejected,
        AppStoreDeliveryStatus.retryLater =>
          AppStorePurchaseOutcome.awaitingServer,
      }, delivery: delivery);
    } on PlatformException catch (e) {
      if (e.code == 'storekit_duplicate_product_object') {
        // An earlier purchase of this product is still unconfirmed.
        unawaited(_deliverUnfinished(AppStoreTransactionReason.update));
        return const AppStorePurchaseResult(
          AppStorePurchaseOutcome.awaitingServer,
        );
      }
      _log.warning('Purchase of $productId failed: ${e.code} ${e.message}');
      return const AppStorePurchaseResult(AppStorePurchaseOutcome.failed);
    } catch (e, st) {
      _log.warning('Purchase of $productId failed', e, st);
      return const AppStorePurchaseResult(AppStorePurchaseOutcome.failed);
    } finally {
      if (identical(_pendingPurchase, pending)) {
        _pendingPurchase = null;
      }
    }
  }

  /// Syncs with the App Store (may ask for the Apple Account password), then
  /// sends this Apple Account's current subscriptions to the server.
  Future<AppStoreRestoreResult> restore() async {
    final deliveries = <Future<AppStoreDeliveryResult?>>[];
    _restoreDeliveries = deliveries;
    try {
      try {
        await _gateway.sync();
      } catch (e) {
        // Cancelled sign-in or offline: the local entitlements still restore.
        _log.info('App Store sync failed: $e');
      }
      try {
        await _gateway.restorePurchases();
      } catch (e) {
        // StoreKit fails the call when any entry is unverified; the
        // verified ones were already sent.
        _log.warning('Restore reported a failure: $e');
      }
      // Restored transactions arrive through [onTransactionsUpdated],
      // which can run just after restorePurchases returns.
      await Future<void>.delayed(restoreSettle);
      final unfinished = await _deliverUnfinished(
        AppStoreTransactionReason.restore,
      );
      return AppStoreRestoreResult([
        ...(await Future.wait(deliveries)).nonNulls,
        ...unfinished,
      ]);
    } finally {
      _restoreDeliveries = null;
    }
  }

  /// Sends anything StoreKit still holds unfinished (e.g. after the server
  /// was unreachable). Safe to call often; in-flight sends are shared, and a
  /// transaction the server asked to retry waits out its backoff.
  Future<void> redeliverUnfinished() async {
    await _deliverUnfinished(AppStoreTransactionReason.update, throttled: true);
  }

  static final manageSubscriptionsUri = Uri.parse(
    'https://apps.apple.com/account/subscriptions',
  );

  /// Apple's in-app subscription sheet, or its web page if that fails.
  Future<void> showManageSubscriptions() async {
    try {
      await _gateway.showManageSubscriptions();
    } catch (e) {
      _log.info('Manage subscriptions sheet failed: $e');
      await launchUrl(
        manageSubscriptionsUri,
        mode: LaunchMode.externalApplication,
      );
    }
  }

  @override
  void onTransactionsUpdated(List<SK2TransactionMessage> newTransactions) {
    for (final t in newTransactions) {
      final restored = t.status == SK2PurchaseStatusMessage.restored;
      final purchased = t.status == SK2PurchaseStatusMessage.purchased;
      final jws = t.receiptData;
      if ((!restored && !purchased) || jws == null || jws.isEmpty) {
        continue;
      }
      if (t.id <= 0) {
        continue;
      }
      // During [buy], the purchased transaction for the product being bought
      // is that purchase. A renewal or another device's purchase can arrive
      // meanwhile; it is kept only as a fallback for a plan change whose
      // transaction names a different product.
      final pending = _pendingPurchase;
      final isPurchase =
          purchased &&
          pending != null &&
          !pending.claimed &&
          t.productId == pending.productId;
      if (isPurchase) {
        pending.claimed = true;
      }
      final delivery = _deliverAndFinish(
        AppStoreTransaction(
          id: t.id,
          productId: t.productId,
          jws: jws,
          appAccountToken: t.appAccountToken,
          reason: restored
              ? AppStoreTransactionReason.restore
              : isPurchase
              ? AppStoreTransactionReason.purchase
              : AppStoreTransactionReason.update,
        ),
      );
      if (isPurchase) {
        unawaited(
          delivery.then((r) {
            if (!pending.result.isCompleted) {
              pending.result.complete(
                r ?? const AppStoreDeliveryResult.retryLater(),
              );
            }
          }),
        );
      }
      if (purchased && !isPurchase && pending != null) {
        pending.other ??= delivery;
      }
      if (restored) {
        _restoreDeliveries?.add(delivery);
      }
    }
  }

  Future<AppStoreDeliveryResult> _awaitPurchaseDelivery(
    _PendingPurchase pending,
  ) async {
    const notYet = AppStoreDeliveryResult.retryLater();
    if (!pending.claimed) {
      await Future<void>.delayed(purchaseSettle);
    }
    final other = pending.other;
    if (!pending.claimed && other != null) {
      final r = await other.timeout(confirmTimeout, onTimeout: () => notYet);
      return r ?? notYet;
    }
    return pending.result.future.timeout(
      confirmTimeout,
      onTimeout: () => notYet,
    );
  }

  /// True when this Apple Account has a live Noa subscription bought for a
  /// different Noa account. Unknown (StoreKit error, no token) is false.
  /// The plugin does not expose revocation, so a refunded subscription still
  /// blocks until its expiry; the server stays the authority.
  Future<bool> _ownedByAnotherAccount(String appAccountToken) async {
    final List<SK2Transaction> all;
    try {
      all = await _gateway.transactions();
    } catch (e) {
      _log.info('Reading App Store transactions failed: $e');
      return false;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final mine = appAccountToken.toLowerCase();
    for (final t in all) {
      final token = t.appAccountToken?.toLowerCase();
      final expires = double.tryParse(t.expirationDate ?? '');
      if (!NoaPlanCatalog.ids.contains(t.productId) ||
          token == null ||
          token.isEmpty ||
          expires == null ||
          expires <= now) {
        continue;
      }
      if (token != mine) {
        return true;
      }
    }
    return false;
  }

  Future<List<AppStoreDeliveryResult>> _deliverUnfinished(
    AppStoreTransactionReason reason, {
    bool throttled = false,
  }) async {
    final List<SK2Transaction> unfinished;
    try {
      unfinished = await _gateway.unfinishedTransactions();
    } catch (e, st) {
      _log.warning('Reading unfinished transactions failed', e, st);
      return const [];
    }
    final results = <AppStoreDeliveryResult>[];
    for (final t in unfinished) {
      final id = int.tryParse(t.id);
      final jws = t.receiptData;
      if (id == null || jws == null || jws.isEmpty) {
        continue;
      }
      final after = _retryAfter[id];
      if (throttled && after != null && clock().isBefore(after)) {
        continue;
      }
      final result = await _deliverAndFinish(
        AppStoreTransaction(
          id: id,
          productId: t.productId,
          jws: jws,
          appAccountToken: t.appAccountToken,
          reason: reason,
        ),
      );
      if (result != null) {
        results.add(result);
      }
    }
    return results;
  }

  /// Null when the product is not a Noa plan; it is left to StoreKit.
  Future<AppStoreDeliveryResult?> _deliverAndFinish(
    AppStoreTransaction transaction,
  ) {
    if (!NoaPlanCatalog.ids.contains(transaction.productId)) {
      _log.warning('Ignoring unknown product ${transaction.productId}');
      return Future.value();
    }
    final existing = _inFlight[transaction.id];
    if (existing != null) {
      return existing;
    }
    final future = _send(transaction);
    _inFlight[transaction.id] = future;
    return future.whenComplete(() => _inFlight.remove(transaction.id));
  }

  Future<AppStoreDeliveryResult> _send(AppStoreTransaction transaction) async {
    AppStoreDeliveryResult result;
    try {
      result = await _deliver(transaction);
    } catch (e, st) {
      _log.warning('Delivering transaction ${transaction.id} failed', e, st);
      result = const AppStoreDeliveryResult.retryLater();
    }
    switch (result.status) {
      case AppStoreDeliveryStatus.retryLater:
        final retries = (_retries[transaction.id] ?? 0) + 1;
        _retries[transaction.id] = retries;
        final wait = retryBackoff * (1 << (retries - 1).clamp(0, 5));
        _retryAfter[transaction.id] = clock().add(
          wait > maxRetryBackoff ? maxRetryBackoff : wait,
        );
        _log.info(
          'Transaction ${transaction.id} not confirmed by the server; '
          'StoreKit will hand it back later',
        );
        return result;
      case AppStoreDeliveryStatus.rejected:
        // A restore on the wrong Noa account gets 409 for the other account's
        // unfinished purchase and finishes it here. That is intended: the
        // server still links it to its owner from Apple's notifications by
        // appAccountToken, so no access is lost.
        _log.warning(
          'Transaction ${transaction.id} refused by the server: '
          '${result.errorCode}',
        );
      case AppStoreDeliveryStatus.confirmed:
        _log.info(
          'Transaction ${transaction.id} (${transaction.productId}) confirmed '
          '(${transaction.reason.name})',
        );
    }
    _retries.remove(transaction.id);
    _retryAfter.remove(transaction.id);
    try {
      await _gateway.finish(transaction.id);
    } catch (e, st) {
      // Still unfinished: it comes back and the server dedupes it.
      _log.warning('Finishing transaction ${transaction.id} failed', e, st);
    }
    return result;
  }
}

class _PendingPurchase {
  _PendingPurchase(this.productId);

  final String productId;
  final result = Completer<AppStoreDeliveryResult>();
  bool claimed = false;

  /// First other purchased transaction seen during the purchase.
  Future<AppStoreDeliveryResult?>? other;
}
