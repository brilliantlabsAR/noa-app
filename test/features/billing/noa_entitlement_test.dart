import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/features/billing/models/noa_entitlement.dart';
import 'package:noa/features/billing/models/noa_plan_choice.dart';
import 'package:noa/features/billing/models/noa_plan_labels.dart';
import 'package:noa/features/billing/models/noa_plan_product.dart';
import 'package:noa/features/billing/services/app_store_billing_service.dart';
import 'package:noa/features/billing/services/billing_api.dart';
import 'package:noa/features/billing/utils/noa_billing_messages.dart';

const _token = '6f1c2a3b-4d5e-4f60-8a7b-9c0d1e2f3a4b';

Map<String, dynamic> _appleJson({
  String plan = 'plus',
  String interval = 'monthly',
  String status = 'active',
  bool willRenew = true,
  String productId = 'xyz.brilliant.noa.plus.monthly',
  String? pendingProductId,
  String? inGraceUntil,
  bool canBuyInApp = true,
}) => {
  'plan': plan,
  'interval': interval,
  'source': 'apple',
  'status': status,
  'expires_at': '2026-12-01T12:00:00+00:00',
  'will_renew': willRenew,
  'pending_plan': null,
  'product_id': productId,
  'pending_product_id': pendingProductId,
  'pending_interval': null,
  'in_grace_until': inGraceUntil,
  'can_buy_in_app': canBuyInApp,
  'apple_app_account_token': _token,
  'environment': 'Sandbox',
  'management_url': 'https://apps.apple.com/account/subscriptions',
  'billing_conflict': false,
};

final _expires = DateTime.parse('2026-12-01T12:00:00+00:00').toLocal();

