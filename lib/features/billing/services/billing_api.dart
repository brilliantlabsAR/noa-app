import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/features/billing/models/noa_entitlement.dart';
import 'package:noa/features/billing/services/app_store_billing_service.dart';

/// NoaAPI billing endpoints for App Store subscriptions.
class BillingApi {
  const BillingApi(this._client);

  final ApiClient _client;

  /// Server errors that will never succeed on retry. The transaction is
  /// finished so StoreKit stops handing it back; the server still learns of
  /// the subscription from Apple's notifications. Codes that can also mean a
  /// server setup problem (wrong app ID, verifier, environments, product
  /// mapping) are retried instead: retrying never loses a purchase.
  /// `apple_invalid_payload` is retried too: the server also raises it when
  /// Apple's status response does not match the transaction, which can pass
  /// on a later try.
  static const permanentErrorCodes = {
    'apple_invalid_product_type',
    'apple_unsupported_ownership',
    'apple_subscription_linked_to_other_account',
    'apple_payload_too_large',
  };

  Future<NoaEntitlement> entitlement() async {
    final response = await _client.get<NoaEntitlement>(
      ApiEndpoints.billingEntitlement,
      fromJson: NoaEntitlement.fromJson,
    );
    return response.dataOrThrow;
  }

  /// Sends a signed transaction. Throws [ApiException] on failure.
  Future<NoaEntitlement> submitTransaction(
    AppStoreTransaction transaction,
  ) async {
    final response = await _client.post<NoaEntitlement>(
      ApiEndpoints.billingAppleTransactions,
      fromJson: NoaEntitlement.fromJson,
      data: {
        'signed_transaction': transaction.jws,
        'reason': transaction.reason.name,
        'product_id': transaction.productId,
        'transaction_id': transaction.id.toString(),
      },
    );
    return response.dataOrThrow;
  }

  /// The server has App Store subscriptions switched off (or does not have
  /// the endpoint yet): the app shows no plan screens at all.
  static bool isServiceOff(Object error) {
    if (error is! ApiException) {
      return false;
    }
    return error.statusCode == 404 ||
        const {
          'apple_iap_disabled',
          'apple_not_configured',
          'billing_plan_not_configured',
        }.contains(error.errorCode);
  }

  /// True when retrying [error] can never succeed.
  static bool isPermanent(Object error) {
    if (error is! ApiException) {
      return false;
    }
    return permanentErrorCodes.contains(error.errorCode);
  }
}
