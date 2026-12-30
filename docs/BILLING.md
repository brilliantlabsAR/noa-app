# Billing and quota

How Noa sells plans, checks what an account may use, and shows daily usage.

## 1. What it does

- **Plans.** There are three plans: Noa Standard (free), Noa Plus and Noa Pro.
  The server decides which plan an account has. The app reads it from
  `GET /api/billing/entitlement/` (`NoaEntitlement`).
- **In-app purchase (iOS only).** Plus and Pro are sold as auto-renewing
  App Store subscriptions with StoreKit 2, through the
  `in_app_purchase_storekit` plugin (`pubspec.yaml`). There is one monthly
  and one yearly product per paid plan (`NoaPlanCatalog.all` in
  `lib/features/billing/models/noa_plan_product.dart`).
- **Server verification.** Every StoreKit transaction is sent as a signed JWS
  to the server. A transaction is finished with StoreKit only after the server
  confirmed it or refused it for good. A paid purchase is never lost to a
  crash, a lost network or a server outage.
- **Daily quota.** Every plan has a daily usage allowance. The app never knows
  the limit itself. It only sees `usage`, a fraction of today's limit
  (`0.0` to `1.0` and above), and `exceeded`. The limits live on the server.
- **Quota bar.** `QuotaUsageGauge` shows the fraction, a caption and the reset
  time. When the limit is reached, a "Daily limit reached" dialog offers
  Settings and, where plans are sold, the plans screen.

The marketing text on the plan cards (`NoaPlanCard`) and the paywall header
(`NoaPlansPage`) describes the plans in words. No code path reads a numeric
limit from it.

## 2. Main files

| File | Role |
|------|------|
| `lib/features/billing/services/app_store_billing_service.dart` | `AppStoreBillingService`: StoreKit 2 listener, `buy`, `restore`, `redeliverUnfinished`, `showManageSubscriptions`. `StoreKitGateway` wraps the plugin so tests can fake it. |
| `lib/features/billing/services/billing_api.dart` | `BillingApi`: the two billing endpoints, `isServiceOff`, `isPermanent`, `permanentErrorCodes`. |
| `lib/features/billing/providers/app_store_billing_provider.dart` | `isNoaPaywallEnabled`, `appStoreBillingServiceProvider` (the delivery callback), `NoaEntitlementNotifier`, `noaPlanSummaryProvider`, `appStoreBillingBootstrapProvider`, `noaPlanOffersProvider`. |
| `lib/features/billing/models/noa_entitlement.dart` | `NoaEntitlement`: lenient JSON parsing, `isPaid`, `isAppStore`, `hasPaymentProblem`, `blocksPurchase`, `hasRenewingAppStorePlan`. |
| `lib/features/billing/models/noa_plan_product.dart` | `NoaPlanTier`, `NoaBillingPeriod`, `NoaPlanCatalog` (product IDs). |
| `lib/features/billing/models/noa_plan_choice.dart` | `NoaPlanChoice`: whether Subscribe is allowed, button label, card badge. |
| `lib/features/billing/models/noa_plan_labels.dart` | `NoaPlanLabels`: plan names and the status line (renews, ends, payment problem, promo). |
| `lib/features/billing/utils/noa_billing_messages.dart` | `NoaBillingMessages`: text shown after a purchase or restore. |
| `lib/features/billing/ui/pages/noa_plans_page.dart` | `NoaPlansPage`: the paywall at `RouteConstants.plans`. |
| `lib/features/billing/widgets/` | `NoaPlanOffersSection`, `NoaPlanCard`, `NoaCurrentPlanBanner`. |
| `lib/features/profile/widgets/settings_plan_section.dart` | `SettingsPlanSection`: Settings "PLAN" row, See Plans, Manage Subscription. |
| `lib/providers/quota_provider.dart` | `QuotaState`, `QuotaSnapshot`, `QuotaNotifier` (all quota sources, persistence, ordering). |
| `lib/core/utils/subscription_access.dart` | `isClientQuotaBlocked` (voice gate), `isOverDailyQuota` (paid features gate). |
| `lib/core/utils/quota_display.dart` | Gauge title, percent, bar value, reset captions, spoken limit message. |
| `lib/core/utils/quota_api_error.dart` | `isQuotaExceededApiError`, `showGameQuotaErrorIfNeeded`. |
| `lib/widgets/quota_usage_gauge.dart` | `QuotaUsageGauge`: the quota bar. |
| `lib/widgets/subscription_limit_dialog.dart` | `SubscriptionLimitPrompt`, `showSubscriptionLimitDialog`. |
| `lib/core/api/endpoints.dart` | `ApiEndpoints.billingEntitlement`, `billingAppleTransactions`, `userQuota`. |
| `lib/core/api/repositories/profile_repository.dart` | `fetchQuota()` for `GET /api/users/me/quota/`. |
| `lib/core/constants/fcm_types.dart` | `BillingFcmTypes`: plan-change pushes and the realtime twin. |

## 3. Server contract

All paths come from `ApiEndpoints` in `lib/core/api/endpoints.dart`. All calls
use the signed-in user's JWT through `ApiClient`.

