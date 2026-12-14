// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'user_expansion_preferences_provider.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$UserExpansionData {

 bool get isExpanded; int get usageCount; DateTime? get lastUsed; DateTime? get lastToggled; bool get isUserPreference; bool get isPinned; Map<String, dynamic>? get metadata;
/// Create a copy of UserExpansionData
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$UserExpansionDataCopyWith<UserExpansionData> get copyWith => _$UserExpansionDataCopyWithImpl<UserExpansionData>(this as UserExpansionData, _$identity);

  /// Serializes this UserExpansionData to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as UserExpansionData;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is UserExpansionData&&(identical(other.isExpanded, _this.isExpanded) || other.isExpanded == _this.isExpanded)&&(identical(other.usageCount, _this.usageCount) || other.usageCount == _this.usageCount)&&(identical(other.lastUsed, _this.lastUsed) || other.lastUsed == _this.lastUsed)&&(identical(other.lastToggled, _this.lastToggled) || other.lastToggled == _this.lastToggled)&&(identical(other.isUserPreference, _this.isUserPreference) || other.isUserPreference == _this.isUserPreference)&&(identical(other.isPinned, _this.isPinned) || other.isPinned == _this.isPinned)&&const DeepCollectionEquality().equals(other.metadata, _this.metadata));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as UserExpansionData;
  return Object.hash(runtimeType,_this.isExpanded,_this.usageCount,_this.lastUsed,_this.lastToggled,_this.isUserPreference,_this.isPinned,const DeepCollectionEquality().hash(_this.metadata));
}

@override
String toString() {
  final _this = this as UserExpansionData;
  return 'UserExpansionData(isExpanded: ${_this.isExpanded}, usageCount: ${_this.usageCount}, lastUsed: ${_this.lastUsed}, lastToggled: ${_this.lastToggled}, isUserPreference: ${_this.isUserPreference}, isPinned: ${_this.isPinned}, metadata: ${_this.metadata})';
}


}

/// @nodoc
abstract mixin class $UserExpansionDataCopyWith<$Res>  {
  factory $UserExpansionDataCopyWith(UserExpansionData value, $Res Function(UserExpansionData) _then) = _$UserExpansionDataCopyWithImpl;
@useResult
$Res call({
 bool isExpanded, int usageCount, DateTime? lastUsed, DateTime? lastToggled, bool isUserPreference, bool isPinned, Map<String, dynamic>? metadata
});




}
/// @nodoc
class _$UserExpansionDataCopyWithImpl<$Res>
    implements $UserExpansionDataCopyWith<$Res> {
  _$UserExpansionDataCopyWithImpl(this._self, this._then);

  final UserExpansionData _self;
  final $Res Function(UserExpansionData) _then;

/// Create a copy of UserExpansionData
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? isExpanded = null,Object? usageCount = null,Object? lastUsed = freezed,Object? lastToggled = freezed,Object? isUserPreference = null,Object? isPinned = null,Object? metadata = freezed,}) {
  return _then(UserExpansionData(
isExpanded: null == isExpanded ? _self.isExpanded : isExpanded // ignore: cast_nullable_to_non_nullable
as bool,usageCount: null == usageCount ? _self.usageCount : usageCount // ignore: cast_nullable_to_non_nullable
as int,lastUsed: freezed == lastUsed ? _self.lastUsed : lastUsed // ignore: cast_nullable_to_non_nullable
as DateTime?,lastToggled: freezed == lastToggled ? _self.lastToggled : lastToggled // ignore: cast_nullable_to_non_nullable
as DateTime?,isUserPreference: null == isUserPreference ? _self.isUserPreference : isUserPreference // ignore: cast_nullable_to_non_nullable
as bool,isPinned: null == isPinned ? _self.isPinned : isPinned // ignore: cast_nullable_to_non_nullable
as bool,metadata: freezed == metadata ? _self.metadata : metadata // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>?,
  ));
}

}


