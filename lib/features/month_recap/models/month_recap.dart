/// "Your month in Noa" (`GET /api/game/month/latest/`): on the 1st, a short
/// story of the player's month before, with counts for the share card. The
/// card shows counts only, never other players' names.
class MonthRecap {
  const MonthRecap({
    required this.recapId,
    required this.title,
    required this.story,
    this.month,
    this.monthLabel,
    this.stats = const MonthRecapStats(),
    this.avatarName,
    this.avatarUrl,
  });

  final String recapId;

  /// "Your October in Noa".
  final String title;
  final String story;

  /// `YYYY-MM`.
  final String? month;

  /// "October 2026".
  final String? monthLabel;
  final MonthRecapStats stats;
  final String? avatarName;

  /// Signed (~1 h).
  final String? avatarUrl;

  static MonthRecap? fromJson(Object? json) {
    if (json is! Map) {
      return null;
    }
    final id = _str(json['recap_id']);
    final story = _str(json['story']);
    if (id == null || story == null) {
      return null;
    }
    final stats = json['stats'];
    return MonthRecap(
      recapId: id,
      title: _str(json['title']) ?? 'Your month in Noa',
      story: story,
      month: _str(json['month']),
      monthLabel: _str(json['month_label']),
      stats: stats is Map
          ? MonthRecapStats.fromJson(stats.cast<String, dynamic>())
          : const MonthRecapStats(),
      avatarName: _str(json['avatar_name']),
      avatarUrl: _str(json['avatar_url']),
    );
  }
}

class MonthRecapStats {
  const MonthRecapStats({
    this.shadowsFreed = 0,
    this.peopleMet = 0,
    this.adviceGiven = 0,
    this.adviceKept = 0,
    this.adviceAsked = 0,
    this.thanksReceived = 0,
  });

  final int shadowsFreed;
  final int peopleMet;
  final int adviceGiven;

  /// Of [adviceGiven], how much an owner kept in their summary.
  final int adviceKept;
  final int adviceAsked;
  final int thanksReceived;

  factory MonthRecapStats.fromJson(Map<String, dynamic> json) {
    int n(String key) {
      final v = json[key];
      if (v is num) {
        return v.toInt();
      }
      return int.tryParse(v?.toString() ?? '') ?? 0;
    }

    return MonthRecapStats(
      shadowsFreed: n('shadows_freed'),
      peopleMet: n('people_met'),
      adviceGiven: n('advice_given'),
      adviceKept: n('advice_kept'),
      adviceAsked: n('advice_asked'),
      thanksReceived: n('thanks_received'),
    );
  }

  /// The non-zero counts as short lines ("3 shadows freed"), in a fixed
  /// order, for the talk and the share card.
  List<String> get lines => [
    if (shadowsFreed > 0) _count(shadowsFreed, 'shadow freed', 'shadows freed'),
    if (peopleMet > 0) _count(peopleMet, 'new person met', 'new people met'),
    if (adviceGiven > 0)
      _count(adviceGiven, 'piece of advice given', 'pieces of advice given'),
    if (adviceKept > 0)
      _count(adviceKept, 'tip kept by others', 'tips kept by others'),
    if (adviceAsked > 0)
      _count(adviceAsked, 'question asked', 'questions asked'),
    if (thanksReceived > 0)
      _count(thanksReceived, 'thank-you received', 'thank-yous received'),
  ];

  static String _count(int n, String one, String many) =>
      '$n ${n == 1 ? one : many}';
}

String? _str(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}