### `GET /api/billing/entitlement/` (`billingEntitlement`)

Returns the account's effective plan. `NoaEntitlement.fromJson` reads:

| Field | Meaning in the app |
|-------|--------------------|
| `plan` | `free`, `plus` or `pro`. Missing means `free`. |
| `interval` | `monthly` / `yearly` for App Store plans. |
| `source` | `apple`, a website provider name, or `free`. |
| `status` | `active`, `grace`, `billing_retry`, `revoked`, `expired`, or a website provider status. |
| `expires_at`, `in_grace_until` | End of the paid period and end of grace. |
| `will_renew` | Null when Apple's renewal status is unknown. |
| `product_id`, `pending_product_id`, `pending_plan`, `pending_interval` | Current product and the one that starts at the next renewal. |
| `can_buy_in_app` | False when a website subscription already grants access. |
| `billing_conflict` | More than one provider grants access. Blocks purchases. |
| `apple_app_account_token` | Per-account UUID passed to StoreKit. Ignored unless it is a valid UUID. |
| `environment` | `Production` or `Sandbox` for App Store plans. |
| `management_url` | Parsed, not used by any screen today. |
| `plan_promo` | `{applied, promo, expires_at}`. Counts only when `applied` is true. |

Parsing never throws. Missing or odd fields fall back to free-plan values.

The app treats subscriptions as **off on this server** (no plan screens) when
the call returns HTTP 404 or one of `apple_iap_disabled`,
`apple_not_configured`, `billing_plan_not_configured`
(`BillingApi.isServiceOff`).

### `POST /api/billing/apple/transactions/` (`billingAppleTransactions`)

Body sent by `BillingApi.submitTransaction`:

```json
{
  "signed_transaction": "<JWS from StoreKit>",
  "reason": "purchase | restore | update",
  "product_id": "<App Store product id>",
  "transaction_id": "<StoreKit transaction id as a string>"
}
```

Returns the entitlement after the server verified the transaction (same shape
as above). Error codes in `BillingApi.permanentErrorCodes` are final: the
transaction is finished and the user sees a message. Every other error is
retried later.

### Quota

- `GET /api/users/me/quota/` (`userQuota`): `{usage, exceeded, plan,
  resets_at, updated_at}`. A body wrapped in `data` is also accepted. A 503
  `quota_unavailable` keeps the last shown value.
- Realtime socket message `quota.updated`
  (`RealtimeAppMessageTypes.quotaUpdated`): same fields.
- LiveKit agent participant attribute `quota`
  (`lib/controllers/livekit/livekit_room_manager.dart`): `{usage, plan,
  updated_at}` and optional `exceeded`.
- Feature endpoints refuse with HTTP 402 or error code `quota_exceeded`
  (`isQuotaExceededApiError`).

`QuotaNotifier` merges all three sources. It drops a reading with an older
`updated_at`, keeps the higher usage before `resets_at` unless the `plan`
changed, and stores a per-user `QuotaSnapshot` for at most 24 hours.

### Plan-change messages

`BillingFcmTypes` lists the push types (`category: billing`) and the realtime
type `billing.plan_changed`. `AppMessageRouter` refetches the entitlement on
each one. It does not trust the payload. Tapping a billing push opens the
plans screen when plans are sold.

## 4. Flows

### Buy

1. The user opens `/plans` from Settings > Plan > See Plans, from "See plans"
   in the limit dialog, or from a billing push.
2. `noaPlanOffersProvider` loads the StoreKit products for
   `NoaPlanCatalog.ids`. Products the App Store does not return are left out.
   With none, the page says plans are not available.
3. Subscribe is enabled only when `NoaPlanChoice.canSubscribe` is true: an
   account token is present, `blocksPurchase` is false, and the product is
   not the current or scheduled one.
4. `AppStoreBillingService.buy` allows one purchase at a time. It first reads
   `Transaction.all`. If this Apple Account has a live Noa subscription with
   another account's token, it stops with
   `apple_subscription_linked_to_other_account` before Apple's sheet opens.
5. StoreKit runs the purchase with `appAccountToken`. Pending (Ask to Buy) and
   cancelled return at once.
6. The signed transaction arrives in `onTransactionsUpdated` and is posted with
   `reason: purchase`. `buy` waits up to `confirmTimeout` for the server. After
   that it reports `awaitingServer` and delivery carries on in the background.
7. On success `NoaEntitlementNotifier.applyFromServer` shows the new plan. On
   an upgrade it clears the client quota block
   (`clearExceededAfterUpgrade`), refetches the quota, and reloads the profile.

### Restore

`AppStoreBillingService.restore` calls `AppStore.sync()` (may ask for the
Apple Account password), then `restorePurchases()`, waits `restoreSettle`, and
posts every unfinished transaction with `reason: restore`. The page then
refreshes the entitlement and shows `NoaBillingMessages.afterRestore`.

### Renew, change and expire

- `appStoreBillingBootstrapProvider` (read in `lib/main.dart`) starts the
  StoreKit listener on each sign-in and re-sends unfinished transactions.
