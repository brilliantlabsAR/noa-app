// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'avatar_images.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$AvatarSizeUrls {

 String get original; String get thumbnail; String get small; String get medium; String get large;
/// Create a copy of AvatarSizeUrls
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AvatarSizeUrlsCopyWith<AvatarSizeUrls> get copyWith => _$AvatarSizeUrlsCopyWithImpl<AvatarSizeUrls>(this as AvatarSizeUrls, _$identity);

  /// Serializes this AvatarSizeUrls to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as AvatarSizeUrls;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AvatarSizeUrls&&(identical(other.original, _this.original) || other.original == _this.original)&&(identical(other.thumbnail, _this.thumbnail) || other.thumbnail == _this.thumbnail)&&(identical(other.small, _this.small) || other.small == _this.small)&&(identical(other.medium, _this.medium) || other.medium == _this.medium)&&(identical(other.large, _this.large) || other.large == _this.large));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as AvatarSizeUrls;
  return Object.hash(runtimeType,_this.original,_this.thumbnail,_this.small,_this.medium,_this.large);
}

@override
String toString() {
  final _this = this as AvatarSizeUrls;
  return 'AvatarSizeUrls(original: ${_this.original}, thumbnail: ${_this.thumbnail}, small: ${_this.small}, medium: ${_this.medium}, large: ${_this.large})';
}


}

/// @nodoc
abstract mixin class $AvatarSizeUrlsCopyWith<$Res>  {
  factory $AvatarSizeUrlsCopyWith(AvatarSizeUrls value, $Res Function(AvatarSizeUrls) _then) = _$AvatarSizeUrlsCopyWithImpl;
@useResult
$Res call({
 String original, String thumbnail, String small, String medium, String large
});




}
/// @nodoc
class _$AvatarSizeUrlsCopyWithImpl<$Res>
    implements $AvatarSizeUrlsCopyWith<$Res> {
  _$AvatarSizeUrlsCopyWithImpl(this._self, this._then);

  final AvatarSizeUrls _self;
  final $Res Function(AvatarSizeUrls) _then;

/// Create a copy of AvatarSizeUrls
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? original = null,Object? thumbnail = null,Object? small = null,Object? medium = null,Object? large = null,}) {
  return _then(AvatarSizeUrls(
original: null == original ? _self.original : original // ignore: cast_nullable_to_non_nullable
as String,thumbnail: null == thumbnail ? _self.thumbnail : thumbnail // ignore: cast_nullable_to_non_nullable
as String,small: null == small ? _self.small : small // ignore: cast_nullable_to_non_nullable
as String,medium: null == medium ? _self.medium : medium // ignore: cast_nullable_to_non_nullable
as String,large: null == large ? _self.large : large // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [AvatarSizeUrls].
extension AvatarSizeUrlsPatterns on AvatarSizeUrls {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AvatarSizeUrls value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AvatarSizeUrls() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AvatarSizeUrls value)  $default,){
final _that = this;
switch (_that) {
case _AvatarSizeUrls():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AvatarSizeUrls value)?  $default,){
final _that = this;
switch (_that) {
case _AvatarSizeUrls() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String original,  String thumbnail,  String small,  String medium,  String large)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AvatarSizeUrls() when $default != null:
return $default(_that.original,_that.thumbnail,_that.small,_that.medium,_that.large);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String original,  String thumbnail,  String small,  String medium,  String large)  $default,) {final _that = this;
switch (_that) {
case _AvatarSizeUrls():
return $default(_that.original,_that.thumbnail,_that.small,_that.medium,_that.large);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String original,  String thumbnail,  String small,  String medium,  String large)?  $default,) {final _that = this;
switch (_that) {
case _AvatarSizeUrls() when $default != null:
return $default(_that.original,_that.thumbnail,_that.small,_that.medium,_that.large);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _AvatarSizeUrls extends AvatarSizeUrls {
  const _AvatarSizeUrls({this.original = '', this.thumbnail = '', this.small = '', this.medium = '', this.large = ''}): super._();
  factory _AvatarSizeUrls.fromJson(Map<String, dynamic> json) => _$AvatarSizeUrlsFromJson(json);

@override@JsonKey() final  String original;
@override@JsonKey() final  String thumbnail;
@override@JsonKey() final  String small;
@override@JsonKey() final  String medium;
@override@JsonKey() final  String large;

/// Create a copy of AvatarSizeUrls
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AvatarSizeUrlsCopyWith<_AvatarSizeUrls> get copyWith => __$AvatarSizeUrlsCopyWithImpl<_AvatarSizeUrls>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$AvatarSizeUrlsToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AvatarSizeUrls&&(identical(other.original, original) || other.original == original)&&(identical(other.thumbnail, thumbnail) || other.thumbnail == thumbnail)&&(identical(other.small, small) || other.small == small)&&(identical(other.medium, medium) || other.medium == medium)&&(identical(other.large, large) || other.large == large));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,original,thumbnail,small,medium,large);
}

@override
String toString() {
    return 'AvatarSizeUrls(original: $original, thumbnail: $thumbnail, small: $small, medium: $medium, large: $large)';
}


}