/// Adds pattern-matching-related methods to [UserExpansionData].
extension UserExpansionDataPatterns on UserExpansionData {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _UserExpansionData value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _UserExpansionData() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _UserExpansionData value)  $default,){
final _that = this;
switch (_that) {
case _UserExpansionData():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _UserExpansionData value)?  $default,){
final _that = this;
switch (_that) {
case _UserExpansionData() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool isExpanded,  int usageCount,  DateTime? lastUsed,  DateTime? lastToggled,  bool isUserPreference,  bool isPinned,  Map<String, dynamic>? metadata)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _UserExpansionData() when $default != null:
return $default(_that.isExpanded,_that.usageCount,_that.lastUsed,_that.lastToggled,_that.isUserPreference,_that.isPinned,_that.metadata);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool isExpanded,  int usageCount,  DateTime? lastUsed,  DateTime? lastToggled,  bool isUserPreference,  bool isPinned,  Map<String, dynamic>? metadata)  $default,) {final _that = this;
switch (_that) {
case _UserExpansionData():
return $default(_that.isExpanded,_that.usageCount,_that.lastUsed,_that.lastToggled,_that.isUserPreference,_that.isPinned,_that.metadata);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool isExpanded,  int usageCount,  DateTime? lastUsed,  DateTime? lastToggled,  bool isUserPreference,  bool isPinned,  Map<String, dynamic>? metadata)?  $default,) {final _that = this;
switch (_that) {
case _UserExpansionData() when $default != null:
return $default(_that.isExpanded,_that.usageCount,_that.lastUsed,_that.lastToggled,_that.isUserPreference,_that.isPinned,_that.metadata);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _UserExpansionData extends UserExpansionData {
  const _UserExpansionData({this.isExpanded = false, this.usageCount = 0, this.lastUsed, this.lastToggled, this.isUserPreference = false, this.isPinned = false,  Map<String, dynamic>? metadata}): _metadata = metadata,super._();
  factory _UserExpansionData.fromJson(Map<String, dynamic> json) => _$UserExpansionDataFromJson(json);

@override@JsonKey() final  bool isExpanded;
@override@JsonKey() final  int usageCount;
@override final  DateTime? lastUsed;
@override final  DateTime? lastToggled;
@override@JsonKey() final  bool isUserPreference;
@override@JsonKey() final  bool isPinned;
 final  Map<String, dynamic>? _metadata;
@override Map<String, dynamic>? get metadata {
  final value = _metadata;
  if (value == null) return null;
  if (_metadata is EqualUnmodifiableMapView) return _metadata;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(value);
}


/// Create a copy of UserExpansionData
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$UserExpansionDataCopyWith<_UserExpansionData> get copyWith => __$UserExpansionDataCopyWithImpl<_UserExpansionData>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$UserExpansionDataToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _UserExpansionData&&(identical(other.isExpanded, isExpanded) || other.isExpanded == isExpanded)&&(identical(other.usageCount, usageCount) || other.usageCount == usageCount)&&(identical(other.lastUsed, lastUsed) || other.lastUsed == lastUsed)&&(identical(other.lastToggled, lastToggled) || other.lastToggled == lastToggled)&&(identical(other.isUserPreference, isUserPreference) || other.isUserPreference == isUserPreference)&&(identical(other.isPinned, isPinned) || other.isPinned == isPinned)&&const DeepCollectionEquality().equals(other.metadata, _metadata));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,isExpanded,usageCount,lastUsed,lastToggled,isUserPreference,isPinned,const DeepCollectionEquality().hash(_metadata));
}

@override
String toString() {
    return 'UserExpansionData(isExpanded: $isExpanded, usageCount: $usageCount, lastUsed: $lastUsed, lastToggled: $lastToggled, isUserPreference: $isUserPreference, isPinned: $isPinned, metadata: $metadata)';
}


}

