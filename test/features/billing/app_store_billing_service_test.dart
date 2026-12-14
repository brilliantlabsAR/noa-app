import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase_storekit/store_kit_2_wrappers.dart';
import 'package:noa/features/billing/services/app_store_billing_service.dart';

const _plus = 'xyz.brilliant.noa.plus.monthly';
const _pro = 'xyz.brilliant.noa.pro.monthly';
const _token = '6f1c2a3b-4d5e-4f60-8a7b-9c0d1e2f3a4b';

class _FakeGateway implements StoreKitGateway {
  final finished = <int>[];
  final unfinished = <SK2Transaction>[];
  final all = <SK2Transaction>[];
  bool restoreThrows = false;
  int listenCalls = 0;
  bool syncThrows = false;
  bool finishThrows = false;
  String? lastToken;

  /// Runs inside [purchase] before it returns, like StoreKit's callback.
  void Function()? duringPurchase;
  Object? purchaseError;
  SK2ProductPurchaseResult purchaseResult = SK2ProductPurchaseResult.success;
  List<SK2TransactionMessage> restored = [];
  late AppStoreBillingService service;

  @override
  void listen(InAppPurchase2CallbackAPI callback) => listenCalls++;

  @override
  Future<List<SK2Product>> products(List<String> ids) async => [];

  @override
  Future<String> storefrontCountry() async => 'USA';

  @override
  Future<SK2ProductPurchaseResult> purchase(
    String productId, {
    required String appAccountToken,
  }) async {
    lastToken = appAccountToken;
    if (purchaseError != null) {
      throw purchaseError!;
    }
    duringPurchase?.call();
    return purchaseResult;
  }

  @override
  Future<List<SK2Transaction>> unfinishedTransactions() async =>
      List.of(unfinished);

  @override
  Future<List<SK2Transaction>> transactions() async => List.of(all);

  @override
  Future<void> sync() async {
    if (syncThrows) {
      throw PlatformException(code: 'storekit2_failed_to_sync_to_app_store');
    }
  }

  @override
  Future<void> restorePurchases() async {
    // StoreKit posts the restored transactions after returning.
    final batch = restored;
    scheduleMicrotask(() => service.onTransactionsUpdated(batch));
    if (restoreThrows) {
      throw PlatformException(code: 'storekit2_restore_failed');
    }
  }

  @override
  Future<void> finish(int id) async {
    if (finishThrows) {
      throw PlatformException(code: 'finish_failed');
    }
    finished.add(id);
    unfinished.removeWhere((t) => t.id == '$id');
  }

  @override
  Future<void> showManageSubscriptions() async {}
}

SK2TransactionMessage _message(
  int id, {
  String productId = _plus,
  SK2PurchaseStatusMessage status = SK2PurchaseStatusMessage.purchased,
  String? jws = 'jws',
}) => SK2TransactionMessage(
  id: id,
  originalId: id,
  productId: productId,
  receiptData: jws,
  appAccountToken: _token,
  status: status,
);

SK2Transaction _unfinished(
  int id, {
  String productId = _plus,
  String? token = _token,
  String? expirationDate,
}) => SK2Transaction(
  id: '$id',
  originalId: '$id',
  productId: productId,
  purchaseDate: '0',
  expirationDate: expirationDate,
  appAccountToken: token,
  receiptData: 'jws',
);

String _inDays(int days) => DateTime.now()
    .add(Duration(days: days))
    .millisecondsSinceEpoch
    .toDouble()
    .toString();