/// @nodoc
abstract mixin class _$AvatarSizeUrlsCopyWith<$Res> implements $AvatarSizeUrlsCopyWith<$Res> {
  factory _$AvatarSizeUrlsCopyWith(_AvatarSizeUrls value, $Res Function(_AvatarSizeUrls) _then) = __$AvatarSizeUrlsCopyWithImpl;
@override @useResult
$Res call({
 String original, String thumbnail, String small, String medium, String large
});




}
/// @nodoc
class __$AvatarSizeUrlsCopyWithImpl<$Res>
    implements _$AvatarSizeUrlsCopyWith<$Res> {
  __$AvatarSizeUrlsCopyWithImpl(this._self, this._then);

  final _AvatarSizeUrls _self;
  final $Res Function(_AvatarSizeUrls) _then;

/// Create a copy of AvatarSizeUrls
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? original = null,Object? thumbnail = null,Object? small = null,Object? medium = null,Object? large = null,}) {
  return _then(_AvatarSizeUrls(
original: null == original ? _self.original : original // ignore: cast_nullable_to_non_nullable
as String,thumbnail: null == thumbnail ? _self.thumbnail : thumbnail // ignore: cast_nullable_to_non_nullable
as String,small: null == small ? _self.small : small // ignore: cast_nullable_to_non_nullable
as String,medium: null == medium ? _self.medium : medium // ignore: cast_nullable_to_non_nullable
as String,large: null == large ? _self.large : large // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$AvatarImages {

 String get avatarId; int get avatarVersion; AvatarSizeUrls? get avatars;
/// Create a copy of AvatarImages
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AvatarImagesCopyWith<AvatarImages> get copyWith => _$AvatarImagesCopyWithImpl<AvatarImages>(this as AvatarImages, _$identity);

  /// Serializes this AvatarImages to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as AvatarImages;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AvatarImages&&(identical(other.avatarId, _this.avatarId) || other.avatarId == _this.avatarId)&&(identical(other.avatarVersion, _this.avatarVersion) || other.avatarVersion == _this.avatarVersion)&&(identical(other.avatars, _this.avatars) || other.avatars == _this.avatars));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as AvatarImages;
  return Object.hash(runtimeType,_this.avatarId,_this.avatarVersion,_this.avatars);
}

@override
String toString() {
  final _this = this as AvatarImages;
  return 'AvatarImages(avatarId: ${_this.avatarId}, avatarVersion: ${_this.avatarVersion}, avatars: ${_this.avatars})';
}


}

/// @nodoc
abstract mixin class $AvatarImagesCopyWith<$Res>  {
  factory $AvatarImagesCopyWith(AvatarImages value, $Res Function(AvatarImages) _then) = _$AvatarImagesCopyWithImpl;
@useResult
$Res call({
 String avatarId, int avatarVersion, AvatarSizeUrls? avatars
});


$AvatarSizeUrlsCopyWith<$Res>? get avatars;

}
/// @nodoc
class _$AvatarImagesCopyWithImpl<$Res>
    implements $AvatarImagesCopyWith<$Res> {
  _$AvatarImagesCopyWithImpl(this._self, this._then);

  final AvatarImages _self;
  final $Res Function(AvatarImages) _then;

/// Create a copy of AvatarImages
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? avatarId = null,Object? avatarVersion = null,Object? avatars = freezed,}) {
  return _then(AvatarImages(
avatarId: null == avatarId ? _self.avatarId : avatarId // ignore: cast_nullable_to_non_nullable
as String,avatarVersion: null == avatarVersion ? _self.avatarVersion : avatarVersion // ignore: cast_nullable_to_non_nullable
as int,avatars: freezed == avatars ? _self.avatars : avatars // ignore: cast_nullable_to_non_nullable
as AvatarSizeUrls?,
  ));
}
/// Create a copy of AvatarImages
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$AvatarSizeUrlsCopyWith<$Res>? get avatars {
    if (_self.avatars == null) {
    return null;
  }

  return $AvatarSizeUrlsCopyWith<$Res>(_self.avatars!, (value) {
    return _then(_self.copyWith(avatars: value));
  });
}
}


