// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'agent.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$AgentRecord {

@JsonKey(name: '\$id') String get id; String get name; String? get description; bool get isDefault; bool get isActive;@JsonKey(name: '\$createdAt') String get createdAt;@JsonKey(name: '\$updatedAt') String get updatedAt;
/// Create a copy of AgentRecord
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AgentRecordCopyWith<AgentRecord> get copyWith => _$AgentRecordCopyWithImpl<AgentRecord>(this as AgentRecord, _$identity);

  /// Serializes this AgentRecord to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as AgentRecord;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AgentRecord&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.isDefault, _this.isDefault) || other.isDefault == _this.isDefault)&&(identical(other.isActive, _this.isActive) || other.isActive == _this.isActive)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as AgentRecord;
  return Object.hash(runtimeType,_this.id,_this.name,_this.description,_this.isDefault,_this.isActive,_this.createdAt,_this.updatedAt);
}

@override
String toString() {
  final _this = this as AgentRecord;
  return 'AgentRecord(id: ${_this.id}, name: ${_this.name}, description: ${_this.description}, isDefault: ${_this.isDefault}, isActive: ${_this.isActive}, createdAt: ${_this.createdAt}, updatedAt: ${_this.updatedAt})';
}


}

/// @nodoc
abstract mixin class $AgentRecordCopyWith<$Res>  {
  factory $AgentRecordCopyWith(AgentRecord value, $Res Function(AgentRecord) _then) = _$AgentRecordCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: '\$id') String id, String name, String? description, bool isDefault, bool isActive,@JsonKey(name: '\$createdAt') String createdAt,@JsonKey(name: '\$updatedAt') String updatedAt
});




}
/// @nodoc
class _$AgentRecordCopyWithImpl<$Res>
    implements $AgentRecordCopyWith<$Res> {
  _$AgentRecordCopyWithImpl(this._self, this._then);

  final AgentRecord _self;
  final $Res Function(AgentRecord) _then;

/// Create a copy of AgentRecord
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? description = freezed,Object? isDefault = null,Object? isActive = null,Object? createdAt = null,Object? updatedAt = null,}) {
  return _then(AgentRecord(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,isDefault: null == isDefault ? _self.isDefault : isDefault // ignore: cast_nullable_to_non_nullable
as bool,isActive: null == isActive ? _self.isActive : isActive // ignore: cast_nullable_to_non_nullable
as bool,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as String,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [AgentRecord].
extension AgentRecordPatterns on AgentRecord {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AgentRecord value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AgentRecord() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AgentRecord value)  $default,){
final _that = this;
switch (_that) {
case _AgentRecord():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AgentRecord value)?  $default,){
final _that = this;
switch (_that) {
case _AgentRecord() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: '\$id')  String id,  String name,  String? description,  bool isDefault,  bool isActive, @JsonKey(name: '\$createdAt')  String createdAt, @JsonKey(name: '\$updatedAt')  String updatedAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AgentRecord() when $default != null:
return $default(_that.id,_that.name,_that.description,_that.isDefault,_that.isActive,_that.createdAt,_that.updatedAt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: '\$id')  String id,  String name,  String? description,  bool isDefault,  bool isActive, @JsonKey(name: '\$createdAt')  String createdAt, @JsonKey(name: '\$updatedAt')  String updatedAt)  $default,) {final _that = this;
switch (_that) {
case _AgentRecord():
return $default(_that.id,_that.name,_that.description,_that.isDefault,_that.isActive,_that.createdAt,_that.updatedAt);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: '\$id')  String id,  String name,  String? description,  bool isDefault,  bool isActive, @JsonKey(name: '\$createdAt')  String createdAt, @JsonKey(name: '\$updatedAt')  String updatedAt)?  $default,) {final _that = this;
switch (_that) {
case _AgentRecord() when $default != null:
return $default(_that.id,_that.name,_that.description,_that.isDefault,_that.isActive,_that.createdAt,_that.updatedAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _AgentRecord extends AgentRecord {
  const _AgentRecord({@JsonKey(name: '\$id') required this.id, required this.name, this.description, this.isDefault = false, this.isActive = true, @JsonKey(name: '\$createdAt') required this.createdAt, @JsonKey(name: '\$updatedAt') required this.updatedAt}): super._();
  factory _AgentRecord.fromJson(Map<String, dynamic> json) => _$AgentRecordFromJson(json);

@override@JsonKey(name: '\$id') final  String id;
@override final  String name;
@override final  String? description;
@override@JsonKey() final  bool isDefault;
@override@JsonKey() final  bool isActive;
@override@JsonKey(name: '\$createdAt') final  String createdAt;
@override@JsonKey(name: '\$updatedAt') final  String updatedAt;

/// Create a copy of AgentRecord
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AgentRecordCopyWith<_AgentRecord> get copyWith => __$AgentRecordCopyWithImpl<_AgentRecord>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$AgentRecordToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AgentRecord&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.description, description) || other.description == description)&&(identical(other.isDefault, isDefault) || other.isDefault == isDefault)&&(identical(other.isActive, isActive) || other.isActive == isActive)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,description,isDefault,isActive,createdAt,updatedAt);
}

@override
String toString() {
    return 'AgentRecord(id: $id, name: $name, description: $description, isDefault: $isDefault, isActive: $isActive, createdAt: $createdAt, updatedAt: $updatedAt)';
}


}

/// @nodoc
abstract mixin class _$AgentRecordCopyWith<$Res> implements $AgentRecordCopyWith<$Res> {
  factory _$AgentRecordCopyWith(_AgentRecord value, $Res Function(_AgentRecord) _then) = __$AgentRecordCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: '\$id') String id, String name, String? description, bool isDefault, bool isActive,@JsonKey(name: '\$createdAt') String createdAt,@JsonKey(name: '\$updatedAt') String updatedAt
});




}
/// @nodoc
class __$AgentRecordCopyWithImpl<$Res>
    implements _$AgentRecordCopyWith<$Res> {
  __$AgentRecordCopyWithImpl(this._self, this._then);

  final _AgentRecord _self;
  final $Res Function(_AgentRecord) _then;

/// Create a copy of AgentRecord
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? description = freezed,Object? isDefault = null,Object? isActive = null,Object? createdAt = null,Object? updatedAt = null,}) {
  return _then(_AgentRecord(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,isDefault: null == isDefault ? _self.isDefault : isDefault // ignore: cast_nullable_to_non_nullable
as bool,isActive: null == isActive ? _self.isActive : isActive // ignore: cast_nullable_to_non_nullable
as bool,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as String,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