/// @nodoc
abstract mixin class _$UserExpansionDataCopyWith<$Res> implements $UserExpansionDataCopyWith<$Res> {
  factory _$UserExpansionDataCopyWith(_UserExpansionData value, $Res Function(_UserExpansionData) _then) = __$UserExpansionDataCopyWithImpl;
@override @useResult
$Res call({
 bool isExpanded, int usageCount, DateTime? lastUsed, DateTime? lastToggled, bool isUserPreference, bool isPinned, Map<String, dynamic>? metadata
});




}
/// @nodoc
class __$UserExpansionDataCopyWithImpl<$Res>
    implements _$UserExpansionDataCopyWith<$Res> {
  __$UserExpansionDataCopyWithImpl(this._self, this._then);

  final _UserExpansionData _self;
  final $Res Function(_UserExpansionData) _then;

/// Create a copy of UserExpansionData
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? isExpanded = null,Object? usageCount = null,Object? lastUsed = freezed,Object? lastToggled = freezed,Object? isUserPreference = null,Object? isPinned = null,Object? metadata = freezed,}) {
  return _then(_UserExpansionData(
isExpanded: null == isExpanded ? _self.isExpanded : isExpanded // ignore: cast_nullable_to_non_nullable
as bool,usageCount: null == usageCount ? _self.usageCount : usageCount // ignore: cast_nullable_to_non_nullable
as int,lastUsed: freezed == lastUsed ? _self.lastUsed : lastUsed // ignore: cast_nullable_to_non_nullable
as DateTime?,lastToggled: freezed == lastToggled ? _self.lastToggled : lastToggled // ignore: cast_nullable_to_non_nullable
as DateTime?,isUserPreference: null == isUserPreference ? _self.isUserPreference : isUserPreference // ignore: cast_nullable_to_non_nullable
as bool,isPinned: null == isPinned ? _self.isPinned : isPinned // ignore: cast_nullable_to_non_nullable
as bool,metadata: freezed == metadata ? _self._metadata : metadata // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>?,
  ));
}


}


/// @nodoc
mixin _$UserExpansionPreferences {

 Map<String, UserExpansionData> get expansions; bool get smartExpansionEnabled; int get smartExpansionThreshold; int get smartExpansionHours; DateTime? get lastSync; String get version;
/// Create a copy of UserExpansionPreferences
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$UserExpansionPreferencesCopyWith<UserExpansionPreferences> get copyWith => _$UserExpansionPreferencesCopyWithImpl<UserExpansionPreferences>(this as UserExpansionPreferences, _$identity);

  /// Serializes this UserExpansionPreferences to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as UserExpansionPreferences;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is UserExpansionPreferences&&const DeepCollectionEquality().equals(other.expansions, _this.expansions)&&(identical(other.smartExpansionEnabled, _this.smartExpansionEnabled) || other.smartExpansionEnabled == _this.smartExpansionEnabled)&&(identical(other.smartExpansionThreshold, _this.smartExpansionThreshold) || other.smartExpansionThreshold == _this.smartExpansionThreshold)&&(identical(other.smartExpansionHours, _this.smartExpansionHours) || other.smartExpansionHours == _this.smartExpansionHours)&&(identical(other.lastSync, _this.lastSync) || other.lastSync == _this.lastSync)&&(identical(other.version, _this.version) || other.version == _this.version));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as UserExpansionPreferences;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.expansions),_this.smartExpansionEnabled,_this.smartExpansionThreshold,_this.smartExpansionHours,_this.lastSync,_this.version);
}

@override
String toString() {
  final _this = this as UserExpansionPreferences;
  return 'UserExpansionPreferences(expansions: ${_this.expansions}, smartExpansionEnabled: ${_this.smartExpansionEnabled}, smartExpansionThreshold: ${_this.smartExpansionThreshold}, smartExpansionHours: ${_this.smartExpansionHours}, lastSync: ${_this.lastSync}, version: ${_this.version})';
}


}