/// Adds pattern-matching-related methods to [AvatarImages].
extension AvatarImagesPatterns on AvatarImages {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AvatarImages value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AvatarImages() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AvatarImages value)  $default,){
final _that = this;
switch (_that) {
case _AvatarImages():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AvatarImages value)?  $default,){
final _that = this;
switch (_that) {
case _AvatarImages() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String avatarId,  int avatarVersion,  AvatarSizeUrls? avatars)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AvatarImages() when $default != null:
return $default(_that.avatarId,_that.avatarVersion,_that.avatars);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String avatarId,  int avatarVersion,  AvatarSizeUrls? avatars)  $default,) {final _that = this;
switch (_that) {
case _AvatarImages():
return $default(_that.avatarId,_that.avatarVersion,_that.avatars);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String avatarId,  int avatarVersion,  AvatarSizeUrls? avatars)?  $default,) {final _that = this;
switch (_that) {
case _AvatarImages() when $default != null:
return $default(_that.avatarId,_that.avatarVersion,_that.avatars);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _AvatarImages extends AvatarImages {
  const _AvatarImages({this.avatarId = '', this.avatarVersion = 0, this.avatars}): super._();
  factory _AvatarImages.fromJson(Map<String, dynamic> json) => _$AvatarImagesFromJson(json);

@override@JsonKey() final  String avatarId;
@override@JsonKey() final  int avatarVersion;
@override final  AvatarSizeUrls? avatars;

/// Create a copy of AvatarImages
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AvatarImagesCopyWith<_AvatarImages> get copyWith => __$AvatarImagesCopyWithImpl<_AvatarImages>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$AvatarImagesToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AvatarImages&&(identical(other.avatarId, avatarId) || other.avatarId == avatarId)&&(identical(other.avatarVersion, avatarVersion) || other.avatarVersion == avatarVersion)&&(identical(other.avatars, avatars) || other.avatars == avatars));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,avatarId,avatarVersion,avatars);
}

@override
String toString() {
    return 'AvatarImages(avatarId: $avatarId, avatarVersion: $avatarVersion, avatars: $avatars)';
}


}

