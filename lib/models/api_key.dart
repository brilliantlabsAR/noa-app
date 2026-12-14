import 'package:freezed_annotation/freezed_annotation.dart';

part 'api_key.freezed.dart';
part 'api_key.g.dart';

@freezed
sealed class ApiKey with _$ApiKey {
  const factory ApiKey({
    @JsonKey(name: '\$id') required String id,
    required String apiKey,
    required String userId,
    @Default(true) bool active,
    @Default(0) int hits,
    String? lastUsed,
    @JsonKey(name: '\$createdAt') String? createdAt,
    @JsonKey(name: '\$updatedAt') String? updatedAt,
  }) = _ApiKey;

  factory ApiKey.fromJson(Map<String, dynamic> json) => _$ApiKeyFromJson(json);
}
