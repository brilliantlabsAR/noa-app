// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'user_avatar.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$UserAvatar {

@JsonKey(name: '\$id') String get id; String get userId; String get fileId; String get bucketId; bool get isGenesis; String? get animalId; String? get personalityType; String? get activityContext;@JsonKey(name: '\$createdAt') String get createdAt;@JsonKey(name: '\$updatedAt') String get updatedAt;
/// Create a copy of UserAvatar
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$UserAvatarCopyWith<UserAvatar> get copyWith => _$UserAvatarCopyWithImpl<UserAvatar>(this as UserAvatar, _$identity);

  /// Serializes this UserAvatar to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as UserAvatar;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is UserAvatar&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.userId, _this.userId) || other.userId == _this.userId)&&(identical(other.fileId, _this.fileId) || other.fileId == _this.fileId)&&(identical(other.bucketId, _this.bucketId) || other.bucketId == _this.bucketId)&&(identical(other.isGenesis, _this.isGenesis) || other.isGenesis == _this.isGenesis)&&(identical(other.animalId, _this.animalId) || other.animalId == _this.animalId)&&(identical(other.personalityType, _this.personalityType) || other.personalityType == _this.personalityType)&&(identical(other.activityContext, _this.activityContext) || other.activityContext == _this.activityContext)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as UserAvatar;
  return Object.hash(runtimeType,_this.id,_this.userId,_this.fileId,_this.bucketId,_this.isGenesis,_this.animalId,_this.personalityType,_this.activityContext,_this.createdAt,_this.updatedAt);
}

@override
String toString() {
  final _this = this as UserAvatar;
  return 'UserAvatar(id: ${_this.id}, userId: ${_this.userId}, fileId: ${_this.fileId}, bucketId: ${_this.bucketId}, isGenesis: ${_this.isGenesis}, animalId: ${_this.animalId}, personalityType: ${_this.personalityType}, activityContext: ${_this.activityContext}, createdAt: ${_this.createdAt}, updatedAt: ${_this.updatedAt})';
}


}