/// @nodoc
abstract mixin class _$AvatarImagesCopyWith<$Res> implements $AvatarImagesCopyWith<$Res> {
  factory _$AvatarImagesCopyWith(_AvatarImages value, $Res Function(_AvatarImages) _then) = __$AvatarImagesCopyWithImpl;
@override @useResult
$Res call({
 String avatarId, int avatarVersion, AvatarSizeUrls? avatars
});


@override $AvatarSizeUrlsCopyWith<$Res>? get avatars;

}
/// @nodoc
class __$AvatarImagesCopyWithImpl<$Res>
    implements _$AvatarImagesCopyWith<$Res> {
  __$AvatarImagesCopyWithImpl(this._self, this._then);

  final _AvatarImages _self;
  final $Res Function(_AvatarImages) _then;

/// Create a copy of AvatarImages
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? avatarId = null,Object? avatarVersion = null,Object? avatars = freezed,}) {
  return _then(_AvatarImages(
avatarId: null == avatarId ? _self.avatarId : avatarId // ignore: cast_nullable_to_non_nullable
as String,avatarVersion: null == avatarVersion ? _self.avatarVersion : avatarVersion // ignore: cast_nullable_to_non_nullable
as int,avatars: freezed == avatars ? _self.avatars : avatars // ignore: cast_nullable_to_non_nullable
as AvatarSizeUrls?,
  ));
}

/// Create a copy of AvatarImages
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$AvatarSizeUrlsCopyWith<$Res>? get avatars {
    if (_self.avatars == null) {
    return null;
  }

  return $AvatarSizeUrlsCopyWith<$Res>(_self.avatars!, (value) {
    return _then(_self.copyWith(avatars: value));
  });
}
}


/// @nodoc
mixin _$AvatarPosesResponse {

 String get avatarId; int get avatarVersion; Map<String, AvatarSizeUrls> get avatars;
/// Create a copy of AvatarPosesResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AvatarPosesResponseCopyWith<AvatarPosesResponse> get copyWith => _$AvatarPosesResponseCopyWithImpl<AvatarPosesResponse>(this as AvatarPosesResponse, _$identity);

  /// Serializes this AvatarPosesResponse to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as AvatarPosesResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AvatarPosesResponse&&(identical(other.avatarId, _this.avatarId) || other.avatarId == _this.avatarId)&&(identical(other.avatarVersion, _this.avatarVersion) || other.avatarVersion == _this.avatarVersion)&&const DeepCollectionEquality().equals(other.avatars, _this.avatars));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as AvatarPosesResponse;
  return Object.hash(runtimeType,_this.avatarId,_this.avatarVersion,const DeepCollectionEquality().hash(_this.avatars));
}

@override
String toString() {
  final _this = this as AvatarPosesResponse;
  return 'AvatarPosesResponse(avatarId: ${_this.avatarId}, avatarVersion: ${_this.avatarVersion}, avatars: ${_this.avatars})';
}


}

/// @nodoc
abstract mixin class $AvatarPosesResponseCopyWith<$Res>  {
  factory $AvatarPosesResponseCopyWith(AvatarPosesResponse value, $Res Function(AvatarPosesResponse) _then) = _$AvatarPosesResponseCopyWithImpl;
@useResult
$Res call({
 String avatarId, int avatarVersion, Map<String, AvatarSizeUrls> avatars
});




}
/// @nodoc
class _$AvatarPosesResponseCopyWithImpl<$Res>
    implements $AvatarPosesResponseCopyWith<$Res> {
  _$AvatarPosesResponseCopyWithImpl(this._self, this._then);

  final AvatarPosesResponse _self;
  final $Res Function(AvatarPosesResponse) _then;

/// Create a copy of AvatarPosesResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? avatarId = null,Object? avatarVersion = null,Object? avatars = null,}) {
  return _then(AvatarPosesResponse(
avatarId: null == avatarId ? _self.avatarId : avatarId // ignore: cast_nullable_to_non_nullable
as String,avatarVersion: null == avatarVersion ? _self.avatarVersion : avatarVersion // ignore: cast_nullable_to_non_nullable
as int,avatars: null == avatars ? _self.avatars : avatars // ignore: cast_nullable_to_non_nullable
as Map<String, AvatarSizeUrls>,
  ));
}

}


