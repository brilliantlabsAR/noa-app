import 'package:noa/features/billing/models/noa_plan_product.dart';

/// The account's effective Noa plan from `GET /api/billing/entitlement/`
/// (also returned by `POST /api/billing/apple/transactions/`).
///
/// Parsing is lenient: missing or unexpected fields fall back to the free
/// plan instead of throwing, so a server change never breaks Settings.
class NoaEntitlement {
  const NoaEntitlement({
    required this.plan,
    required this.source,
    required this.status,
    required this.canBuyInApp,
    required this.billingConflict,
    this.interval,
    this.willRenew,
    this.expiresAt,
    this.pendingPlan,
    this.productId,
    this.pendingProductId,
    this.pendingInterval,
    this.inGraceUntil,
    this.appAccountToken,
    this.environment,
    this.promo,
    this.promoUntil,
  });

  static const free = NoaEntitlement(
    plan: 'free',
    source: 'free',
    status: 'expired',
    willRenew: false,
    canBuyInApp: true,
    billingConflict: false,
  );

  /// `free`, `plus` or `pro`.
  final String plan;

  /// `monthly` / `yearly` for App Store plans, else null.
  final String? interval;

  /// `apple`, `airwallex`, … or `free`.
  final String source;

  /// `active`, `grace`, `billing_retry`, `revoked`, `expired`, or a website
  /// provider's status.
  final String status;

  /// End of the paid period. Grace has its own deadline, [inGraceUntil].
  final DateTime? expiresAt;

  /// Null when Apple's renewal status is unknown.
  final bool? willRenew;

  /// Plan the subscription switches to at the next renewal (downgrade or
  /// period change), e.g. `plus`.
  final String? pendingPlan;
  final String? productId;
  final String? pendingProductId;
  final String? pendingInterval;
  final DateTime? inGraceUntil;

  /// False when a website subscription already grants access.
  final bool canBuyInApp;

  /// Stable per-account UUID, passed to StoreKit on every purchase.
  final String? appAccountToken;

  /// `Production` / `Sandbox` for App Store plans.
  final String? environment;

  /// More than one provider currently grants access.
  final bool billingConflict;

  /// The promo giving this plan right now (`plan_promo.promo` when
  /// `applied`), e.g. `halo_first_connect`; null when none does.
  final String? promo;

  /// When [promo] ends.
  final DateTime? promoUntil;

  bool get isPromo => promo != null;

  factory NoaEntitlement.fromJson(Map<String, dynamic> json) {
    final rawPromo = json['plan_promo'];
    // Only a promo that gives the plan counts (a paid plan above it does not).
    final promo = rawPromo is Map && rawPromo['applied'] == true
        ? rawPromo
        : null;
    return NoaEntitlement(
      plan: _string(json['plan']) ?? 'free',
      interval: _string(json['interval']),
      source: _string(json['source']) ?? 'free',
      status: _string(json['status']) ?? 'expired',
      expiresAt: _date(json['expires_at']),
      willRenew: json['will_renew'] is bool ? json['will_renew'] as bool : null,
      pendingPlan: _string(json['pending_plan']),
      productId: _string(json['product_id']),
      pendingProductId: _string(json['pending_product_id']),
      pendingInterval: _string(json['pending_interval']),
      inGraceUntil: _date(json['in_grace_until']),
      canBuyInApp: json['can_buy_in_app'] != false,
      appAccountToken: _uuid(json['apple_app_account_token']),
      environment: _string(json['environment']),
      billingConflict: json['billing_conflict'] == true,
      promo: promo == null ? null : _string(promo['promo']) ?? 'promo',
      promoUntil: promo == null ? null : _date(promo['expires_at']),
    );
  }

  NoaPlanTier? get tier => switch (plan) {
    'plus' => NoaPlanTier.plus,
    'pro' => NoaPlanTier.pro,
    _ => null,
  };

  bool get isPaid => tier != null;

  /// Not the opposite of [isPaid], which misses plans the app does not sell.
  bool get isFree => plan == 'free';

  bool get isAppStore => source == 'apple';

  /// A paid plan bought on the website (Airwallex checkout).
  bool get isWebsitePlan => isPaid && source == 'airwallex' && !isPromo;

  /// The App Store product this account is on right now, if any.
  NoaPlanProduct? get currentProduct {
    if (!isAppStore || !isPaid) {
      return null;
    }
    final id = productId;
    return id == null ? null : NoaPlanCatalog.byId(id);
  }

  NoaPlanProduct? get pendingProduct {
    final id = pendingProductId;
    return id == null ? null : NoaPlanCatalog.byId(id);
  }

  /// Apple could not charge the renewal. Access continues during grace.
  bool get hasPaymentProblem =>
      isAppStore && (status == 'grace' || status == 'billing_retry');

  /// Paid plans held by more than one provider: only support can sort it
  /// out, so no further purchase is offered.
  bool get blocksPurchase => !canBuyInApp || billingConflict;

  /// The App Store keeps charging this account until it is cancelled with
  /// Apple (or may: renewal unknown); deleting the Noa account does not
  /// stop it.
  bool get hasRenewingAppStorePlan =>
      isAppStore &&
      willRenew != false &&
      (status == 'active' || status == 'grace' || status == 'billing_retry');

  static String? _string(Object? value) {
    if (value is String) {
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }
    return null;
  }

  static DateTime? _date(Object? value) {
    final raw = _string(value);
    return raw == null ? null : DateTime.tryParse(raw)?.toLocal();
  }

  static final _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  /// StoreKit silently drops a token that is not a UUID, which would make the
  /// purchase unlinkable, so anything else is treated as missing.
  static String? _uuid(Object? value) {
    final raw = _string(value);
    return raw != null && _uuidPattern.hasMatch(raw) ? raw : null;
  }
}
