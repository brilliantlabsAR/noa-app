/// A promo the account holds from a Halo connection
/// (`POST /api/devices/halo/connected/` → `promos[]`). Key UI off [code] and
/// [plan], never the position in the list.
class HaloConnectionPromo {
  const HaloConnectionPromo({
    required this.code,
    required this.plan,
    this.expiresAt,
    this.grantedNow = false,
  });

  /// A week of Plus on the account's first Halo connection.
  static const String haloFirstConnect = 'halo_first_connect';

  final String code;

  /// The plan it gives (`plus`).
  final String plan;
  final DateTime? expiresAt;

  /// This call started it (later connections in the week say false).
  final bool grantedNow;

  static List<HaloConnectionPromo> listFrom(Object? raw) => [
    if (raw is List)
      for (final item in raw)
        if (item is Map)
          HaloConnectionPromo(
            code: (item['code'] ?? '').toString(),
            plan: (item['plan'] ?? '').toString(),
            expiresAt: DateTime.tryParse((item['expiresAt'] ?? '').toString()),
            grantedNow: item['grantedNow'] == true,
          ),
  ];
}