void main() {
  late _FakeGateway gateway;
  late List<AppStoreTransaction> sent;
  late FutureOr<AppStoreDeliveryResult> Function(AppStoreTransaction) reply;
  late AppStoreBillingService service;
  late DateTime now;

  setUp(() {
    now = DateTime(2026, 11, 2, 12);
    gateway = _FakeGateway();
    sent = [];
    reply = (_) => const AppStoreDeliveryResult.confirmed();
    service = AppStoreBillingService(
      gateway: gateway,
      confirmTimeout: const Duration(milliseconds: 200),
      restoreSettle: Duration.zero,
      purchaseSettle: const Duration(milliseconds: 20),
      clock: () => now,
      deliver: (t) async {
        sent.add(t);
        return reply(t);
      },
    );
    gateway.service = service;
  });

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  group('delivery', () {
    test('a confirmed transaction is finished', () async {
      service.onTransactionsUpdated([_message(1)]);
      await settle();
      expect(sent.single.reason, AppStoreTransactionReason.update);
      expect(gateway.finished, [1]);
    });

    test('retry later keeps it unfinished', () async {
      reply = (_) => const AppStoreDeliveryResult.retryLater();
      service.onTransactionsUpdated([_message(1)]);
      await settle();
      expect(sent, hasLength(1));
      expect(gateway.finished, isEmpty);
    });

    test('a delivery that throws is retried later, never finished', () async {
      reply = (_) => throw StateError('boom');
      service.onTransactionsUpdated([_message(1)]);
      await settle();
      expect(gateway.finished, isEmpty);
    });

    test('a permanent rejection is finished so it stops coming back', () async {
      reply = (_) => const AppStoreDeliveryResult.rejected(
        errorCode: 'apple_subscription_linked_to_other_account',
      );
      service.onTransactionsUpdated([_message(1)]);
      await settle();
      expect(gateway.finished, [1]);
    });

    test('unknown products, pending and empty messages are ignored', () async {
      service.onTransactionsUpdated([
        _message(1, productId: 'com.other.product'),
        _message(0, status: SK2PurchaseStatusMessage.pending, jws: null),
        _message(0, status: SK2PurchaseStatusMessage.cancelled, jws: null),
        _message(2, jws: ''),
      ]);
      await settle();
      expect(sent, isEmpty);
      expect(gateway.finished, isEmpty);
    });

    test('the same transaction in flight is sent once', () async {
      final gate = Completer<AppStoreDeliveryResult>();
      reply = (_) => gate.future;
      service.onTransactionsUpdated([_message(1)]);
      service.onTransactionsUpdated([_message(1)]);
      gateway.unfinished.add(_unfinished(1));
      final redeliver = service.redeliverUnfinished();
      gate.complete(const AppStoreDeliveryResult.confirmed());
      await redeliver;
      await settle();
      expect(sent, hasLength(1));
      expect(gateway.finished, [1]);
    });

    test('a failed finish still reports confirmed', () async {
      gateway.finishThrows = true;
      service.onTransactionsUpdated([_message(1)]);
      await settle();
      expect(sent, hasLength(1));
    });
  });

  group('start and redelivery', () {
    test('start listens once and re-sends unfinished every time', () async {
      reply = (_) => const AppStoreDeliveryResult.retryLater();
      gateway.unfinished.add(_unfinished(7));
      await service.start();
      await service.start();
      expect(gateway.listenCalls, 1);
      expect(sent.map((t) => t.id), [7, 7]);
      expect(sent.first.reason, AppStoreTransactionReason.update);
    });

    test('catch-up backs off after a retry, doubling up to the cap', () async {
      reply = (_) => const AppStoreDeliveryResult.retryLater();
      gateway.unfinished.add(_unfinished(7));
      await service.redeliverUnfinished();
      await service.redeliverUnfinished();
      expect(sent, hasLength(1));

      now = now.add(const Duration(minutes: 1));
      await service.redeliverUnfinished();
      expect(sent, hasLength(2));

      // Second retry waits 2 minutes.
      now = now.add(const Duration(minutes: 1));
      await service.redeliverUnfinished();
      expect(sent, hasLength(2));
      now = now.add(const Duration(minutes: 1));
      await service.redeliverUnfinished();
      expect(sent, hasLength(3));

      for (var i = 0; i < 6; i++) {
        now = now.add(AppStoreBillingService.maxRetryBackoff);
        await service.redeliverUnfinished();
      }
      expect(sent, hasLength(9));
    });

    test('start and StoreKit updates skip the backoff', () async {
      reply = (_) => const AppStoreDeliveryResult.retryLater();
      gateway.unfinished.add(_unfinished(7));
      await service.redeliverUnfinished();
      await service.start();
      service.onTransactionsUpdated([_message(7)]);
      await settle();
      expect(sent, hasLength(3));
    });

    test('a confirm after retries clears the backoff', () async {
      reply = (_) => const AppStoreDeliveryResult.retryLater();
      gateway.unfinished.add(_unfinished(7));
      await service.redeliverUnfinished();
      reply = (_) => const AppStoreDeliveryResult.confirmed();
      await service.start();
      expect(gateway.finished, [7]);
    });
  });

  group('buy', () {
    test('passes the account token and waits for the server', () async {
      gateway.duringPurchase = () =>
          service.onTransactionsUpdated([_message(10)]);
      final result = await service.buy(_plus, appAccountToken: _token);
      expect(gateway.lastToken, _token);
      expect(result.outcome, AppStorePurchaseOutcome.confirmed);
      expect(sent.single.reason, AppStoreTransactionReason.purchase);
      expect(gateway.finished, [10]);
    });

    test('the transaction may arrive after purchase returns', () async {
      final buy = service.buy(_plus, appAccountToken: _token);
      await settle();
      service.onTransactionsUpdated([_message(11)]);
      final result = await buy;
      expect(result.outcome, AppStorePurchaseOutcome.confirmed);
    });

    test('an upgrade to another product is still this purchase', () async {
      gateway.duringPurchase = () =>
          service.onTransactionsUpdated([_message(12, productId: _pro)]);
      final result = await service.buy(_pro, appAccountToken: _token);
      expect(result.outcome, AppStorePurchaseOutcome.confirmed);
      expect(sent.single.productId, _pro);
    });

    test(
      'a renewal arriving during the purchase is not taken for it',
      () async {
        reply = (t) => t.id == 30
            ? const AppStoreDeliveryResult.rejected(errorCode: 'x')
            : const AppStoreDeliveryResult.confirmed();
        gateway.duringPurchase = () => service.onTransactionsUpdated([
          _message(30, productId: _pro),
          _message(31),
        ]);
        final result = await service.buy(_plus, appAccountToken: _token);
        expect(result.outcome, AppStorePurchaseOutcome.confirmed);
        final reasons = {for (final t in sent) t.id: t.reason};
        expect(reasons[30], AppStoreTransactionReason.update);
        expect(reasons[31], AppStoreTransactionReason.purchase);
      },
    );

    test('a plan change naming another product still completes', () async {
      gateway.duringPurchase = () =>
          service.onTransactionsUpdated([_message(32, productId: _pro)]);
      final result = await service.buy(_plus, appAccountToken: _token);
      expect(result.outcome, AppStorePurchaseOutcome.confirmed);
    });

    test(
      'blocked when the Apple Account pays for another Noa account',
      () async {
        gateway.all.add(
          _unfinished(
            40,
            token: 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee',
            expirationDate: _inDays(10),
          ),
        );
        final result = await service.buy(_pro, appAccountToken: _token);
        expect(result.outcome, AppStorePurchaseOutcome.rejected);
        expect(
          result.delivery?.errorCode,
          AppStoreBillingService.linkedToOtherAccount,
        );
        expect(gateway.lastToken, isNull);
      },
    );

    test(
      'own (any case), expired or tokenless subscriptions do not block',
      () async {
        gateway.all.addAll([
          _unfinished(
            41,
            token: _token.toUpperCase(),
            expirationDate: _inDays(10),
          ),
          _unfinished(
            42,
            token: 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee',
            expirationDate: _inDays(-1),
          ),
          _unfinished(43, token: null, expirationDate: _inDays(10)),
        ]);
        gateway.purchaseResult = SK2ProductPurchaseResult.userCancelled;
        final result = await service.buy(_pro, appAccountToken: _token);
        expect(result.outcome, AppStorePurchaseOutcome.cancelled);
        expect(gateway.lastToken, _token);
      },
    );

    test('a server rejection is reported with its code', () async {
      reply = (_) => const AppStoreDeliveryResult.rejected(
        errorCode: 'apple_unsupported_ownership',
      );
      gateway.duringPurchase = () =>
          service.onTransactionsUpdated([_message(13)]);
      final result = await service.buy(_plus, appAccountToken: _token);
      expect(result.outcome, AppStorePurchaseOutcome.rejected);
      expect(result.delivery?.errorCode, 'apple_unsupported_ownership');
    });

    test('no server answer in time means awaiting the server', () async {
      reply = (_) => const AppStoreDeliveryResult.retryLater();
      gateway.duringPurchase = () =>
          service.onTransactionsUpdated([_message(14)]);
      final result = await service.buy(_plus, appAccountToken: _token);
      expect(result.outcome, AppStorePurchaseOutcome.awaitingServer);
      expect(gateway.finished, isEmpty);
    });

    test('no transaction at all times out as awaiting the server', () async {
      final result = await service.buy(_plus, appAccountToken: _token);
      expect(result.outcome, AppStorePurchaseOutcome.awaitingServer);
    });

    test('cancel and Ask to Buy send nothing', () async {
      gateway.purchaseResult = SK2ProductPurchaseResult.userCancelled;
      expect(
        (await service.buy(_plus, appAccountToken: _token)).outcome,
        AppStorePurchaseOutcome.cancelled,
      );
      gateway.purchaseResult = SK2ProductPurchaseResult.pending;
      expect(
        (await service.buy(_plus, appAccountToken: _token)).outcome,
        AppStorePurchaseOutcome.pending,
      );
      expect(sent, isEmpty);
    });

    test('an unfinished earlier purchase is re-sent', () async {
      gateway.purchaseError = PlatformException(
        code: 'storekit_duplicate_product_object',
      );
      gateway.unfinished.add(_unfinished(15));
      final result = await service.buy(_plus, appAccountToken: _token);
      await settle();
      expect(result.outcome, AppStorePurchaseOutcome.awaitingServer);
      expect(sent.single.id, 15);
    });

    test('other StoreKit errors fail the purchase', () async {
      gateway.purchaseError = PlatformException(code: 'storekit2_failed');
      final result = await service.buy(_plus, appAccountToken: _token);
      expect(result.outcome, AppStorePurchaseOutcome.failed);
    });

    test('a second purchase while one is open is refused', () async {
      final first = service.buy(_plus, appAccountToken: _token);
      final second = await service.buy(_pro, appAccountToken: _token);
      expect(second.outcome, AppStorePurchaseOutcome.inProgress);
      service.onTransactionsUpdated([_message(16)]);
      expect((await first).outcome, AppStorePurchaseOutcome.confirmed);
    });

    test('a renewal outside a purchase is an update', () async {
      service.onTransactionsUpdated([_message(17)]);
      await settle();
      expect(sent.single.reason, AppStoreTransactionReason.update);
    });
  });

  group('restore', () {
    test(
      'sends current subscriptions as restore and collects results',
      () async {
        gateway.syncThrows = true;
        gateway.restored = [
          _message(20, status: SK2PurchaseStatusMessage.restored),
        ];
        reply = (_) => const AppStoreDeliveryResult.rejected(
          errorCode: 'apple_subscription_linked_to_other_account',
        );
        final result = await service.restore();
        expect(sent.single.reason, AppStoreTransactionReason.restore);
        expect(
          result.firstRejection?.errorCode,
          'apple_subscription_linked_to_other_account',
        );
      },
    );

    test('an unverified entry does not abort the restore', () async {
      gateway.restoreThrows = true;
      gateway.restored = [
        _message(21, status: SK2PurchaseStatusMessage.restored),
      ];
      final result = await service.restore();
      expect(result.deliveries.single.status, AppStoreDeliveryStatus.confirmed);
    });

    test('nothing to restore is an empty result', () async {
      final result = await service.restore();
      expect(result.deliveries, isEmpty);
      expect(result.firstRejection, isNull);
    });
  });
}
