import 'package:intl/intl.dart';
import 'package:noa/features/billing/models/noa_entitlement.dart';
import 'package:noa/features/billing/models/noa_plan_product.dart';
import 'package:noa/models/api/halo_connection_promo.dart';

/// User-facing names and status lines for Noa plans.
abstract final class NoaPlanLabels {
  static String tierName(NoaPlanTier tier) => switch (tier) {
    NoaPlanTier.plus => 'Noa Plus',
    NoaPlanTier.pro => 'Noa Pro',
  };

  static String planName(NoaEntitlement entitlement) {
    final tier = entitlement.tier;
    return tier == null ? 'Noa Standard' : tierName(tier);
  }

  static String periodName(NoaBillingPeriod period) => switch (period) {
    NoaBillingPeriod.monthly => 'Monthly',
    NoaBillingPeriod.yearly => 'Yearly',
  };

  static String productName(NoaPlanProduct product) =>
      '${tierName(product.tier)} (${periodName(product.period).toLowerCase()})';

  /// `Dec 1, 2026`, or `today at 10:25 PM` (sandbox periods last minutes).
  static String date(DateTime value, {DateTime? now}) {
    if (_isToday(value, now ?? DateTime.now())) {
      return 'today at ${DateFormat.jm().format(value)}';
    }
    return DateFormat.yMMMd().format(value);
  }

  /// `on Dec 1, 2026`, or `today at 10:25 PM`.
  static String onDate(DateTime value, {DateTime? now}) {
    final text = date(value, now: now);
    return _isToday(value, now ?? DateTime.now()) ? text : 'on $text';
  }

  static bool _isToday(DateTime value, DateTime now) =>
      value.year == now.year &&
      value.month == now.month &&
      value.day == now.day;

  /// A free plan from a promo, and when it ends (not "billed outside the
  /// App Store": nothing is billed).
  static String _promoLine(NoaEntitlement entitlement) {
    final what = entitlement.promo == HaloConnectionPromo.haloFirstConnect
        ? 'Free week from your Halo'
        : 'Free trial';
    final until = entitlement.promoUntil;
    return until == null ? what : '$what · Ends ${onDate(until)}';
  }

  /// One line under the plan name, or null when there is nothing to add.
  static String? statusLine(NoaEntitlement entitlement) {
    if (!entitlement.isPaid) {
      return null;
    }
    if (entitlement.isPromo) {
      return _promoLine(entitlement);
    }
    if (!entitlement.isAppStore) {
      return 'Billed outside the App Store';
    }
    if (entitlement.hasPaymentProblem) {
      final grace = entitlement.inGraceUntil;
      return grace == null
          ? 'Apple could not renew your plan. Update your payment method in '
                'your Apple Account.'
          : 'Apple could not renew your plan. Update your payment method by '
                '${date(grace)} to keep it.';
    }
    final expires = entitlement.expiresAt;
    final period = entitlement.currentProduct?.period;
    final prefix = period == null ? '' : '${periodName(period)} · ';
    final pending = entitlement.pendingProduct;
    if (pending != null && entitlement.willRenew != false && expires != null) {
      return '${prefix}Changes to ${productName(pending)} ${onDate(expires)}';
    }
    if (expires == null || entitlement.willRenew == null) {
      return period == null ? null : periodName(period);
    }
    return entitlement.willRenew!
        ? '${prefix}Renews ${onDate(expires)}'
        : '${prefix}Ends ${onDate(expires)}';
  }
}
