/// Paid Noa plans sold through the App Store. Noa Standard is free and has no
/// product.
enum NoaPlanTier { plus, pro }

enum NoaBillingPeriod { monthly, yearly }

/// One App Store subscription in the "Noa Plans" group.
class NoaPlanProduct {
  const NoaPlanProduct({
    required this.id,
    required this.tier,
    required this.period,
  });

  final String id;
  final NoaPlanTier tier;
  final NoaBillingPeriod period;
}

abstract final class NoaPlanCatalog {
  static const all = <NoaPlanProduct>[
    NoaPlanProduct(
      id: 'xyz.brilliant.noa.pro.yearly',
      tier: NoaPlanTier.pro,
      period: NoaBillingPeriod.yearly,
    ),
    NoaPlanProduct(
      id: 'xyz.brilliant.noa.pro.monthly',
      tier: NoaPlanTier.pro,
      period: NoaBillingPeriod.monthly,
    ),
    NoaPlanProduct(
      id: 'xyz.brilliant.noa.plus.yearly',
      tier: NoaPlanTier.plus,
      period: NoaBillingPeriod.yearly,
    ),
    NoaPlanProduct(
      id: 'xyz.brilliant.noa.plus.monthly',
      tier: NoaPlanTier.plus,
      period: NoaBillingPeriod.monthly,
    ),
  ];

  static Set<String> get ids => {for (final p in all) p.id};

  static NoaPlanProduct? byId(String id) {
    for (final p in all) {
      if (p.id == id) {
        return p;
      }
    }
    return null;
  }

  static NoaPlanProduct find(NoaPlanTier tier, NoaBillingPeriod period) {
    return all.firstWhere((p) => p.tier == tier && p.period == period);
  }
}
