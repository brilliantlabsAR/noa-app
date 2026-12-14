/// One count in an area, e.g. `{count: 5, unit: "photos"}`.
class UsageCount {
  const UsageCount({required this.count, required this.unit});

  final int count;
  final String unit;

  static UsageCount? tryParse(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final count = raw['count'];
    final unit = raw['unit'];
    if (count is! num || unit is! String || unit.isEmpty) {
      return null;
    }
    return UsageCount(count: count.toInt(), unit: unit);
  }
}

/// One area of today's usage (Noa, Mini-apps, Memory, Game).
class UsageArea {
  const UsageArea({
    required this.key,
    required this.label,
    this.share,
    this.counts,
    this.detail,
  });

  final String key;

  /// Display name from the server.
  final String label;

  /// Part of the daily limit, 0 to 1. Null on unlimited plans or when it
  /// cannot be read for a moment.
  final double? share;

  /// Null when the counts cannot be read right now.
  final List<UsageCount>? counts;

  /// Ready row line from the server ("4 chats"). Null when the user did
  /// nothing in this area or it cannot be read.
  final String? detail;

  static UsageArea? tryParse(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final key = _text(raw['key']);
    final label = _text(raw['label']) ?? key;
    if (key == null || label == null) {
      return null;
    }
    final share = raw['share'];
    final counts = raw['counts'];
    return UsageArea(
      key: key,
      label: label,
      share: share is num ? share.toDouble() : null,
      counts: counts is List
          ? counts.map(UsageCount.tryParse).whereType<UsageCount>().toList()
          : null,
      detail: _text(raw['detail']),
    );
  }
}

/// Body of `GET /api/users/me/usage/today/`. `usage`, `exceeded`, `plan`,
/// `resets_at` and `updated_at` mean the same as in `/quota/`.
class UsageToday {
  const UsageToday({
    required this.usage,
    required this.exceeded,
    required this.unlimited,
    required this.areas,
    this.plan,
    this.resetsAt,
    this.updatedAt,
  });

  final double usage;
  final bool exceeded;
  final bool unlimited;
  final String? plan;
  final DateTime? resetsAt;
  final DateTime? updatedAt;

  /// In server order (noa, miniapps, memory, game).
  final List<UsageArea> areas;

  bool get isMaxPlan => plan == 'max';

  /// Null when the body has no `usage`. Unknown fields are ignored; a
  /// `{data: {...}}` envelope is unwrapped.
  static UsageToday? tryParse(Map<String, dynamic> json) {
    final inner = json['data'];
    final body = json['usage'] == null && inner is Map ? inner : json;
    final usage = body['usage'];
    if (usage is! num) {
      return null;
    }
    final areas = body['areas'];
    return UsageToday(
      usage: usage.toDouble(),
      exceeded: body['exceeded'] == true,
      unlimited: body['unlimited'] == true,
      plan: _text(body['plan'])?.toLowerCase(),
      resetsAt: _time(body['resets_at']),
      updatedAt: _time(body['updated_at']),
      areas: areas is List
          ? areas.map(UsageArea.tryParse).whereType<UsageArea>().toList()
          : const [],
    );
  }
}

String? _text(Object? raw) {
  if (raw is! String) {
    return null;
  }
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}

DateTime? _time(Object? raw) {
  if (raw is! String) {
    return null;
  }
  return DateTime.tryParse(raw);
}
