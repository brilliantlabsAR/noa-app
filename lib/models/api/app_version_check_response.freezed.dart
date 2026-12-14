// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'app_version_check_response.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$AppVersionCheckResponse {

@JsonKey(name: 'force_update') bool get forceUpdate;@JsonKey(name: 'soft_update') bool get softUpdate;@JsonKey(name: 'min_supported_version') String get minSupportedVersion;@JsonKey(name: 'min_supported_build') int get minSupportedBuild;@JsonKey(name: 'latest_version') String get latestVersion;@JsonKey(name: 'latest_build') int get latestBuild;@JsonKey(name: 'update_url') String get updateUrl; String get message;
/// Create a copy of AppVersionCheckResponse
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AppVersionCheckResponseCopyWith<AppVersionCheckResponse> get copyWith => _$AppVersionCheckResponseCopyWithImpl<AppVersionCheckResponse>(this as AppVersionCheckResponse, _$identity);

  /// Serializes this AppVersionCheckResponse to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as AppVersionCheckResponse;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AppVersionCheckResponse&&(identical(other.forceUpdate, _this.forceUpdate) || other.forceUpdate == _this.forceUpdate)&&(identical(other.softUpdate, _this.softUpdate) || other.softUpdate == _this.softUpdate)&&(identical(other.minSupportedVersion, _this.minSupportedVersion) || other.minSupportedVersion == _this.minSupportedVersion)&&(identical(other.minSupportedBuild, _this.minSupportedBuild) || other.minSupportedBuild == _this.minSupportedBuild)&&(identical(other.latestVersion, _this.latestVersion) || other.latestVersion == _this.latestVersion)&&(identical(other.latestBuild, _this.latestBuild) || other.latestBuild == _this.latestBuild)&&(identical(other.updateUrl, _this.updateUrl) || other.updateUrl == _this.updateUrl)&&(identical(other.message, _this.message) || other.message == _this.message));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as AppVersionCheckResponse;
  return Object.hash(runtimeType,_this.forceUpdate,_this.softUpdate,_this.minSupportedVersion,_this.minSupportedBuild,_this.latestVersion,_this.latestBuild,_this.updateUrl,_this.message);
}

@override
String toString() {
  final _this = this as AppVersionCheckResponse;
  return 'AppVersionCheckResponse(forceUpdate: ${_this.forceUpdate}, softUpdate: ${_this.softUpdate}, minSupportedVersion: ${_this.minSupportedVersion}, minSupportedBuild: ${_this.minSupportedBuild}, latestVersion: ${_this.latestVersion}, latestBuild: ${_this.latestBuild}, updateUrl: ${_this.updateUrl}, message: ${_this.message})';
}


}