- Renewals and purchases on other devices arrive as `reason: update`. The
  delivery callback sends an update only when its token matches the
  signed-in account (`_belongsToSignedInAccount`). Otherwise it waits.
- On app resume and on realtime socket reconnect (800 ms debounce) the app
  calls `redeliverUnfinished()` and refreshes the entitlement. A transaction
  the server asked to retry backs off from `retryBackoff` up to
  `maxRetryBackoff`.
- The server owns expiry, grace and refunds. The app shows
  `NoaPlanLabels.statusLine`: renews on, ends on, changes to, or a payment
  problem during `grace` / `billing_retry`.
- Manage Subscription opens Apple's sheet and falls back to Apple's web page
  (`showManageSubscriptions`). The delete-account dialog warns when
  `renewsWithAppStore` is true.

### Quota reached

1. A source reports `exceeded`, or a feature call returns 402 /
   `quota_exceeded` (`QuotaNotifier.markExceeded`).
2. Two gates read it. `isClientQuotaBlocked` stops voice input (wake word,
   chat, agent photo frames) except in a BYOK session.
   `isOverDailyQuota` stops paid features (NPC create, story, cloud AI steps)
   in every session.
3. `SubscriptionLimitPrompt.showIfNeeded` shows the dialog once per blocked
   stretch. Actions: Dismiss, Open Settings, and See plans only when
   `noaPlanSummaryProvider` is not null.
4. The quota resets at UTC midnight. The UI shows the reset in local time
   (`quotaResetCaption`). The gauge warns from `usage >= 0.85`
   (`QuotaState.isNearLimit`).

## 5. Platform notes

- **iOS.** `isNoaPaywallEnabled` is `Platform.isIOS`. Plan screens still show
  only after the server returns a plan.
- **Android.** View-only plans (`isNoaPlansViewOnly`): the Plan section, "See
  plans" and `/plans` show the current plan and what each plan includes, with
  no prices, purchase, Restore or link to buy (`NoaPlanInfoSection`). A plan
  bought on the website reads "Billed outside the app"; an App Store plan says
  to manage it on an iPhone (`NoaAppleBilledNote`). StoreKit is never used.
- **Plans billed outside the App Store.** The app opens no web checkout and
  has no link to buy outside the App Store (`SubscriptionLimitPrompt`). A
  plan with a non-`apple` source shows "Billed outside the App Store". When
  `can_buy_in_app` is false or `billing_conflict` is true, Subscribe is hidden.
- **Promos.** A promo plan shows its own status line (`NoaPlanLabels`), not a
  billing line.
- **Sign-out.** `quotaNotifierProvider` and `noaEntitlementNotifierProvider`
  are in `lib/core/state/user_scope_registry.dart`, so one account's plan and
  token never show for the next.
- `NoaPlanOffers.isUsStorefront` exists but no screen uses it today.

## 6. How to test

Unit tests (run with `fvm flutter test <path>`):

| Path | Covers |
|------|--------|
| `test/features/billing/app_store_billing_service_test.dart` | Delivery, finish rules, retries, purchase and restore outcomes, with a fake `StoreKitGateway`. |
| `test/features/billing/noa_entitlement_test.dart` | `NoaEntitlement.fromJson` and its getters. |
| `test/features/billing/noa_plan_info_section_test.dart` | View-only plans: nothing to buy, the Apple billing note. |
| `test/features/billing/noa_entitlement_provider_test.dart` | `NoaEntitlementNotifier`: per-account load, service off, late fetches. |
| `test/services/messaging/app_message_deduper_billing_test.dart` | Each plan change is handled once. |
| `test/providers/quota_provider_test.dart` | `QuotaState`, BYOK, `QuotaNotifier` merging and persistence. |
| `test/core/utils/quota_display_test.dart` | Gauge labels and reset captions. |
| `test/core/utils/quota_api_error_test.dart` | 402 and `quota_exceeded` detection. |

Host tests set `debugNoaPaywallEnabledOverride` to turn subscriptions on off
iOS, and `debugNoaPlansViewOnlyOverride` to turn view-only plans on off
Android.

StoreKit sandbox:

1. The repo has no StoreKit configuration file. Test against the App Store
   sandbox on a real iPhone.
2. Use a build whose server has Apple in-app purchase switched on. Otherwise
   the Plan section stays hidden (see `isServiceOff`).
3. Sign in to Noa, then open Settings > Plan > See Plans. Buy with a Sandbox
   Apple Account. The entitlement `environment` should read `Sandbox`.
4. Check Restore Purchases, Manage Subscription, and a plan change. Sandbox
   renewal periods are short, so renewals and expiry come within minutes.
5. To test the "linked to another account" path, buy on one Noa account, sign
   in to another with the same Sandbox Apple Account, and try to buy again.

## 7. Related docs

- `docs/FLAVOURS.md`: which server a build talks to.
- `docs/VOICE_MODES.md`: the agent `quota` attribute and the `quota_exceeded` event.
- `docs/CODEBASE_STRUCTURE.md`: feature folder rules.
