import 'package:freezed_annotation/freezed_annotation.dart';

part 'profile_location.freezed.dart';
part 'profile_location.g.dart';

/// Location block on [UserProfileDetail].
@freezed
sealed class ProfileLocation with _$ProfileLocation {
  const factory ProfileLocation({double? latitude, double? longitude}) =
      _ProfileLocation;

  factory ProfileLocation.fromJson(Map<String, dynamic> json) =>
      _$ProfileLocationFromJson(json);
}