/// @nodoc
abstract mixin class $UserAvatarCopyWith<$Res>  {
  factory $UserAvatarCopyWith(UserAvatar value, $Res Function(UserAvatar) _then) = _$UserAvatarCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: '\$id') String id, String userId, String fileId, String bucketId, bool isGenesis, String? animalId, String? personalityType, String? activityContext,@JsonKey(name: '\$createdAt') String createdAt,@JsonKey(name: '\$updatedAt') String updatedAt
});




}
/// @nodoc
class _$UserAvatarCopyWithImpl<$Res>
    implements $UserAvatarCopyWith<$Res> {
  _$UserAvatarCopyWithImpl(this._self, this._then);

  final UserAvatar _self;
  final $Res Function(UserAvatar) _then;

/// Create a copy of UserAvatar
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? userId = null,Object? fileId = null,Object? bucketId = null,Object? isGenesis = null,Object? animalId = freezed,Object? personalityType = freezed,Object? activityContext = freezed,Object? createdAt = null,Object? updatedAt = null,}) {
  return _then(UserAvatar(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,fileId: null == fileId ? _self.fileId : fileId // ignore: cast_nullable_to_non_nullable
as String,bucketId: null == bucketId ? _self.bucketId : bucketId // ignore: cast_nullable_to_non_nullable
as String,isGenesis: null == isGenesis ? _self.isGenesis : isGenesis // ignore: cast_nullable_to_non_nullable
as bool,animalId: freezed == animalId ? _self.animalId : animalId // ignore: cast_nullable_to_non_nullable
as String?,personalityType: freezed == personalityType ? _self.personalityType : personalityType // ignore: cast_nullable_to_non_nullable
as String?,activityContext: freezed == activityContext ? _self.activityContext : activityContext // ignore: cast_nullable_to_non_nullable
as String?,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as String,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [UserAvatar].
extension UserAvatarPatterns on UserAvatar {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _UserAvatar value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _UserAvatar() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _UserAvatar value)  $default,){
final _that = this;
switch (_that) {
case _UserAvatar():
return $default(_that);}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _UserAvatar value)?  $default,){
final _that = this;
switch (_that) {
case _UserAvatar() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: '\$id')  String id,  String userId,  String fileId,  String bucketId,  bool isGenesis,  String? animalId,  String? personalityType,  String? activityContext, @JsonKey(name: '\$createdAt')  String createdAt, @JsonKey(name: '\$updatedAt')  String updatedAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _UserAvatar() when $default != null:
return $default(_that.id,_that.userId,_that.fileId,_that.bucketId,_that.isGenesis,_that.animalId,_that.personalityType,_that.activityContext,_that.createdAt,_that.updatedAt);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: '\$id')  String id,  String userId,  String fileId,  String bucketId,  bool isGenesis,  String? animalId,  String? personalityType,  String? activityContext, @JsonKey(name: '\$createdAt')  String createdAt, @JsonKey(name: '\$updatedAt')  String updatedAt)  $default,) {final _that = this;
switch (_that) {
case _UserAvatar():
return $default(_that.id,_that.userId,_that.fileId,_that.bucketId,_that.isGenesis,_that.animalId,_that.personalityType,_that.activityContext,_that.createdAt,_that.updatedAt);}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: '\$id')  String id,  String userId,  String fileId,  String bucketId,  bool isGenesis,  String? animalId,  String? personalityType,  String? activityContext, @JsonKey(name: '\$createdAt')  String createdAt, @JsonKey(name: '\$updatedAt')  String updatedAt)?  $default,) {final _that = this;
switch (_that) {
case _UserAvatar() when $default != null:
return $default(_that.id,_that.userId,_that.fileId,_that.bucketId,_that.isGenesis,_that.animalId,_that.personalityType,_that.activityContext,_that.createdAt,_that.updatedAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _UserAvatar implements UserAvatar {
  const _UserAvatar({@JsonKey(name: '\$id') required this.id, required this.userId, required this.fileId, this.bucketId = 'avatars', this.isGenesis = false, this.animalId, this.personalityType, this.activityContext, @JsonKey(name: '\$createdAt') required this.createdAt, @JsonKey(name: '\$updatedAt') required this.updatedAt});
  factory _UserAvatar.fromJson(Map<String, dynamic> json) => _$UserAvatarFromJson(json);

@override@JsonKey(name: '\$id') final  String id;
@override final  String userId;
@override final  String fileId;
@override@JsonKey() final  String bucketId;
@override@JsonKey() final  bool isGenesis;
@override final  String? animalId;
@override final  String? personalityType;
@override final  String? activityContext;
@override@JsonKey(name: '\$createdAt') final  String createdAt;
@override@JsonKey(name: '\$updatedAt') final  String updatedAt;

/// Create a copy of UserAvatar
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$UserAvatarCopyWith<_UserAvatar> get copyWith => __$UserAvatarCopyWithImpl<_UserAvatar>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$UserAvatarToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _UserAvatar&&(identical(other.id, id) || other.id == id)&&(identical(other.userId, userId) || other.userId == userId)&&(identical(other.fileId, fileId) || other.fileId == fileId)&&(identical(other.bucketId, bucketId) || other.bucketId == bucketId)&&(identical(other.isGenesis, isGenesis) || other.isGenesis == isGenesis)&&(identical(other.animalId, animalId) || other.animalId == animalId)&&(identical(other.personalityType, personalityType) || other.personalityType == personalityType)&&(identical(other.activityContext, activityContext) || other.activityContext == activityContext)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,userId,fileId,bucketId,isGenesis,animalId,personalityType,activityContext,createdAt,updatedAt);
}

@override
String toString() {
    return 'UserAvatar(id: $id, userId: $userId, fileId: $fileId, bucketId: $bucketId, isGenesis: $isGenesis, animalId: $animalId, personalityType: $personalityType, activityContext: $activityContext, createdAt: $createdAt, updatedAt: $updatedAt)';
}


}

/// @nodoc
abstract mixin class _$UserAvatarCopyWith<$Res> implements $UserAvatarCopyWith<$Res> {
  factory _$UserAvatarCopyWith(_UserAvatar value, $Res Function(_UserAvatar) _then) = __$UserAvatarCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: '\$id') String id, String userId, String fileId, String bucketId, bool isGenesis, String? animalId, String? personalityType, String? activityContext,@JsonKey(name: '\$createdAt') String createdAt,@JsonKey(name: '\$updatedAt') String updatedAt
});




}
/// @nodoc
class __$UserAvatarCopyWithImpl<$Res>
    implements _$UserAvatarCopyWith<$Res> {
  __$UserAvatarCopyWithImpl(this._self, this._then);

  final _UserAvatar _self;
  final $Res Function(_UserAvatar) _then;

/// Create a copy of UserAvatar
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? userId = null,Object? fileId = null,Object? bucketId = null,Object? isGenesis = null,Object? animalId = freezed,Object? personalityType = freezed,Object? activityContext = freezed,Object? createdAt = null,Object? updatedAt = null,}) {
  return _then(_UserAvatar(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,fileId: null == fileId ? _self.fileId : fileId // ignore: cast_nullable_to_non_nullable
as String,bucketId: null == bucketId ? _self.bucketId : bucketId // ignore: cast_nullable_to_non_nullable
as String,isGenesis: null == isGenesis ? _self.isGenesis : isGenesis // ignore: cast_nullable_to_non_nullable
as bool,animalId: freezed == animalId ? _self.animalId : animalId // ignore: cast_nullable_to_non_nullable
as String?,personalityType: freezed == personalityType ? _self.personalityType : personalityType // ignore: cast_nullable_to_non_nullable
as String?,activityContext: freezed == activityContext ? _self.activityContext : activityContext // ignore: cast_nullable_to_non_nullable
as String?,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as String,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