/// @nodoc
abstract mixin class $AppVersionCheckResponseCopyWith<$Res>  {
  factory $AppVersionCheckResponseCopyWith(AppVersionCheckResponse value, $Res Function(AppVersionCheckResponse) _then) = _$AppVersionCheckResponseCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: 'force_update') bool forceUpdate,@JsonKey(name: 'soft_update') bool softUpdate,@JsonKey(name: 'min_supported_version') String minSupportedVersion,@JsonKey(name: 'min_supported_build') int minSupportedBuild,@JsonKey(name: 'latest_version') String latestVersion,@JsonKey(name: 'latest_build') int latestBuild,@JsonKey(name: 'update_url') String updateUrl, String message
});




}
/// @nodoc
class _$AppVersionCheckResponseCopyWithImpl<$Res>
    implements $AppVersionCheckResponseCopyWith<$Res> {
  _$AppVersionCheckResponseCopyWithImpl(this._self, this._then);

  final AppVersionCheckResponse _self;
  final $Res Function(AppVersionCheckResponse) _then;

/// Create a copy of AppVersionCheckResponse
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? forceUpdate = null,Object? softUpdate = null,Object? minSupportedVersion = null,Object? minSupportedBuild = null,Object? latestVersion = null,Object? latestBuild = null,Object? updateUrl = null,Object? message = null,}) {
  return _then(AppVersionCheckResponse(
forceUpdate: null == forceUpdate ? _self.forceUpdate : forceUpdate // ignore: cast_nullable_to_non_nullable
as bool,softUpdate: null == softUpdate ? _self.softUpdate : softUpdate // ignore: cast_nullable_to_non_nullable
as bool,minSupportedVersion: null == minSupportedVersion ? _self.minSupportedVersion : minSupportedVersion // ignore: cast_nullable_to_non_nullable
as String,minSupportedBuild: null == minSupportedBuild ? _self.minSupportedBuild : minSupportedBuild // ignore: cast_nullable_to_non_nullable
as int,latestVersion: null == latestVersion ? _self.latestVersion : latestVersion // ignore: cast_nullable_to_non_nullable
as String,latestBuild: null == latestBuild ? _self.latestBuild : latestBuild // ignore: cast_nullable_to_non_nullable
as int,updateUrl: null == updateUrl ? _self.updateUrl : updateUrl // ignore: cast_nullable_to_non_nullable
as String,message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [AppVersionCheckResponse].
extension AppVersionCheckResponsePatterns on AppVersionCheckResponse {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AppVersionCheckResponse value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AppVersionCheckResponse() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AppVersionCheckResponse value)  $default,){
final _that = this;
switch (_that) {
case _AppVersionCheckResponse():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AppVersionCheckResponse value)?  $default,){
final _that = this;
switch (_that) {
case _AppVersionCheckResponse() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: 'force_update')  bool forceUpdate, @JsonKey(name: 'soft_update')  bool softUpdate, @JsonKey(name: 'min_supported_version')  String minSupportedVersion, @JsonKey(name: 'min_supported_build')  int minSupportedBuild, @JsonKey(name: 'latest_version')  String latestVersion, @JsonKey(name: 'latest_build')  int latestBuild, @JsonKey(name: 'update_url')  String updateUrl,  String message)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AppVersionCheckResponse() when $default != null:
return $default(_that.forceUpdate,_that.softUpdate,_that.minSupportedVersion,_that.minSupportedBuild,_that.latestVersion,_that.latestBuild,_that.updateUrl,_that.message);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: 'force_update')  bool forceUpdate, @JsonKey(name: 'soft_update')  bool softUpdate, @JsonKey(name: 'min_supported_version')  String minSupportedVersion, @JsonKey(name: 'min_supported_build')  int minSupportedBuild, @JsonKey(name: 'latest_version')  String latestVersion, @JsonKey(name: 'latest_build')  int latestBuild, @JsonKey(name: 'update_url')  String updateUrl,  String message)  $default,) {final _that = this;
switch (_that) {
case _AppVersionCheckResponse():
return $default(_that.forceUpdate,_that.softUpdate,_that.minSupportedVersion,_that.minSupportedBuild,_that.latestVersion,_that.latestBuild,_that.updateUrl,_that.message);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: 'force_update')  bool forceUpdate, @JsonKey(name: 'soft_update')  bool softUpdate, @JsonKey(name: 'min_supported_version')  String minSupportedVersion, @JsonKey(name: 'min_supported_build')  int minSupportedBuild, @JsonKey(name: 'latest_version')  String latestVersion, @JsonKey(name: 'latest_build')  int latestBuild, @JsonKey(name: 'update_url')  String updateUrl,  String message)?  $default,) {final _that = this;
switch (_that) {
case _AppVersionCheckResponse() when $default != null:
return $default(_that.forceUpdate,_that.softUpdate,_that.minSupportedVersion,_that.minSupportedBuild,_that.latestVersion,_that.latestBuild,_that.updateUrl,_that.message);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _AppVersionCheckResponse implements AppVersionCheckResponse {
  const _AppVersionCheckResponse({@JsonKey(name: 'force_update') this.forceUpdate = false, @JsonKey(name: 'soft_update') this.softUpdate = false, @JsonKey(name: 'min_supported_version') this.minSupportedVersion = '', @JsonKey(name: 'min_supported_build') this.minSupportedBuild = 0, @JsonKey(name: 'latest_version') this.latestVersion = '', @JsonKey(name: 'latest_build') this.latestBuild = 0, @JsonKey(name: 'update_url') this.updateUrl = '', this.message = ''});
  factory _AppVersionCheckResponse.fromJson(Map<String, dynamic> json) => _$AppVersionCheckResponseFromJson(json);

@override@JsonKey(name: 'force_update') final  bool forceUpdate;
@override@JsonKey(name: 'soft_update') final  bool softUpdate;
@override@JsonKey(name: 'min_supported_version') final  String minSupportedVersion;
@override@JsonKey(name: 'min_supported_build') final  int minSupportedBuild;
@override@JsonKey(name: 'latest_version') final  String latestVersion;
@override@JsonKey(name: 'latest_build') final  int latestBuild;
@override@JsonKey(name: 'update_url') final  String updateUrl;
@override@JsonKey() final  String message;

/// Create a copy of AppVersionCheckResponse
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AppVersionCheckResponseCopyWith<_AppVersionCheckResponse> get copyWith => __$AppVersionCheckResponseCopyWithImpl<_AppVersionCheckResponse>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$AppVersionCheckResponseToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AppVersionCheckResponse&&(identical(other.forceUpdate, forceUpdate) || other.forceUpdate == forceUpdate)&&(identical(other.softUpdate, softUpdate) || other.softUpdate == softUpdate)&&(identical(other.minSupportedVersion, minSupportedVersion) || other.minSupportedVersion == minSupportedVersion)&&(identical(other.minSupportedBuild, minSupportedBuild) || other.minSupportedBuild == minSupportedBuild)&&(identical(other.latestVersion, latestVersion) || other.latestVersion == latestVersion)&&(identical(other.latestBuild, latestBuild) || other.latestBuild == latestBuild)&&(identical(other.updateUrl, updateUrl) || other.updateUrl == updateUrl)&&(identical(other.message, message) || other.message == message));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,forceUpdate,softUpdate,minSupportedVersion,minSupportedBuild,latestVersion,latestBuild,updateUrl,message);
}

