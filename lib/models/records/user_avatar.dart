import 'package:freezed_annotation/freezed_annotation.dart';

part 'user_avatar.freezed.dart';
part 'user_avatar.g.dart';

@freezed
sealed class UserAvatar with _$UserAvatar {
  const factory UserAvatar({
    @JsonKey(name: '\$id') required String id,
    required String userId,
    required String fileId,
    @Default('avatars') String bucketId,
    @Default(false) bool isGenesis,
    String? animalId,
    String? personalityType,
    String? activityContext,
    @JsonKey(name: '\$createdAt') required String createdAt,
    @JsonKey(name: '\$updatedAt') required String updatedAt,
  }) = _UserAvatar;

  factory UserAvatar.fromJson(Map<String, dynamic> json) =>
      _$UserAvatarFromJson(json);
}