void main() {
  group('NoaEntitlement.fromJson', () {
    test('reads the documented App Store response', () {
      final e = NoaEntitlement.fromJson(_appleJson());
      expect(e.plan, 'plus');
      expect(e.tier, NoaPlanTier.plus);
      expect(e.isPaid, isTrue);
      expect(e.isAppStore, isTrue);
      expect(e.expiresAt, _expires);
      expect(e.willRenew, isTrue);
      expect(e.appAccountToken, _token);
      expect(e.currentProduct?.id, 'xyz.brilliant.noa.plus.monthly');
      expect(e.hasRenewingAppStorePlan, isTrue);
      expect(e.hasPaymentProblem, isFalse);
    });

    test('only a paid Airwallex plan is a website plan', () {
      NoaEntitlement parse(Map<String, dynamic> json) =>
          NoaEntitlement.fromJson(json);
      expect(
        parse({'plan': 'plus', 'source': 'airwallex'}).isWebsitePlan,
        isTrue,
      );
      expect(parse(_appleJson()).isWebsitePlan, isFalse);
      expect(
        parse({'plan': 'free', 'source': 'airwallex'}).isWebsitePlan,
        isFalse,
      );
      expect(
        parse({
          'plan': 'plus',
          'source': 'airwallex',
          'plan_promo': {'applied': true, 'promo': 'halo_first_connect'},
        }).isWebsitePlan,
        isFalse,
      );
    });

    test('a free account has no product and nothing renewing', () {
      final e = NoaEntitlement.fromJson({
        'plan': 'free',
        'interval': null,
        'source': 'free',
        'status': 'expired',
        'expires_at': null,
        'will_renew': false,
        'can_buy_in_app': true,
        'apple_app_account_token': _token,
      });
      expect(e.isPaid, isFalse);
      expect(e.tier, isNull);
      expect(e.currentProduct, isNull);
      expect(e.hasRenewingAppStorePlan, isFalse);
      expect(e.canBuyInApp, isTrue);
    });

    test('missing and malformed fields fall back instead of throwing', () {
      final e = NoaEntitlement.fromJson({
        'plan': 42,
        'expires_at': 'not a date',
        'apple_app_account_token': 'not-a-uuid',
        'can_buy_in_app': 'yes',
      });
      expect(e.plan, 'free');
      expect(e.expiresAt, isNull);
      // StoreKit would drop a non-UUID token and leave the purchase unlinked.
      expect(e.appAccountToken, isNull);
      // Only an explicit false blocks App Store purchases.
      expect(e.canBuyInApp, isTrue);
    });

    test('an unknown product id is not treated as a Noa plan', () {
      final e = NoaEntitlement.fromJson(
        _appleJson(productId: 'xyz.brilliant.noa.other'),
      );
      expect(e.currentProduct, isNull);
    });

    test('grace and billing retry are payment problems', () {
      expect(
        NoaEntitlement.fromJson(_appleJson(status: 'grace')).hasPaymentProblem,
        isTrue,
      );
      expect(
        NoaEntitlement.fromJson(_appleJson(status: 'billing_retry'))
            .hasPaymentProblem,
        isTrue,
      );
    });

    test('unknown renewal status is not shown as ending', () {
      final e = NoaEntitlement.fromJson({..._appleJson(), 'will_renew': null});
      expect(e.willRenew, isNull);
      // Deleting the account must still warn: it may renew.
      expect(e.hasRenewingAppStorePlan, isTrue);
      expect(NoaPlanLabels.statusLine(e), 'Monthly');
    });

    test('a billing conflict blocks further purchases', () {
      final e = NoaEntitlement.fromJson({
        ..._appleJson(),
        'billing_conflict': true,
      });
      expect(e.blocksPurchase, isTrue);
    });

    test('a cancelled plan is no longer renewing with Apple', () {
      final e = NoaEntitlement.fromJson(_appleJson(willRenew: false));
      expect(e.hasRenewingAppStorePlan, isFalse);
    });
  });

  group('NoaPlanLabels dates', () {
    final now = DateTime(2026, 11, 1, 22, 0);

    test('a later day reads "on <date>"', () {
      expect(
        NoaPlanLabels.onDate(DateTime(2026, 12, 1, 9), now: now),
        startsWith('on '),
      );
    });

    test('today shows the time (sandbox periods last minutes)', () {
      final today = DateTime(2026, 11, 1, 22, 25);
      expect(NoaPlanLabels.date(today, now: now), startsWith('today at '));
      expect(NoaPlanLabels.onDate(today, now: now), startsWith('today at '));
    });
  });

  group('NoaPlanLabels.statusLine', () {
    test('free has no status line', () {
      expect(NoaPlanLabels.statusLine(NoaEntitlement.free), isNull);
    });

    // GET /api/billing/entitlement/ during the Halo free week.
    Map<String, dynamic> promoJson({bool applied = true}) => {
      'plan': 'plus',
      'billing_plan': 'free',
      'source': 'free',
      'status': 'expired',
      'can_buy_in_app': true,
      'plan_promo': {
        'promo': 'halo_first_connect',
        'plan': 'plus',
        'expires_at': '2026-12-01T12:00:00+00:00',
        'applied': applied,
      },
    };

    test('a Halo free week says so, not billed outside the App Store', () {
      final e = NoaEntitlement.fromJson(promoJson());
      expect(e.isPromo, isTrue);
      expect(e.promoUntil, _expires);
      expect(e.blocksPurchase, isFalse);
      expect(
        NoaPlanLabels.statusLine(e),
        'Free week from your Halo · Ends on ${NoaPlanLabels.date(_expires)}',
      );
    });

    test('a promo not applied (or none) changes nothing', () {
      final notApplied = NoaEntitlement.fromJson(promoJson(applied: false));
      expect(notApplied.isPromo, isFalse);
      expect(
        NoaPlanLabels.statusLine(notApplied),
        'Billed outside the App Store',
      );
      expect(NoaEntitlement.fromJson(_appleJson()).isPromo, isFalse);
    });

    test('renewing, ending and scheduled change', () {
      final date = NoaPlanLabels.date(_expires);
      expect(
        NoaPlanLabels.statusLine(NoaEntitlement.fromJson(_appleJson())),
        'Monthly · Renews on $date',
      );
      expect(
        NoaPlanLabels.statusLine(
          NoaEntitlement.fromJson(_appleJson(willRenew: false)),
        ),
        'Monthly · Ends on $date',
      );
      expect(
        NoaPlanLabels.statusLine(
          NoaEntitlement.fromJson(
            _appleJson(
              plan: 'pro',
              productId: 'xyz.brilliant.noa.pro.monthly',
              pendingProductId: 'xyz.brilliant.noa.plus.monthly',
            ),
          ),
        ),
        'Monthly · Changes to Noa Plus (monthly) on $date',
      );
    });

    test('payment problem names the grace deadline', () {
      final line = NoaPlanLabels.statusLine(
        NoaEntitlement.fromJson(
          _appleJson(
            status: 'grace',
            inGraceUntil: '2026-12-17T12:00:00+00:00',
          ),
        ),
      );
      expect(line, contains('Update your payment method by'));
    });

    test('website plans say they are billed outside the App Store', () {
      final e = NoaEntitlement.fromJson({
        ..._appleJson(),
        'source': 'airwallex',
        'product_id': null,
        'can_buy_in_app': false,
      });
      expect(NoaPlanLabels.statusLine(e), 'Billed outside the App Store');
    });
  });

  group('NoaPlanChoice', () {
    final plusMonthly = NoaPlanCatalog.find(
      NoaPlanTier.plus,
      NoaBillingPeriod.monthly,
    );
    final proMonthly = NoaPlanCatalog.find(
      NoaPlanTier.pro,
      NoaBillingPeriod.monthly,
    );
    final free = NoaEntitlement.fromJson({
      'plan': 'free',
      'apple_app_account_token': _token,
    });

    NoaPlanChoice choice(
      NoaPlanProduct? selected,
      NoaEntitlement? entitlement, {
      bool busy = false,
    }) => NoaPlanChoice(
      selected: selected,
      entitlement: entitlement,
      priceLabel: r'$11.99 / month',
      busy: busy,
    );

    test('a free account can subscribe', () {
      final c = choice(plusMonthly, free);
      expect(c.canSubscribe, isTrue);
      expect(c.buttonLabel, r'Subscribe for $11.99 / month');
    });

    test('nothing can be bought before the plan (and token) loaded', () {
      expect(choice(plusMonthly, null).canSubscribe, isFalse);
      final noToken = NoaEntitlement.fromJson({'plan': 'free'});
      expect(choice(plusMonthly, noToken).canSubscribe, isFalse);
    });

    test('the current plan cannot be bought again', () {
      final c = choice(plusMonthly, NoaEntitlement.fromJson(_appleJson()));
      expect(c.canSubscribe, isFalse);
      expect(c.buttonLabel, 'Your current plan');
    });

    test('another plan is a switch', () {
      final c = choice(proMonthly, NoaEntitlement.fromJson(_appleJson()));
      expect(c.canSubscribe, isTrue);
      expect(c.buttonLabel, r'Switch for $11.99 / month');
    });

    test('a scheduled plan is not bought twice', () {
      final e = NoaEntitlement.fromJson(
        _appleJson(
          plan: 'pro',
          productId: 'xyz.brilliant.noa.pro.monthly',
          pendingProductId: 'xyz.brilliant.noa.plus.monthly',
        ),
      );
      final c = choice(plusMonthly, e);
      expect(c.canSubscribe, isFalse);
      expect(c.buttonLabel, 'Already scheduled');
      expect(
        NoaPlanChoice.badgeFor(plusMonthly, e),
        'From ${NoaPlanLabels.date(_expires)}',
      );
      expect(NoaPlanChoice.badgeFor(proMonthly, e), 'Current plan');
    });

    test('website subscribers cannot buy in the app', () {
      final e = NoaEntitlement.fromJson(_appleJson(canBuyInApp: false));
      expect(choice(proMonthly, e).canSubscribe, isFalse);
    });

    test('busy blocks a second purchase', () {
      expect(choice(plusMonthly, free, busy: true).canSubscribe, isFalse);
    });
  });

  group('BillingApi.isPermanent', () {
    ApiException error(int status, String? code) => ApiException(
      type: ApiExceptionType.unknown,
      message: 'm',
      statusCode: status,
      errorCode: code,
    );

    test('ownership and product failures are permanent', () {
      expect(
        BillingApi.isPermanent(
          error(409, 'apple_subscription_linked_to_other_account'),
        ),
        isTrue,
      );
      expect(
        BillingApi.isPermanent(error(422, 'apple_unsupported_ownership')),
        isTrue,
      );
    });

    test('outages, server setup errors, auth and the network are retried', () {
      expect(BillingApi.isPermanent(error(503, 'apple_iap_disabled')), isFalse);
      expect(BillingApi.isPermanent(error(503, 'apple_unavailable')), isFalse);
      expect(
        BillingApi.isPermanent(error(503, 'apple_not_configured')),
        isFalse,
      );
      // Also returned when the server's app ID or verifier is misconfigured.
      expect(BillingApi.isPermanent(error(400, 'apple_wrong_app')), isFalse);
      expect(
        BillingApi.isPermanent(error(400, 'apple_invalid_signature')),
        isFalse,
      );
      expect(BillingApi.isPermanent(error(422, 'validation_error')), isFalse);
      // Also raised when Apple's status response does not match yet.
      expect(
        BillingApi.isPermanent(error(400, 'apple_invalid_payload')),
        isFalse,
      );
      expect(BillingApi.isPermanent(error(401, null)), isFalse);
      expect(BillingApi.isPermanent(ApiException.network()), isFalse);
      expect(BillingApi.isPermanent(StateError('x')), isFalse);
    });
  });

  group('NoaBillingMessages', () {
    test('confirmed purchase names the plan', () {
      expect(
        NoaBillingMessages.afterPurchase(
          const AppStorePurchaseResult(AppStorePurchaseOutcome.confirmed),
          NoaEntitlement.fromJson(_appleJson()),
        ),
        "You're on Noa Plus.",
      );
    });

    test('a scheduled downgrade says when it starts', () {
      final message = NoaBillingMessages.afterPurchase(
        const AppStorePurchaseResult(AppStorePurchaseOutcome.confirmed),
        NoaEntitlement.fromJson(
          _appleJson(
            plan: 'pro',
            productId: 'xyz.brilliant.noa.pro.monthly',
            pendingProductId: 'xyz.brilliant.noa.plus.monthly',
          ),
        ),
      );
      expect(message, startsWith('Done. You switch to Noa Plus (monthly) on'));
    });

    test('cancel shows nothing; rejection uses the server text', () {
      expect(
        NoaBillingMessages.afterPurchase(
          const AppStorePurchaseResult(AppStorePurchaseOutcome.cancelled),
          null,
        ),
        isNull,
      );
      expect(
        NoaBillingMessages.afterPurchase(
          const AppStorePurchaseResult(
            AppStorePurchaseOutcome.rejected,
            delivery: AppStoreDeliveryResult.rejected(
              errorCode: 'apple_subscription_linked_to_other_account',
              message: 'Linked to another Noa account.',
            ),
          ),
          null,
        ),
        'Linked to another Noa account.',
      );
    });

    test('restore results', () {
      expect(
        NoaBillingMessages.afterRestore(
          const AppStoreRestoreResult([]),
          NoaEntitlement.free,
        ),
        'No active Noa subscription was found for this Apple Account.',
      );
      expect(
        NoaBillingMessages.afterRestore(
          const AppStoreRestoreResult([AppStoreDeliveryResult.confirmed()]),
          NoaEntitlement.fromJson(_appleJson()),
        ),
        'Restored: Noa Plus.',
      );
      // An old subscription linked elsewhere does not hide the own plan.
      expect(
        NoaBillingMessages.afterRestore(
          const AppStoreRestoreResult([
            AppStoreDeliveryResult.rejected(
              errorCode: 'apple_subscription_linked_to_other_account',
            ),
          ]),
          NoaEntitlement.fromJson(_appleJson()),
        ),
        'Restored: Noa Plus.',
      );
      expect(
        NoaBillingMessages.afterRestore(
          const AppStoreRestoreResult([AppStoreDeliveryResult.retryLater()]),
          NoaEntitlement.free,
        ),
        startsWith('Could not confirm your purchases'),
      );
    });
  });
}