/// Adds pattern-matching-related methods to [AvatarPosesResponse].
extension AvatarPosesResponsePatterns on AvatarPosesResponse {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AvatarPosesResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AvatarPosesResponse() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AvatarPosesResponse value)  $default,){
final _that = this;
switch (_that) {
case _AvatarPosesResponse():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AvatarPosesResponse value)?  $default,){
final _that = this;
switch (_that) {
case _AvatarPosesResponse() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String avatarId,  int avatarVersion,  Map<String, AvatarSizeUrls> avatars)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AvatarPosesResponse() when $default != null:
return $default(_that.avatarId,_that.avatarVersion,_that.avatars);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String avatarId,  int avatarVersion,  Map<String, AvatarSizeUrls> avatars)  $default,) {final _that = this;
switch (_that) {
case _AvatarPosesResponse():
return $default(_that.avatarId,_that.avatarVersion,_that.avatars);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String avatarId,  int avatarVersion,  Map<String, AvatarSizeUrls> avatars)?  $default,) {final _that = this;
switch (_that) {
case _AvatarPosesResponse() when $default != null:
return $default(_that.avatarId,_that.avatarVersion,_that.avatars);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _AvatarPosesResponse extends AvatarPosesResponse {
  const _AvatarPosesResponse({this.avatarId = '', this.avatarVersion = 0,  Map<String, AvatarSizeUrls> avatars = const <String, AvatarSizeUrls>{}}): _avatars = avatars,super._();
  factory _AvatarPosesResponse.fromJson(Map<String, dynamic> json) => _$AvatarPosesResponseFromJson(json);

@override@JsonKey() final  String avatarId;
@override@JsonKey() final  int avatarVersion;
 final  Map<String, AvatarSizeUrls> _avatars;
@override@JsonKey() Map<String, AvatarSizeUrls> get avatars {
  if (_avatars is EqualUnmodifiableMapView) return _avatars;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_avatars);
}


/// Create a copy of AvatarPosesResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AvatarPosesResponseCopyWith<_AvatarPosesResponse> get copyWith => __$AvatarPosesResponseCopyWithImpl<_AvatarPosesResponse>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$AvatarPosesResponseToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AvatarPosesResponse&&(identical(other.avatarId, avatarId) || other.avatarId == avatarId)&&(identical(other.avatarVersion, avatarVersion) || other.avatarVersion == avatarVersion)&&const DeepCollectionEquality().equals(other.avatars, _avatars));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,avatarId,avatarVersion,const DeepCollectionEquality().hash(_avatars));
}

@override
String toString() {
    return 'AvatarPosesResponse(avatarId: $avatarId, avatarVersion: $avatarVersion, avatars: $avatars)';
}


}

/// @nodoc
abstract mixin class _$AvatarPosesResponseCopyWith<$Res> implements $AvatarPosesResponseCopyWith<$Res> {
  factory _$AvatarPosesResponseCopyWith(_AvatarPosesResponse value, $Res Function(_AvatarPosesResponse) _then) = __$AvatarPosesResponseCopyWithImpl;
@override @useResult
$Res call({
 String avatarId, int avatarVersion, Map<String, AvatarSizeUrls> avatars
});




}
/// @nodoc
class __$AvatarPosesResponseCopyWithImpl<$Res>
    implements _$AvatarPosesResponseCopyWith<$Res> {
  __$AvatarPosesResponseCopyWithImpl(this._self, this._then);

  final _AvatarPosesResponse _self;
  final $Res Function(_AvatarPosesResponse) _then;

/// Create a copy of AvatarPosesResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? avatarId = null,Object? avatarVersion = null,Object? avatars = null,}) {
  return _then(_AvatarPosesResponse(
avatarId: null == avatarId ? _self.avatarId : avatarId // ignore: cast_nullable_to_non_nullable
as String,avatarVersion: null == avatarVersion ? _self.avatarVersion : avatarVersion // ignore: cast_nullable_to_non_nullable
as int,avatars: null == avatars ? _self._avatars : avatars // ignore: cast_nullable_to_non_nullable
as Map<String, AvatarSizeUrls>,
  ));
}


}

// dart format on