/// @nodoc
abstract mixin class $UserExpansionPreferencesCopyWith<$Res>  {
  factory $UserExpansionPreferencesCopyWith(UserExpansionPreferences value, $Res Function(UserExpansionPreferences) _then) = _$UserExpansionPreferencesCopyWithImpl;
@useResult
$Res call({
 Map<String, UserExpansionData> expansions, bool smartExpansionEnabled, int smartExpansionThreshold, int smartExpansionHours, DateTime? lastSync, String version
});




}
/// @nodoc
class _$UserExpansionPreferencesCopyWithImpl<$Res>
    implements $UserExpansionPreferencesCopyWith<$Res> {
  _$UserExpansionPreferencesCopyWithImpl(this._self, this._then);

  final UserExpansionPreferences _self;
  final $Res Function(UserExpansionPreferences) _then;

/// Create a copy of UserExpansionPreferences
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? expansions = null,Object? smartExpansionEnabled = null,Object? smartExpansionThreshold = null,Object? smartExpansionHours = null,Object? lastSync = freezed,Object? version = null,}) {
  return _then(UserExpansionPreferences(
expansions: null == expansions ? _self.expansions : expansions // ignore: cast_nullable_to_non_nullable
as Map<String, UserExpansionData>,smartExpansionEnabled: null == smartExpansionEnabled ? _self.smartExpansionEnabled : smartExpansionEnabled // ignore: cast_nullable_to_non_nullable
as bool,smartExpansionThreshold: null == smartExpansionThreshold ? _self.smartExpansionThreshold : smartExpansionThreshold // ignore: cast_nullable_to_non_nullable
as int,smartExpansionHours: null == smartExpansionHours ? _self.smartExpansionHours : smartExpansionHours // ignore: cast_nullable_to_non_nullable
as int,lastSync: freezed == lastSync ? _self.lastSync : lastSync // ignore: cast_nullable_to_non_nullable
as DateTime?,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [UserExpansionPreferences].
extension UserExpansionPreferencesPatterns on UserExpansionPreferences {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _UserExpansionPreferences value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _UserExpansionPreferences() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _UserExpansionPreferences value)  $default,){
final _that = this;
switch (_that) {
case _UserExpansionPreferences():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _UserExpansionPreferences value)?  $default,){
final _that = this;
switch (_that) {
case _UserExpansionPreferences() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( Map<String, UserExpansionData> expansions,  bool smartExpansionEnabled,  int smartExpansionThreshold,  int smartExpansionHours,  DateTime? lastSync,  String version)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _UserExpansionPreferences() when $default != null:
return $default(_that.expansions,_that.smartExpansionEnabled,_that.smartExpansionThreshold,_that.smartExpansionHours,_that.lastSync,_that.version);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( Map<String, UserExpansionData> expansions,  bool smartExpansionEnabled,  int smartExpansionThreshold,  int smartExpansionHours,  DateTime? lastSync,  String version)  $default,) {final _that = this;
switch (_that) {
case _UserExpansionPreferences():
return $default(_that.expansions,_that.smartExpansionEnabled,_that.smartExpansionThreshold,_that.smartExpansionHours,_that.lastSync,_that.version);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( Map<String, UserExpansionData> expansions,  bool smartExpansionEnabled,  int smartExpansionThreshold,  int smartExpansionHours,  DateTime? lastSync,  String version)?  $default,) {final _that = this;
switch (_that) {
case _UserExpansionPreferences() when $default != null:
return $default(_that.expansions,_that.smartExpansionEnabled,_that.smartExpansionThreshold,_that.smartExpansionHours,_that.lastSync,_that.version);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _UserExpansionPreferences extends UserExpansionPreferences {
  const _UserExpansionPreferences({ Map<String, UserExpansionData> expansions = const <String, UserExpansionData>{}, this.smartExpansionEnabled = true, this.smartExpansionThreshold = 5, this.smartExpansionHours = 24, this.lastSync, this.version = '1.0.0'}): _expansions = expansions,super._();
  factory _UserExpansionPreferences.fromJson(Map<String, dynamic> json) => _$UserExpansionPreferencesFromJson(json);

 final  Map<String, UserExpansionData> _expansions;
@override@JsonKey() Map<String, UserExpansionData> get expansions {
  if (_expansions is EqualUnmodifiableMapView) return _expansions;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_expansions);
}

@override@JsonKey() final  bool smartExpansionEnabled;
@override@JsonKey() final  int smartExpansionThreshold;
@override@JsonKey() final  int smartExpansionHours;
@override final  DateTime? lastSync;
@override@JsonKey() final  String version;

/// Create a copy of UserExpansionPreferences
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$UserExpansionPreferencesCopyWith<_UserExpansionPreferences> get copyWith => __$UserExpansionPreferencesCopyWithImpl<_UserExpansionPreferences>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$UserExpansionPreferencesToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _UserExpansionPreferences&&const DeepCollectionEquality().equals(other.expansions, _expansions)&&(identical(other.smartExpansionEnabled, smartExpansionEnabled) || other.smartExpansionEnabled == smartExpansionEnabled)&&(identical(other.smartExpansionThreshold, smartExpansionThreshold) || other.smartExpansionThreshold == smartExpansionThreshold)&&(identical(other.smartExpansionHours, smartExpansionHours) || other.smartExpansionHours == smartExpansionHours)&&(identical(other.lastSync, lastSync) || other.lastSync == lastSync)&&(identical(other.version, version) || other.version == version));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_expansions),smartExpansionEnabled,smartExpansionThreshold,smartExpansionHours,lastSync,version);
}

@override
String toString() {
    return 'UserExpansionPreferences(expansions: $expansions, smartExpansionEnabled: $smartExpansionEnabled, smartExpansionThreshold: $smartExpansionThreshold, smartExpansionHours: $smartExpansionHours, lastSync: $lastSync, version: $version)';
}


}

/// @nodoc
abstract mixin class _$UserExpansionPreferencesCopyWith<$Res> implements $UserExpansionPreferencesCopyWith<$Res> {
  factory _$UserExpansionPreferencesCopyWith(_UserExpansionPreferences value, $Res Function(_UserExpansionPreferences) _then) = __$UserExpansionPreferencesCopyWithImpl;
@override @useResult
$Res call({
 Map<String, UserExpansionData> expansions, bool smartExpansionEnabled, int smartExpansionThreshold, int smartExpansionHours, DateTime? lastSync, String version
});




}
/// @nodoc
class __$UserExpansionPreferencesCopyWithImpl<$Res>
    implements _$UserExpansionPreferencesCopyWith<$Res> {
  __$UserExpansionPreferencesCopyWithImpl(this._self, this._then);

  final _UserExpansionPreferences _self;
  final $Res Function(_UserExpansionPreferences) _then;

/// Create a copy of UserExpansionPreferences
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? expansions = null,Object? smartExpansionEnabled = null,Object? smartExpansionThreshold = null,Object? smartExpansionHours = null,Object? lastSync = freezed,Object? version = null,}) {
  return _then(_UserExpansionPreferences(
expansions: null == expansions ? _self._expansions : expansions // ignore: cast_nullable_to_non_nullable
as Map<String, UserExpansionData>,smartExpansionEnabled: null == smartExpansionEnabled ? _self.smartExpansionEnabled : smartExpansionEnabled // ignore: cast_nullable_to_non_nullable
as bool,smartExpansionThreshold: null == smartExpansionThreshold ? _self.smartExpansionThreshold : smartExpansionThreshold // ignore: cast_nullable_to_non_nullable
as int,smartExpansionHours: null == smartExpansionHours ? _self.smartExpansionHours : smartExpansionHours // ignore: cast_nullable_to_non_nullable
as int,lastSync: freezed == lastSync ? _self.lastSync : lastSync // ignore: cast_nullable_to_non_nullable
as DateTime?,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
