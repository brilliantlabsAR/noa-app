/// One NPC the player created (`GET /api/game/player-npc/mine/`).
class PlayerNpcSummary {
  const PlayerNpcSummary({
    required this.npcId,
    required this.name,
    required this.speciesForm,
    required this.message,
    required this.generationStatus,
    this.generationError,
    this.imageUrl,
    this.poiName,
    this.lat,
    this.long,
    this.shadowId,
    this.status,
    this.origin,
    this.helpedCount = 0,
  });

  final String npcId;
  final String name;
  final String speciesForm;
  final String message;
  final String generationStatus;

  /// Backend's last image-job error when [generationStatus] is `failed`.
  final String? generationError;
  final String? imageUrl;
  final String? poiName;
  final double? lat;
  final double? long;

  /// The shadow this NPC was freed from (null for older NPCs).
  final String? shadowId;

  /// `active`, or `awaiting_name` for an answered shadow whose name is still
  /// owed (listed first, named "??", with its picture as it is drawn).
  final String? status;

  /// `shadow` when it came from a shadow.
  final String? origin;

  /// People the creator's freed shadows have helped (advice thanks); the
  /// same on each of their freed shadows, 0 on other NPCs.
  final int helpedCount;

  bool get isAwaitingName =>
      status == statusAwaitingName && (shadowId?.isNotEmpty ?? false);

  static const String statusAwaitingName = 'awaiting_name';

  bool get isReady => generationStatus.toLowerCase() == 'ready';

  factory PlayerNpcSummary.fromJson(Map<String, dynamic> json) {
    String text(String key) => (json[key] ?? '').toString().trim();
    String? optional(String key) {
      final v = text(key);
      return v.isEmpty ? null : v;
    }

    return PlayerNpcSummary(
      npcId: text('npc_id'),
      name: text('name'),
      speciesForm: text('species_form'),
      message: text('message'),
      generationStatus: text('generation_status'),
      generationError: optional('generation_error'),
      imageUrl: optional('image_url'),
      poiName: optional('poi_name'),
      lat: (json['lat'] as num?)?.toDouble(),
      long: (json['long'] as num?)?.toDouble(),
      shadowId: optional('shadow_id'),
      status: optional('status'),
      origin: optional('origin'),
      helpedCount: (json['helped_count'] as num?)?.toInt() ?? 0,
    );
  }
}
