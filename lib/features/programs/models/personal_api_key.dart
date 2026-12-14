/// Named personal API key (`GET/POST /api/user/api-keys/`).
///
/// List/detail never include the secret. [apiKey] is set only on create.
class PersonalApiKey {
  final int id;
  final String name;
  final String prefix;
  final String? createdAt;
  final String? lastUsedAt;
  final String? apiKey;

  const PersonalApiKey({
    required this.id,
    required this.name,
    required this.prefix,
    this.createdAt,
    this.lastUsedAt,
    this.apiKey,
  });

  factory PersonalApiKey.fromJson(Map<String, dynamic> json) {
    return PersonalApiKey(
      id: _asInt(json['id']) ?? 0,
      name: json['name']?.toString() ?? '',
      prefix: json['prefix']?.toString() ?? '',
      createdAt: (json['createdAt'] ?? json['created_at'])?.toString(),
      lastUsedAt: (json['lastUsedAt'] ?? json['last_used_at'])?.toString(),
      apiKey: (json['apiKey'] ?? json['api_key'])?.toString(),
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
