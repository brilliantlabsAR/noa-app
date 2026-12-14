/// Safe API-key metadata nested on a [ProgramWebhook] (never the secret).
class ProgramWebhookApiKey {
  final int id;
  final String name;
  final String prefix;

  const ProgramWebhookApiKey({
    required this.id,
    required this.name,
    required this.prefix,
  });

  factory ProgramWebhookApiKey.fromJson(Map<String, dynamic> json) {
    return ProgramWebhookApiKey(
      id: _asInt(json['id']) ?? 0,
      name: json['name']?.toString() ?? '',
      prefix: json['prefix']?.toString() ?? '',
    );
  }

  static int? _asInt(dynamic value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    return int.tryParse(value?.toString() ?? '');
  }
}

/// Owner-scoped mini-app webhook binding.
class ProgramWebhook {
  final String id;
  final String name;
  final String programId;
  final String nodeId;
  final ProgramWebhookApiKey? apiKey;
  final bool enabled;
  final String webhookUrl;
  final String? createdAt;
  final String? updatedAt;
  final String? lastTriggeredAt;

  const ProgramWebhook({
    required this.id,
    required this.name,
    required this.programId,
    required this.nodeId,
    required this.enabled,
    required this.webhookUrl,
    this.apiKey,
    this.createdAt,
    this.updatedAt,
    this.lastTriggeredAt,
  });

  factory ProgramWebhook.fromJson(Map<String, dynamic> json) {
    final rawKey = json['apiKey'] ?? json['api_key'];
    return ProgramWebhook(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      programId: (json['programId'] ?? json['program_id'])?.toString() ?? '',
      nodeId: (json['nodeId'] ?? json['node_id'])?.toString() ?? '',
      apiKey: rawKey is Map
          ? ProgramWebhookApiKey.fromJson(Map<String, dynamic>.from(rawKey))
          : null,
      enabled: json['enabled'] as bool? ?? true,
      webhookUrl: (json['webhookUrl'] ?? json['webhook_url'])?.toString() ?? '',
      createdAt: (json['createdAt'] ?? json['created_at'])?.toString(),
      updatedAt: (json['updatedAt'] ?? json['updated_at'])?.toString(),
      lastTriggeredAt: (json['lastTriggeredAt'] ?? json['last_triggered_at'])
          ?.toString(),
    );
  }
}
