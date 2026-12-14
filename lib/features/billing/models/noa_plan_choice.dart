import 'package:noa/features/billing/models/noa_entitlement.dart';
import 'package:noa/features/billing/models/noa_plan_labels.dart';
import 'package:noa/features/billing/models/noa_plan_product.dart';

/// What the paywall offers for the selected product, given the account's
/// current plan.
class NoaPlanChoice {
  const NoaPlanChoice({
    required this.selected,
    required this.entitlement,
    required this.priceLabel,
    required this.busy,
  });

  /// The product the user picked, or null when the App Store did not
  /// return it.
  final NoaPlanProduct? selected;

  /// Null while loading or after a load error.
  final NoaEntitlement? entitlement;

  /// e.g. `$11.99 / month`.
  final String priceLabel;
  final bool busy;

  NoaPlanProduct? get _current => entitlement?.currentProduct;

  NoaPlanProduct? get _pending =>
      entitlement?.willRenew == false ? null : entitlement?.pendingProduct;

  bool get isCurrent => selected != null && selected!.id == _current?.id;

  /// Already chosen to start at the next renewal.
  bool get isScheduled => selected != null && selected!.id == _pending?.id;

  /// A purchase needs the account token so it is linked to this Noa account,
  /// and is never offered for the plan the account already has or has
  /// scheduled.
  bool get canSubscribe =>
      !busy &&
      selected != null &&
      entitlement != null &&
      !entitlement!.blocksPurchase &&
      entitlement!.appAccountToken != null &&
      !isCurrent &&
      !isScheduled;

  String get buttonLabel {
    if (selected == null) {
      return 'Subscribe';
    }
    if (isCurrent) {
      return 'Your current plan';
    }
    if (isScheduled) {
      return 'Already scheduled';
    }
    if (_current != null) {
      return 'Switch for $priceLabel';
    }
    return 'Subscribe for $priceLabel';
  }

  /// Tag on a plan card.
  static String? badgeFor(NoaPlanProduct product, NoaEntitlement? entitlement) {
    if (entitlement == null) {
      return null;
    }
    if (product.id == entitlement.currentProduct?.id) {
      return 'Current plan';
    }
    final expires = entitlement.expiresAt;
    if (entitlement.willRenew != false &&
        product.id == entitlement.pendingProduct?.id &&
        expires != null) {
      return 'From ${NoaPlanLabels.date(expires)}';
    }
    return null;
  }
}