@override
String toString() {
    return 'AppVersionCheckResponse(forceUpdate: $forceUpdate, softUpdate: $softUpdate, minSupportedVersion: $minSupportedVersion, minSupportedBuild: $minSupportedBuild, latestVersion: $latestVersion, latestBuild: $latestBuild, updateUrl: $updateUrl, message: $message)';
}


}

/// @nodoc
abstract mixin class _$AppVersionCheckResponseCopyWith<$Res> implements $AppVersionCheckResponseCopyWith<$Res> {
  factory _$AppVersionCheckResponseCopyWith(_AppVersionCheckResponse value, $Res Function(_AppVersionCheckResponse) _then) = __$AppVersionCheckResponseCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: 'force_update') bool forceUpdate,@JsonKey(name: 'soft_update') bool softUpdate,@JsonKey(name: 'min_supported_version') String minSupportedVersion,@JsonKey(name: 'min_supported_build') int minSupportedBuild,@JsonKey(name: 'latest_version') String latestVersion,@JsonKey(name: 'latest_build') int latestBuild,@JsonKey(name: 'update_url') String updateUrl, String message
});




}
/// @nodoc
class __$AppVersionCheckResponseCopyWithImpl<$Res>
    implements _$AppVersionCheckResponseCopyWith<$Res> {
  __$AppVersionCheckResponseCopyWithImpl(this._self, this._then);

  final _AppVersionCheckResponse _self;
  final $Res Function(_AppVersionCheckResponse) _then;

/// Create a copy of AppVersionCheckResponse
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? forceUpdate = null,Object? softUpdate = null,Object? minSupportedVersion = null,Object? minSupportedBuild = null,Object? latestVersion = null,Object? latestBuild = null,Object? updateUrl = null,Object? message = null,}) {
  return _then(_AppVersionCheckResponse(
forceUpdate: null == forceUpdate ? _self.forceUpdate : forceUpdate // ignore: cast_nullable_to_non_nullable
as bool,softUpdate: null == softUpdate ? _self.softUpdate : softUpdate // ignore: cast_nullable_to_non_nullable
as bool,minSupportedVersion: null == minSupportedVersion ? _self.minSupportedVersion : minSupportedVersion // ignore: cast_nullable_to_non_nullable
as String,minSupportedBuild: null == minSupportedBuild ? _self.minSupportedBuild : minSupportedBuild // ignore: cast_nullable_to_non_nullable
as int,latestVersion: null == latestVersion ? _self.latestVersion : latestVersion // ignore: cast_nullable_to_non_nullable
as String,latestBuild: null == latestBuild ? _self.latestBuild : latestBuild // ignore: cast_nullable_to_non_nullable
as int,updateUrl: null == updateUrl ? _self.updateUrl : updateUrl // ignore: cast_nullable_to_non_nullable
as String,message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
