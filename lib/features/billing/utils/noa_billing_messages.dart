import 'package:noa/features/billing/models/noa_entitlement.dart';
import 'package:noa/features/billing/models/noa_plan_labels.dart';
import 'package:noa/features/billing/services/app_store_billing_service.dart';

/// Paywall feedback after a purchase or restore.
abstract final class NoaBillingMessages {
  static const notConfirmedYet =
      'Purchase received. Your plan turns on as soon as it is confirmed. '
      'You can close this screen.';

  static String? afterPurchase(
    AppStorePurchaseResult result,
    NoaEntitlement? entitlement,
  ) {
    return switch (result.outcome) {
      AppStorePurchaseOutcome.confirmed => _confirmed(entitlement),
      AppStorePurchaseOutcome.pending =>
        'Waiting for approval. Your plan turns on once it is approved.',
      AppStorePurchaseOutcome.awaitingServer => notConfirmedYet,
      AppStorePurchaseOutcome.rejected => rejected(result.delivery),
      AppStorePurchaseOutcome.inProgress =>
        'A purchase is already in progress. Please wait for it to finish.',
      AppStorePurchaseOutcome.failed =>
        'The purchase did not go through. Please try again.',
      AppStorePurchaseOutcome.cancelled => null,
    };
  }

  static String afterRestore(
    AppStoreRestoreResult result,
    NoaEntitlement? entitlement,
  ) {
    // An old subscription linked elsewhere does not hide this account's own.
    if (entitlement != null && entitlement.isPaid && entitlement.isAppStore) {
      return 'Restored: ${NoaPlanLabels.planName(entitlement)}.';
    }
    final rejection = result.firstRejection;
    if (rejection != null) {
      return rejected(rejection);
    }
    if (result.anyRetryLater) {
      return 'Could not confirm your purchases right now. Please try again '
          'in a moment.';
    }
    return 'No active Noa subscription was found for this Apple Account.';
  }

  static String rejected(AppStoreDeliveryResult? delivery) {
    return switch (delivery?.errorCode) {
      // Written by the server for the user; names no other account.
      'apple_subscription_linked_to_other_account' =>
        delivery?.message ??
            'This subscription is linked to another Noa account. Please sign '
                'in to that account or contact support.',
      'apple_unsupported_ownership' =>
        'Subscriptions shared through Family Sharing cannot be used with '
            'Noa. Please subscribe with your own Apple Account.',
      _ =>
        'This purchase could not be verified. Please contact support so we '
            'can sort it out.',
    };
  }

  static String _confirmed(NoaEntitlement? entitlement) {
    if (entitlement == null || !entitlement.isPaid) {
      return notConfirmedYet;
    }
    final pending = entitlement.pendingProduct;
    final expires = entitlement.expiresAt;
    if (pending != null && expires != null) {
      // A downgrade or period change takes effect at the next renewal.
      return 'Done. You switch to ${NoaPlanLabels.productName(pending)} '
          '${NoaPlanLabels.onDate(expires)}.';
    }
    return "You're on ${NoaPlanLabels.planName(entitlement)}.";
  }
}
