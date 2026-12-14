import 'dart:convert';

/// What other players advised, told by the player's own freed shadow
/// (`advice_summary` push data or a row of `GET /api/game/advice/summaries/`).
class AdviceSummary {
  const AdviceSummary({
    required this.challengeId,
    required this.message,
    this.challenge,
    this.tips = const [],
    this.count = 0,
    this.shadow,
    this.read = false,
    this.thanked = false,
  });

  final String challengeId;

  /// The shadow's message to the player.
  final String message;

  /// The challenge it answers (history rows only).
  final String? challenge;
  final List<String> tips;

  /// How many players answered.
  final int count;

  /// The player's own freed shadow that tells it. Null on older payloads.
  final AdviceShadow? shadow;

  /// Already opened (`read_at` set; history rows only).
  final bool read;

  /// The player already said thanks (history rows; a push has none).
  final bool thanked;

  static AdviceSummary? fromJson(Map<String, dynamic> json) {
    final id = _str(json['challenge_id']);
    final message = _str(json['message']);
    if (id == null || message == null) {
      return null;
    }
    // A phone push carries the list as JSON text.
    var rawTips = json['tips'];
    if (rawTips is String && rawTips.trim().startsWith('[')) {
      try {
        rawTips = jsonDecode(rawTips);
      } catch (_) {
        rawTips = null;
      }
    }
    return AdviceSummary(
      challengeId: id,
      message: message,
      challenge: _str(json['challenge']),
      tips: rawTips is List
          ? rawTips
                .map((t) => t?.toString().trim() ?? '')
                .where((t) => t.isNotEmpty)
                .toList(growable: false)
          : const [],
      count: json['count'] is int
          ? json['count'] as int
          : int.tryParse(json['count']?.toString() ?? '') ?? 0,
      shadow: AdviceShadow.fromJson(json['shadow']),
      read: _str(json['read_at']) != null,
      thanked: json['thanked'] == true || json['thanked'] == 'true',
    );
  }
}

/// `shadow: {npc_id, slug, name, image_url, helped_count}` on an advice
/// summary (also the `npc` of `advice_read` / `advice_thanks`).
class AdviceShadow {
  const AdviceShadow({
    required this.name,
    this.npcId,
    this.slug,
    this.imageUrl,
    this.helpedCount = 0,
  });

  final String name;
  final String? npcId;
  final String? slug;
  final String? imageUrl;

  /// How many people its creator's freed shadows have helped (thanks).
  final int helpedCount;

  /// Accepts the object, or the JSON string FCM data delivers it as.
  static AdviceShadow? fromJson(Object? raw) {
    Object? value = raw;
    if (value is String && value.trim().startsWith('{')) {
      try {
        value = jsonDecode(value);
      } catch (_) {
        return null;
      }
    }
    if (value is! Map) {
      return null;
    }
    final name = _str(value['name']);
    if (name == null) {
      return null;
    }
    return AdviceShadow(
      name: name,
      npcId: _str(value['npc_id']),
      slug: _str(value['slug']),
      imageUrl: _str(value['image_url']),
      helpedCount: int.tryParse(_str(value['helped_count']) ?? '') ?? 0,
    );
  }
}

String? _str(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}
