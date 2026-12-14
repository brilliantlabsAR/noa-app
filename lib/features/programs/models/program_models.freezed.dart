// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'program_models.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$CapabilityFlags {

 bool get luaRichTextOnly;
/// Create a copy of CapabilityFlags
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CapabilityFlagsCopyWith<CapabilityFlags> get copyWith => _$CapabilityFlagsCopyWithImpl<CapabilityFlags>(this as CapabilityFlags, _$identity);

  /// Serializes this CapabilityFlags to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as CapabilityFlags;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CapabilityFlags&&(identical(other.luaRichTextOnly, _this.luaRichTextOnly) || other.luaRichTextOnly == _this.luaRichTextOnly));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as CapabilityFlags;
  return Object.hash(runtimeType,_this.luaRichTextOnly);
}

@override
String toString() {
  final _this = this as CapabilityFlags;
  return 'CapabilityFlags(luaRichTextOnly: ${_this.luaRichTextOnly})';
}


}

/// @nodoc
abstract mixin class $CapabilityFlagsCopyWith<$Res>  {
  factory $CapabilityFlagsCopyWith(CapabilityFlags value, $Res Function(CapabilityFlags) _then) = _$CapabilityFlagsCopyWithImpl;
@useResult
$Res call({
 bool luaRichTextOnly
});




}
/// @nodoc
class _$CapabilityFlagsCopyWithImpl<$Res>
    implements $CapabilityFlagsCopyWith<$Res> {
  _$CapabilityFlagsCopyWithImpl(this._self, this._then);

  final CapabilityFlags _self;
  final $Res Function(CapabilityFlags) _then;

/// Create a copy of CapabilityFlags
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? luaRichTextOnly = null,}) {
  return _then(CapabilityFlags(
luaRichTextOnly: null == luaRichTextOnly ? _self.luaRichTextOnly : luaRichTextOnly // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [CapabilityFlags].
extension CapabilityFlagsPatterns on CapabilityFlags {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _CapabilityFlags value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _CapabilityFlags() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _CapabilityFlags value)  $default,){
final _that = this;
switch (_that) {
case _CapabilityFlags():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _CapabilityFlags value)?  $default,){
final _that = this;
switch (_that) {
case _CapabilityFlags() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool luaRichTextOnly)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _CapabilityFlags() when $default != null:
return $default(_that.luaRichTextOnly);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool luaRichTextOnly)  $default,) {final _that = this;
switch (_that) {
case _CapabilityFlags():
return $default(_that.luaRichTextOnly);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool luaRichTextOnly)?  $default,) {final _that = this;
switch (_that) {
case _CapabilityFlags() when $default != null:
return $default(_that.luaRichTextOnly);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _CapabilityFlags implements CapabilityFlags {
  const _CapabilityFlags({this.luaRichTextOnly = true});
  factory _CapabilityFlags.fromJson(Map<String, dynamic> json) => _$CapabilityFlagsFromJson(json);

@override@JsonKey() final  bool luaRichTextOnly;

/// Create a copy of CapabilityFlags
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CapabilityFlagsCopyWith<_CapabilityFlags> get copyWith => __$CapabilityFlagsCopyWithImpl<_CapabilityFlags>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$CapabilityFlagsToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _CapabilityFlags&&(identical(other.luaRichTextOnly, luaRichTextOnly) || other.luaRichTextOnly == luaRichTextOnly));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,luaRichTextOnly);
}

@override
String toString() {
    return 'CapabilityFlags(luaRichTextOnly: $luaRichTextOnly)';
}


}

/// @nodoc
abstract mixin class _$CapabilityFlagsCopyWith<$Res> implements $CapabilityFlagsCopyWith<$Res> {
  factory _$CapabilityFlagsCopyWith(_CapabilityFlags value, $Res Function(_CapabilityFlags) _then) = __$CapabilityFlagsCopyWithImpl;
@override @useResult
$Res call({
 bool luaRichTextOnly
});




}
/// @nodoc
class __$CapabilityFlagsCopyWithImpl<$Res>
    implements _$CapabilityFlagsCopyWith<$Res> {
  __$CapabilityFlagsCopyWithImpl(this._self, this._then);

  final _CapabilityFlags _self;
  final $Res Function(_CapabilityFlags) _then;

/// Create a copy of CapabilityFlags
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? luaRichTextOnly = null,}) {
  return _then(_CapabilityFlags(
luaRichTextOnly: null == luaRichTextOnly ? _self.luaRichTextOnly : luaRichTextOnly // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}


/// @nodoc
mixin _$ProgramNode {

 String get id; ProgramNodeType get type; String? get label; Map<String, dynamic> get config; OffsetJson get position;
/// Create a copy of ProgramNode
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProgramNodeCopyWith<ProgramNode> get copyWith => _$ProgramNodeCopyWithImpl<ProgramNode>(this as ProgramNode, _$identity);

  /// Serializes this ProgramNode to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ProgramNode;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ProgramNode&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.label, _this.label) || other.label == _this.label)&&const DeepCollectionEquality().equals(other.config, _this.config)&&(identical(other.position, _this.position) || other.position == _this.position));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ProgramNode;
  return Object.hash(runtimeType,_this.id,_this.type,_this.label,const DeepCollectionEquality().hash(_this.config),_this.position);
}

@override
String toString() {
  final _this = this as ProgramNode;
  return 'ProgramNode(id: ${_this.id}, type: ${_this.type}, label: ${_this.label}, config: ${_this.config}, position: ${_this.position})';
}


}

/// @nodoc
abstract mixin class $ProgramNodeCopyWith<$Res>  {
  factory $ProgramNodeCopyWith(ProgramNode value, $Res Function(ProgramNode) _then) = _$ProgramNodeCopyWithImpl;
@useResult
$Res call({
 String id, ProgramNodeType type, String? label, Map<String, dynamic> config, OffsetJson position
});


$OffsetJsonCopyWith<$Res> get position;

}
/// @nodoc
class _$ProgramNodeCopyWithImpl<$Res>
    implements $ProgramNodeCopyWith<$Res> {
  _$ProgramNodeCopyWithImpl(this._self, this._then);

  final ProgramNode _self;
  final $Res Function(ProgramNode) _then;

/// Create a copy of ProgramNode
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? type = null,Object? label = freezed,Object? config = null,Object? position = null,}) {
  return _then(ProgramNode(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as ProgramNodeType,label: freezed == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String?,config: null == config ? _self.config : config // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,position: null == position ? _self.position : position // ignore: cast_nullable_to_non_nullable
as OffsetJson,
  ));
}
/// Create a copy of ProgramNode
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$OffsetJsonCopyWith<$Res> get position {
  
  return $OffsetJsonCopyWith<$Res>(_self.position, (value) {
    return _then(_self.copyWith(position: value));
  });
}
}


/// Adds pattern-matching-related methods to [ProgramNode].
extension ProgramNodePatterns on ProgramNode {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ProgramNode value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ProgramNode() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ProgramNode value)  $default,){
final _that = this;
switch (_that) {
case _ProgramNode():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ProgramNode value)?  $default,){
final _that = this;
switch (_that) {
case _ProgramNode() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  ProgramNodeType type,  String? label,  Map<String, dynamic> config,  OffsetJson position)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ProgramNode() when $default != null:
return $default(_that.id,_that.type,_that.label,_that.config,_that.position);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  ProgramNodeType type,  String? label,  Map<String, dynamic> config,  OffsetJson position)  $default,) {final _that = this;
switch (_that) {
case _ProgramNode():
return $default(_that.id,_that.type,_that.label,_that.config,_that.position);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  ProgramNodeType type,  String? label,  Map<String, dynamic> config,  OffsetJson position)?  $default,) {final _that = this;
switch (_that) {
case _ProgramNode() when $default != null:
return $default(_that.id,_that.type,_that.label,_that.config,_that.position);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ProgramNode implements ProgramNode {
  const _ProgramNode({required this.id, required this.type, this.label,  Map<String, dynamic> config = const <String, dynamic>{}, this.position = const OffsetJson(0, 0)}): _config = config;
  factory _ProgramNode.fromJson(Map<String, dynamic> json) => _$ProgramNodeFromJson(json);

@override final  String id;
@override final  ProgramNodeType type;
@override final  String? label;
 final  Map<String, dynamic> _config;
@override@JsonKey() Map<String, dynamic> get config {
  if (_config is EqualUnmodifiableMapView) return _config;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_config);
}

@override@JsonKey() final  OffsetJson position;

/// Create a copy of ProgramNode
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ProgramNodeCopyWith<_ProgramNode> get copyWith => __$ProgramNodeCopyWithImpl<_ProgramNode>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ProgramNodeToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ProgramNode&&(identical(other.id, id) || other.id == id)&&(identical(other.type, type) || other.type == type)&&(identical(other.label, label) || other.label == label)&&const DeepCollectionEquality().equals(other.config, _config)&&(identical(other.position, position) || other.position == position));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,type,label,const DeepCollectionEquality().hash(_config),position);
}

@override
String toString() {
    return 'ProgramNode(id: $id, type: $type, label: $label, config: $config, position: $position)';
}


}

/// @nodoc
abstract mixin class _$ProgramNodeCopyWith<$Res> implements $ProgramNodeCopyWith<$Res> {
  factory _$ProgramNodeCopyWith(_ProgramNode value, $Res Function(_ProgramNode) _then) = __$ProgramNodeCopyWithImpl;
@override @useResult
$Res call({
 String id, ProgramNodeType type, String? label, Map<String, dynamic> config, OffsetJson position
});


@override $OffsetJsonCopyWith<$Res> get position;

}
/// @nodoc
class __$ProgramNodeCopyWithImpl<$Res>
    implements _$ProgramNodeCopyWith<$Res> {
  __$ProgramNodeCopyWithImpl(this._self, this._then);

  final _ProgramNode _self;
  final $Res Function(_ProgramNode) _then;

/// Create a copy of ProgramNode
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? type = null,Object? label = freezed,Object? config = null,Object? position = null,}) {
  return _then(_ProgramNode(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as ProgramNodeType,label: freezed == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String?,config: null == config ? _self._config : config // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,position: null == position ? _self.position : position // ignore: cast_nullable_to_non_nullable
as OffsetJson,
  ));
}

/// Create a copy of ProgramNode
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$OffsetJsonCopyWith<$Res> get position {
  
  return $OffsetJsonCopyWith<$Res>(_self.position, (value) {
    return _then(_self.copyWith(position: value));
  });
}
}


/// @nodoc
mixin _$OffsetJson {

 double get x; double get y;
/// Create a copy of OffsetJson
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$OffsetJsonCopyWith<OffsetJson> get copyWith => _$OffsetJsonCopyWithImpl<OffsetJson>(this as OffsetJson, _$identity);

  /// Serializes this OffsetJson to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as OffsetJson;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is OffsetJson&&(identical(other.x, _this.x) || other.x == _this.x)&&(identical(other.y, _this.y) || other.y == _this.y));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as OffsetJson;
  return Object.hash(runtimeType,_this.x,_this.y);
}

@override
String toString() {
  final _this = this as OffsetJson;
  return 'OffsetJson(x: ${_this.x}, y: ${_this.y})';
}


}

/// @nodoc
abstract mixin class $OffsetJsonCopyWith<$Res>  {
  factory $OffsetJsonCopyWith(OffsetJson value, $Res Function(OffsetJson) _then) = _$OffsetJsonCopyWithImpl;
@useResult
$Res call({
 double x, double y
});




}
/// @nodoc
class _$OffsetJsonCopyWithImpl<$Res>
    implements $OffsetJsonCopyWith<$Res> {
  _$OffsetJsonCopyWithImpl(this._self, this._then);

  final OffsetJson _self;
  final $Res Function(OffsetJson) _then;

/// Create a copy of OffsetJson
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? x = null,Object? y = null,}) {
  return _then(OffsetJson(
null == x ? _self.x : x // ignore: cast_nullable_to_non_nullable
as double,null == y ? _self.y : y // ignore: cast_nullable_to_non_nullable
as double,
  ));
}

}


/// Adds pattern-matching-related methods to [OffsetJson].
extension OffsetJsonPatterns on OffsetJson {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _OffsetJson value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _OffsetJson() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _OffsetJson value)  $default,){
final _that = this;
switch (_that) {
case _OffsetJson():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _OffsetJson value)?  $default,){
final _that = this;
switch (_that) {
case _OffsetJson() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( double x,  double y)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _OffsetJson() when $default != null:
return $default(_that.x,_that.y);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( double x,  double y)  $default,) {final _that = this;
switch (_that) {
case _OffsetJson():
return $default(_that.x,_that.y);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( double x,  double y)?  $default,) {final _that = this;
switch (_that) {
case _OffsetJson() when $default != null:
return $default(_that.x,_that.y);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _OffsetJson implements OffsetJson {
  const _OffsetJson(this.x, this.y);
  factory _OffsetJson.fromJson(Map<String, dynamic> json) => _$OffsetJsonFromJson(json);

@override final  double x;
@override final  double y;

/// Create a copy of OffsetJson
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$OffsetJsonCopyWith<_OffsetJson> get copyWith => __$OffsetJsonCopyWithImpl<_OffsetJson>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$OffsetJsonToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _OffsetJson&&(identical(other.x, x) || other.x == x)&&(identical(other.y, y) || other.y == y));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,x,y);
}

@override
String toString() {
    return 'OffsetJson(x: $x, y: $y)';
}


}

/// @nodoc
abstract mixin class _$OffsetJsonCopyWith<$Res> implements $OffsetJsonCopyWith<$Res> {
  factory _$OffsetJsonCopyWith(_OffsetJson value, $Res Function(_OffsetJson) _then) = __$OffsetJsonCopyWithImpl;
@override @useResult
$Res call({
 double x, double y
});




}
/// @nodoc
class __$OffsetJsonCopyWithImpl<$Res>
    implements _$OffsetJsonCopyWith<$Res> {
  __$OffsetJsonCopyWithImpl(this._self, this._then);

  final _OffsetJson _self;
  final $Res Function(_OffsetJson) _then;

/// Create a copy of OffsetJson
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? x = null,Object? y = null,}) {
  return _then(_OffsetJson(
null == x ? _self.x : x // ignore: cast_nullable_to_non_nullable
as double,null == y ? _self.y : y // ignore: cast_nullable_to_non_nullable
as double,
  ));
}


}


/// @nodoc
mixin _$ProgramConnection {

 String get fromNodeId; String get toNodeId; String? get fromPort; String? get toPort; String? get passAs; String? get passFromKey;
/// Create a copy of ProgramConnection
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProgramConnectionCopyWith<ProgramConnection> get copyWith => _$ProgramConnectionCopyWithImpl<ProgramConnection>(this as ProgramConnection, _$identity);

  /// Serializes this ProgramConnection to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ProgramConnection;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ProgramConnection&&(identical(other.fromNodeId, _this.fromNodeId) || other.fromNodeId == _this.fromNodeId)&&(identical(other.toNodeId, _this.toNodeId) || other.toNodeId == _this.toNodeId)&&(identical(other.fromPort, _this.fromPort) || other.fromPort == _this.fromPort)&&(identical(other.toPort, _this.toPort) || other.toPort == _this.toPort)&&(identical(other.passAs, _this.passAs) || other.passAs == _this.passAs)&&(identical(other.passFromKey, _this.passFromKey) || other.passFromKey == _this.passFromKey));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ProgramConnection;
  return Object.hash(runtimeType,_this.fromNodeId,_this.toNodeId,_this.fromPort,_this.toPort,_this.passAs,_this.passFromKey);
}

@override
String toString() {
  final _this = this as ProgramConnection;
  return 'ProgramConnection(fromNodeId: ${_this.fromNodeId}, toNodeId: ${_this.toNodeId}, fromPort: ${_this.fromPort}, toPort: ${_this.toPort}, passAs: ${_this.passAs}, passFromKey: ${_this.passFromKey})';
}


}

/// @nodoc
abstract mixin class $ProgramConnectionCopyWith<$Res>  {
  factory $ProgramConnectionCopyWith(ProgramConnection value, $Res Function(ProgramConnection) _then) = _$ProgramConnectionCopyWithImpl;
@useResult
$Res call({
 String fromNodeId, String toNodeId, String? fromPort, String? toPort, String? passAs, String? passFromKey
});




}
/// @nodoc
class _$ProgramConnectionCopyWithImpl<$Res>
    implements $ProgramConnectionCopyWith<$Res> {
  _$ProgramConnectionCopyWithImpl(this._self, this._then);

  final ProgramConnection _self;
  final $Res Function(ProgramConnection) _then;

/// Create a copy of ProgramConnection
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? fromNodeId = null,Object? toNodeId = null,Object? fromPort = freezed,Object? toPort = freezed,Object? passAs = freezed,Object? passFromKey = freezed,}) {
  return _then(ProgramConnection(
fromNodeId: null == fromNodeId ? _self.fromNodeId : fromNodeId // ignore: cast_nullable_to_non_nullable
as String,toNodeId: null == toNodeId ? _self.toNodeId : toNodeId // ignore: cast_nullable_to_non_nullable
as String,fromPort: freezed == fromPort ? _self.fromPort : fromPort // ignore: cast_nullable_to_non_nullable
as String?,toPort: freezed == toPort ? _self.toPort : toPort // ignore: cast_nullable_to_non_nullable
as String?,passAs: freezed == passAs ? _self.passAs : passAs // ignore: cast_nullable_to_non_nullable
as String?,passFromKey: freezed == passFromKey ? _self.passFromKey : passFromKey // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [ProgramConnection].
extension ProgramConnectionPatterns on ProgramConnection {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ProgramConnection value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ProgramConnection() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ProgramConnection value)  $default,){
final _that = this;
switch (_that) {
case _ProgramConnection():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ProgramConnection value)?  $default,){
final _that = this;
switch (_that) {
case _ProgramConnection() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String fromNodeId,  String toNodeId,  String? fromPort,  String? toPort,  String? passAs,  String? passFromKey)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ProgramConnection() when $default != null:
return $default(_that.fromNodeId,_that.toNodeId,_that.fromPort,_that.toPort,_that.passAs,_that.passFromKey);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String fromNodeId,  String toNodeId,  String? fromPort,  String? toPort,  String? passAs,  String? passFromKey)  $default,) {final _that = this;
switch (_that) {
case _ProgramConnection():
return $default(_that.fromNodeId,_that.toNodeId,_that.fromPort,_that.toPort,_that.passAs,_that.passFromKey);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String fromNodeId,  String toNodeId,  String? fromPort,  String? toPort,  String? passAs,  String? passFromKey)?  $default,) {final _that = this;
switch (_that) {
case _ProgramConnection() when $default != null:
return $default(_that.fromNodeId,_that.toNodeId,_that.fromPort,_that.toPort,_that.passAs,_that.passFromKey);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ProgramConnection implements ProgramConnection {
  const _ProgramConnection({required this.fromNodeId, required this.toNodeId, this.fromPort, this.toPort, this.passAs, this.passFromKey});
  factory _ProgramConnection.fromJson(Map<String, dynamic> json) => _$ProgramConnectionFromJson(json);

@override final  String fromNodeId;
@override final  String toNodeId;
@override final  String? fromPort;
@override final  String? toPort;
@override final  String? passAs;
@override final  String? passFromKey;

/// Create a copy of ProgramConnection
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ProgramConnectionCopyWith<_ProgramConnection> get copyWith => __$ProgramConnectionCopyWithImpl<_ProgramConnection>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ProgramConnectionToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ProgramConnection&&(identical(other.fromNodeId, fromNodeId) || other.fromNodeId == fromNodeId)&&(identical(other.toNodeId, toNodeId) || other.toNodeId == toNodeId)&&(identical(other.fromPort, fromPort) || other.fromPort == fromPort)&&(identical(other.toPort, toPort) || other.toPort == toPort)&&(identical(other.passAs, passAs) || other.passAs == passAs)&&(identical(other.passFromKey, passFromKey) || other.passFromKey == passFromKey));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,fromNodeId,toNodeId,fromPort,toPort,passAs,passFromKey);
}

@override
String toString() {
    return 'ProgramConnection(fromNodeId: $fromNodeId, toNodeId: $toNodeId, fromPort: $fromPort, toPort: $toPort, passAs: $passAs, passFromKey: $passFromKey)';
}


}

/// @nodoc
abstract mixin class _$ProgramConnectionCopyWith<$Res> implements $ProgramConnectionCopyWith<$Res> {
  factory _$ProgramConnectionCopyWith(_ProgramConnection value, $Res Function(_ProgramConnection) _then) = __$ProgramConnectionCopyWithImpl;
@override @useResult
$Res call({
 String fromNodeId, String toNodeId, String? fromPort, String? toPort, String? passAs, String? passFromKey
});




}
/// @nodoc
class __$ProgramConnectionCopyWithImpl<$Res>
    implements _$ProgramConnectionCopyWith<$Res> {
  __$ProgramConnectionCopyWithImpl(this._self, this._then);

  final _ProgramConnection _self;
  final $Res Function(_ProgramConnection) _then;

/// Create a copy of ProgramConnection
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? fromNodeId = null,Object? toNodeId = null,Object? fromPort = freezed,Object? toPort = freezed,Object? passAs = freezed,Object? passFromKey = freezed,}) {
  return _then(_ProgramConnection(
fromNodeId: null == fromNodeId ? _self.fromNodeId : fromNodeId // ignore: cast_nullable_to_non_nullable
as String,toNodeId: null == toNodeId ? _self.toNodeId : toNodeId // ignore: cast_nullable_to_non_nullable
as String,fromPort: freezed == fromPort ? _self.fromPort : fromPort // ignore: cast_nullable_to_non_nullable
as String?,toPort: freezed == toPort ? _self.toPort : toPort // ignore: cast_nullable_to_non_nullable
as String?,passAs: freezed == passAs ? _self.passAs : passAs // ignore: cast_nullable_to_non_nullable
as String?,passFromKey: freezed == passFromKey ? _self.passFromKey : passFromKey // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$Program {

 String get id; String get name; String get description; String get icon; ArgbColor get color; bool get favorite; bool get active; String? get voiceCommand;@Deprecated('Use flnodesProject instead') List<ProgramNode> get nodes;@Deprecated('Use flnodesProject instead') List<ProgramConnection> get connections; Map<String, dynamic> get flnodesProject; String get version; DateTime? get createdAt; DateTime? get updatedAt; double get zoom; OffsetJson get viewportOffset; List<String> get tags;/// ID of the original store program this was forked from (installed from).
/// Null for creator-owned programs.
 String? get forkedFromId;/// The version string of the original at install time.
/// Used to detect when a newer version is available from the creator.
 String? get forkedFromVersion;/// Set by server cascade when the creator unpublishes or deletes.
/// When true the card is shown greyed-out with an "Unavailable" overlay.
 bool get parentUnpublished;/// User preference: backend applies fork updates on new store publishes when
/// true. Mobile does not poll; refresh via FCM + `GET /api/programs/`.
 bool get autoUpdate;/// Whether this program is currently published to the Store.
/// Kept in sync from the top-level API `published` document attribute.
 bool get published;/// Moderation state: draft, pending, approved, rejected, etc.
 String get publishStatus;/// Moderator or system remark when [publishStatus] is rejected.
 String? get publishRemark;/// From list/detail API (`isLiked`, `userHasLiked`, etc.) — no per-card fetch.
 bool get isLiked;/// From list/detail API.
 int get likeCount;/// Original creator display name (top-level API field).
 String get authorName;/// Creator avatar URL when genesis is complete.
 String get authorAvatar;/// Stable creator avatar id for [NoaAvatar] cache.
 String? get authorAvatarId;/// Stable creator avatar version for [NoaAvatar] cache.
 int? get authorAvatarVersion;/// The card picture's own cache key from the server
/// (`<avatarId>@<version>:happy_bust`): [authorAvatar] is the happy-bust
/// pose, which must not share the map's full-body `avatarId@version`.
 String? get authorAvatarCacheKey;/// Creator genesis state string (e.g. `not_started`, `hatched`).
 String get authorGenesisState;/// Creator genesis onboarding step for embryo fallback artwork.
 int get authorGenesisOnboardingStep;/// Whether the creator finished genesis onboarding.
 bool get authorIsGenesisCompleted;/// Name of the original store app when this is a fork/remix.
 String get forkedFromName;/// Server-managed list of JSON-encoded version snapshots.
/// Each entry: { tag, changelog, flnodesProject, publishedAt }.
/// Read-only on the client — written only by the backend.
 List<String> get versionHistory;
/// Create a copy of Program
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProgramCopyWith<Program> get copyWith => _$ProgramCopyWithImpl<Program>(this as Program, _$identity);

  /// Serializes this Program to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Program;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Program&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.icon, _this.icon) || other.icon == _this.icon)&&(identical(other.color, _this.color) || other.color == _this.color)&&(identical(other.favorite, _this.favorite) || other.favorite == _this.favorite)&&(identical(other.active, _this.active) || other.active == _this.active)&&(identical(other.voiceCommand, _this.voiceCommand) || other.voiceCommand == _this.voiceCommand)&&const DeepCollectionEquality().equals(other.nodes, _this.nodes)&&const DeepCollectionEquality().equals(other.connections, _this.connections)&&const DeepCollectionEquality().equals(other.flnodesProject, _this.flnodesProject)&&(identical(other.version, _this.version) || other.version == _this.version)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt)&&(identical(other.zoom, _this.zoom) || other.zoom == _this.zoom)&&(identical(other.viewportOffset, _this.viewportOffset) || other.viewportOffset == _this.viewportOffset)&&const DeepCollectionEquality().equals(other.tags, _this.tags)&&(identical(other.forkedFromId, _this.forkedFromId) || other.forkedFromId == _this.forkedFromId)&&(identical(other.forkedFromVersion, _this.forkedFromVersion) || other.forkedFromVersion == _this.forkedFromVersion)&&(identical(other.parentUnpublished, _this.parentUnpublished) || other.parentUnpublished == _this.parentUnpublished)&&(identical(other.autoUpdate, _this.autoUpdate) || other.autoUpdate == _this.autoUpdate)&&(identical(other.published, _this.published) || other.published == _this.published)&&(identical(other.publishStatus, _this.publishStatus) || other.publishStatus == _this.publishStatus)&&(identical(other.publishRemark, _this.publishRemark) || other.publishRemark == _this.publishRemark)&&(identical(other.isLiked, _this.isLiked) || other.isLiked == _this.isLiked)&&(identical(other.likeCount, _this.likeCount) || other.likeCount == _this.likeCount)&&(identical(other.authorName, _this.authorName) || other.authorName == _this.authorName)&&(identical(other.authorAvatar, _this.authorAvatar) || other.authorAvatar == _this.authorAvatar)&&(identical(other.authorAvatarId, _this.authorAvatarId) || other.authorAvatarId == _this.authorAvatarId)&&(identical(other.authorAvatarVersion, _this.authorAvatarVersion) || other.authorAvatarVersion == _this.authorAvatarVersion)&&(identical(other.authorAvatarCacheKey, _this.authorAvatarCacheKey) || other.authorAvatarCacheKey == _this.authorAvatarCacheKey)&&(identical(other.authorGenesisState, _this.authorGenesisState) || other.authorGenesisState == _this.authorGenesisState)&&(identical(other.authorGenesisOnboardingStep, _this.authorGenesisOnboardingStep) || other.authorGenesisOnboardingStep == _this.authorGenesisOnboardingStep)&&(identical(other.authorIsGenesisCompleted, _this.authorIsGenesisCompleted) || other.authorIsGenesisCompleted == _this.authorIsGenesisCompleted)&&(identical(other.forkedFromName, _this.forkedFromName) || other.forkedFromName == _this.forkedFromName)&&const DeepCollectionEquality().equals(other.versionHistory, _this.versionHistory));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Program;
  return Object.hashAll([runtimeType,_this.id,_this.name,_this.description,_this.icon,_this.color,_this.favorite,_this.active,_this.voiceCommand,const DeepCollectionEquality().hash(_this.nodes),const DeepCollectionEquality().hash(_this.connections),const DeepCollectionEquality().hash(_this.flnodesProject),_this.version,_this.createdAt,_this.updatedAt,_this.zoom,_this.viewportOffset,const DeepCollectionEquality().hash(_this.tags),_this.forkedFromId,_this.forkedFromVersion,_this.parentUnpublished,_this.autoUpdate,_this.published,_this.publishStatus,_this.publishRemark,_this.isLiked,_this.likeCount,_this.authorName,_this.authorAvatar,_this.authorAvatarId,_this.authorAvatarVersion,_this.authorAvatarCacheKey,_this.authorGenesisState,_this.authorGenesisOnboardingStep,_this.authorIsGenesisCompleted,_this.forkedFromName,const DeepCollectionEquality().hash(_this.versionHistory)]);
}

@override
String toString() {
  final _this = this as Program;
  return 'Program(id: ${_this.id}, name: ${_this.name}, description: ${_this.description}, icon: ${_this.icon}, color: ${_this.color}, favorite: ${_this.favorite}, active: ${_this.active}, voiceCommand: ${_this.voiceCommand}, nodes: ${_this.nodes}, connections: ${_this.connections}, flnodesProject: ${_this.flnodesProject}, version: ${_this.version}, createdAt: ${_this.createdAt}, updatedAt: ${_this.updatedAt}, zoom: ${_this.zoom}, viewportOffset: ${_this.viewportOffset}, tags: ${_this.tags}, forkedFromId: ${_this.forkedFromId}, forkedFromVersion: ${_this.forkedFromVersion}, parentUnpublished: ${_this.parentUnpublished}, autoUpdate: ${_this.autoUpdate}, published: ${_this.published}, publishStatus: ${_this.publishStatus}, publishRemark: ${_this.publishRemark}, isLiked: ${_this.isLiked}, likeCount: ${_this.likeCount}, authorName: ${_this.authorName}, authorAvatar: ${_this.authorAvatar}, authorAvatarId: ${_this.authorAvatarId}, authorAvatarVersion: ${_this.authorAvatarVersion}, authorAvatarCacheKey: ${_this.authorAvatarCacheKey}, authorGenesisState: ${_this.authorGenesisState}, authorGenesisOnboardingStep: ${_this.authorGenesisOnboardingStep}, authorIsGenesisCompleted: ${_this.authorIsGenesisCompleted}, forkedFromName: ${_this.forkedFromName}, versionHistory: ${_this.versionHistory})';
}


}

/// @nodoc
abstract mixin class $ProgramCopyWith<$Res>  {
  factory $ProgramCopyWith(Program value, $Res Function(Program) _then) = _$ProgramCopyWithImpl;
@useResult
$Res call({
 String id, String name, String description, String icon, ArgbColor color, bool favorite, bool active, String? voiceCommand,@Deprecated('Use flnodesProject instead') List<ProgramNode> nodes,@Deprecated('Use flnodesProject instead') List<ProgramConnection> connections, Map<String, dynamic> flnodesProject, String version, DateTime? createdAt, DateTime? updatedAt, double zoom, OffsetJson viewportOffset, List<String> tags, String? forkedFromId, String? forkedFromVersion, bool parentUnpublished, bool autoUpdate, bool published, String publishStatus, String? publishRemark, bool isLiked, int likeCount, String authorName, String authorAvatar, String? authorAvatarId, int? authorAvatarVersion, String? authorAvatarCacheKey, String authorGenesisState, int authorGenesisOnboardingStep, bool authorIsGenesisCompleted, String forkedFromName, List<String> versionHistory
});


$OffsetJsonCopyWith<$Res> get viewportOffset;

}
/// @nodoc
class _$ProgramCopyWithImpl<$Res>
    implements $ProgramCopyWith<$Res> {
  _$ProgramCopyWithImpl(this._self, this._then);

  final Program _self;
  final $Res Function(Program) _then;

/// Create a copy of Program
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? description = null,Object? icon = null,Object? color = null,Object? favorite = null,Object? active = null,Object? voiceCommand = freezed,Object? nodes = null,Object? connections = null,Object? flnodesProject = null,Object? version = null,Object? createdAt = freezed,Object? updatedAt = freezed,Object? zoom = null,Object? viewportOffset = null,Object? tags = null,Object? forkedFromId = freezed,Object? forkedFromVersion = freezed,Object? parentUnpublished = null,Object? autoUpdate = null,Object? published = null,Object? publishStatus = null,Object? publishRemark = freezed,Object? isLiked = null,Object? likeCount = null,Object? authorName = null,Object? authorAvatar = null,Object? authorAvatarId = freezed,Object? authorAvatarVersion = freezed,Object? authorAvatarCacheKey = freezed,Object? authorGenesisState = null,Object? authorGenesisOnboardingStep = null,Object? authorIsGenesisCompleted = null,Object? forkedFromName = null,Object? versionHistory = null,}) {
  return _then(Program(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,icon: null == icon ? _self.icon : icon // ignore: cast_nullable_to_non_nullable
as String,color: null == color ? _self.color : color // ignore: cast_nullable_to_non_nullable
as ArgbColor,favorite: null == favorite ? _self.favorite : favorite // ignore: cast_nullable_to_non_nullable
as bool,active: null == active ? _self.active : active // ignore: cast_nullable_to_non_nullable
as bool,voiceCommand: freezed == voiceCommand ? _self.voiceCommand : voiceCommand // ignore: cast_nullable_to_non_nullable
as String?,nodes: null == nodes ? _self.nodes : nodes // ignore: cast_nullable_to_non_nullable
as List<ProgramNode>,connections: null == connections ? _self.connections : connections // ignore: cast_nullable_to_non_nullable
as List<ProgramConnection>,flnodesProject: null == flnodesProject ? _self.flnodesProject : flnodesProject // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,zoom: null == zoom ? _self.zoom : zoom // ignore: cast_nullable_to_non_nullable
as double,viewportOffset: null == viewportOffset ? _self.viewportOffset : viewportOffset // ignore: cast_nullable_to_non_nullable
as OffsetJson,tags: null == tags ? _self.tags : tags // ignore: cast_nullable_to_non_nullable
as List<String>,forkedFromId: freezed == forkedFromId ? _self.forkedFromId : forkedFromId // ignore: cast_nullable_to_non_nullable
as String?,forkedFromVersion: freezed == forkedFromVersion ? _self.forkedFromVersion : forkedFromVersion // ignore: cast_nullable_to_non_nullable
as String?,parentUnpublished: null == parentUnpublished ? _self.parentUnpublished : parentUnpublished // ignore: cast_nullable_to_non_nullable
as bool,autoUpdate: null == autoUpdate ? _self.autoUpdate : autoUpdate // ignore: cast_nullable_to_non_nullable
as bool,published: null == published ? _self.published : published // ignore: cast_nullable_to_non_nullable
as bool,publishStatus: null == publishStatus ? _self.publishStatus : publishStatus // ignore: cast_nullable_to_non_nullable
as String,publishRemark: freezed == publishRemark ? _self.publishRemark : publishRemark // ignore: cast_nullable_to_non_nullable
as String?,isLiked: null == isLiked ? _self.isLiked : isLiked // ignore: cast_nullable_to_non_nullable
as bool,likeCount: null == likeCount ? _self.likeCount : likeCount // ignore: cast_nullable_to_non_nullable
as int,authorName: null == authorName ? _self.authorName : authorName // ignore: cast_nullable_to_non_nullable
as String,authorAvatar: null == authorAvatar ? _self.authorAvatar : authorAvatar // ignore: cast_nullable_to_non_nullable
as String,authorAvatarId: freezed == authorAvatarId ? _self.authorAvatarId : authorAvatarId // ignore: cast_nullable_to_non_nullable
as String?,authorAvatarVersion: freezed == authorAvatarVersion ? _self.authorAvatarVersion : authorAvatarVersion // ignore: cast_nullable_to_non_nullable
as int?,authorAvatarCacheKey: freezed == authorAvatarCacheKey ? _self.authorAvatarCacheKey : authorAvatarCacheKey // ignore: cast_nullable_to_non_nullable
as String?,authorGenesisState: null == authorGenesisState ? _self.authorGenesisState : authorGenesisState // ignore: cast_nullable_to_non_nullable
as String,authorGenesisOnboardingStep: null == authorGenesisOnboardingStep ? _self.authorGenesisOnboardingStep : authorGenesisOnboardingStep // ignore: cast_nullable_to_non_nullable
as int,authorIsGenesisCompleted: null == authorIsGenesisCompleted ? _self.authorIsGenesisCompleted : authorIsGenesisCompleted // ignore: cast_nullable_to_non_nullable
as bool,forkedFromName: null == forkedFromName ? _self.forkedFromName : forkedFromName // ignore: cast_nullable_to_non_nullable
as String,versionHistory: null == versionHistory ? _self.versionHistory : versionHistory // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}
/// Create a copy of Program
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$OffsetJsonCopyWith<$Res> get viewportOffset {
  
  return $OffsetJsonCopyWith<$Res>(_self.viewportOffset, (value) {
    return _then(_self.copyWith(viewportOffset: value));
  });
}
}


/// Adds pattern-matching-related methods to [Program].
extension ProgramPatterns on Program {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Program value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Program() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Program value)  $default,){
final _that = this;
switch (_that) {
case _Program():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Program value)?  $default,){
final _that = this;
switch (_that) {
case _Program() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String name,  String description,  String icon,  ArgbColor color,  bool favorite,  bool active,  String? voiceCommand, @Deprecated('Use flnodesProject instead')  List<ProgramNode> nodes, @Deprecated('Use flnodesProject instead')  List<ProgramConnection> connections,  Map<String, dynamic> flnodesProject,  String version,  DateTime? createdAt,  DateTime? updatedAt,  double zoom,  OffsetJson viewportOffset,  List<String> tags,  String? forkedFromId,  String? forkedFromVersion,  bool parentUnpublished,  bool autoUpdate,  bool published,  String publishStatus,  String? publishRemark,  bool isLiked,  int likeCount,  String authorName,  String authorAvatar,  String? authorAvatarId,  int? authorAvatarVersion,  String? authorAvatarCacheKey,  String authorGenesisState,  int authorGenesisOnboardingStep,  bool authorIsGenesisCompleted,  String forkedFromName,  List<String> versionHistory)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Program() when $default != null:
return $default(_that.id,_that.name,_that.description,_that.icon,_that.color,_that.favorite,_that.active,_that.voiceCommand,_that.nodes,_that.connections,_that.flnodesProject,_that.version,_that.createdAt,_that.updatedAt,_that.zoom,_that.viewportOffset,_that.tags,_that.forkedFromId,_that.forkedFromVersion,_that.parentUnpublished,_that.autoUpdate,_that.published,_that.publishStatus,_that.publishRemark,_that.isLiked,_that.likeCount,_that.authorName,_that.authorAvatar,_that.authorAvatarId,_that.authorAvatarVersion,_that.authorAvatarCacheKey,_that.authorGenesisState,_that.authorGenesisOnboardingStep,_that.authorIsGenesisCompleted,_that.forkedFromName,_that.versionHistory);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String name,  String description,  String icon,  ArgbColor color,  bool favorite,  bool active,  String? voiceCommand, @Deprecated('Use flnodesProject instead')  List<ProgramNode> nodes, @Deprecated('Use flnodesProject instead')  List<ProgramConnection> connections,  Map<String, dynamic> flnodesProject,  String version,  DateTime? createdAt,  DateTime? updatedAt,  double zoom,  OffsetJson viewportOffset,  List<String> tags,  String? forkedFromId,  String? forkedFromVersion,  bool parentUnpublished,  bool autoUpdate,  bool published,  String publishStatus,  String? publishRemark,  bool isLiked,  int likeCount,  String authorName,  String authorAvatar,  String? authorAvatarId,  int? authorAvatarVersion,  String? authorAvatarCacheKey,  String authorGenesisState,  int authorGenesisOnboardingStep,  bool authorIsGenesisCompleted,  String forkedFromName,  List<String> versionHistory)  $default,) {final _that = this;
switch (_that) {
case _Program():
return $default(_that.id,_that.name,_that.description,_that.icon,_that.color,_that.favorite,_that.active,_that.voiceCommand,_that.nodes,_that.connections,_that.flnodesProject,_that.version,_that.createdAt,_that.updatedAt,_that.zoom,_that.viewportOffset,_that.tags,_that.forkedFromId,_that.forkedFromVersion,_that.parentUnpublished,_that.autoUpdate,_that.published,_that.publishStatus,_that.publishRemark,_that.isLiked,_that.likeCount,_that.authorName,_that.authorAvatar,_that.authorAvatarId,_that.authorAvatarVersion,_that.authorAvatarCacheKey,_that.authorGenesisState,_that.authorGenesisOnboardingStep,_that.authorIsGenesisCompleted,_that.forkedFromName,_that.versionHistory);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String name,  String description,  String icon,  ArgbColor color,  bool favorite,  bool active,  String? voiceCommand, @Deprecated('Use flnodesProject instead')  List<ProgramNode> nodes, @Deprecated('Use flnodesProject instead')  List<ProgramConnection> connections,  Map<String, dynamic> flnodesProject,  String version,  DateTime? createdAt,  DateTime? updatedAt,  double zoom,  OffsetJson viewportOffset,  List<String> tags,  String? forkedFromId,  String? forkedFromVersion,  bool parentUnpublished,  bool autoUpdate,  bool published,  String publishStatus,  String? publishRemark,  bool isLiked,  int likeCount,  String authorName,  String authorAvatar,  String? authorAvatarId,  int? authorAvatarVersion,  String? authorAvatarCacheKey,  String authorGenesisState,  int authorGenesisOnboardingStep,  bool authorIsGenesisCompleted,  String forkedFromName,  List<String> versionHistory)?  $default,) {final _that = this;
switch (_that) {
case _Program() when $default != null:
return $default(_that.id,_that.name,_that.description,_that.icon,_that.color,_that.favorite,_that.active,_that.voiceCommand,_that.nodes,_that.connections,_that.flnodesProject,_that.version,_that.createdAt,_that.updatedAt,_that.zoom,_that.viewportOffset,_that.tags,_that.forkedFromId,_that.forkedFromVersion,_that.parentUnpublished,_that.autoUpdate,_that.published,_that.publishStatus,_that.publishRemark,_that.isLiked,_that.likeCount,_that.authorName,_that.authorAvatar,_that.authorAvatarId,_that.authorAvatarVersion,_that.authorAvatarCacheKey,_that.authorGenesisState,_that.authorGenesisOnboardingStep,_that.authorIsGenesisCompleted,_that.forkedFromName,_that.versionHistory);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Program implements Program {
  const _Program({required this.id, required this.name, this.description = '', this.icon = '✨', this.color = 0xFF4eaef9, this.favorite = false, this.active = true, this.voiceCommand, @Deprecated('Use flnodesProject instead')  List<ProgramNode> nodes = const <ProgramNode>[], @Deprecated('Use flnodesProject instead')  List<ProgramConnection> connections = const <ProgramConnection>[],  Map<String, dynamic> flnodesProject = const <String, dynamic>{}, this.version = '1.0.0', this.createdAt, this.updatedAt, this.zoom = 1.0, this.viewportOffset = const OffsetJson(0, 0),  List<String> tags = const <String>[], this.forkedFromId, this.forkedFromVersion, this.parentUnpublished = false, this.autoUpdate = false, this.published = false, this.publishStatus = '', this.publishRemark, this.isLiked = false, this.likeCount = 0, this.authorName = '', this.authorAvatar = '', this.authorAvatarId, this.authorAvatarVersion, this.authorAvatarCacheKey, this.authorGenesisState = '', this.authorGenesisOnboardingStep = 0, this.authorIsGenesisCompleted = false, this.forkedFromName = '',  List<String> versionHistory = const <String>[]}): _nodes = nodes,_connections = connections,_flnodesProject = flnodesProject,_tags = tags,_versionHistory = versionHistory;
  factory _Program.fromJson(Map<String, dynamic> json) => _$ProgramFromJson(json);

@override final  String id;
@override final  String name;
@override@JsonKey() final  String description;
@override@JsonKey() final  String icon;
@override@JsonKey() final  ArgbColor color;
@override@JsonKey() final  bool favorite;
@override@JsonKey() final  bool active;
@override final  String? voiceCommand;
 final  List<ProgramNode> _nodes;
@override@JsonKey()@Deprecated('Use flnodesProject instead') List<ProgramNode> get nodes {
  if (_nodes is EqualUnmodifiableListView) return _nodes;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_nodes);
}

 final  List<ProgramConnection> _connections;
@override@JsonKey()@Deprecated('Use flnodesProject instead') List<ProgramConnection> get connections {
  if (_connections is EqualUnmodifiableListView) return _connections;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_connections);
}

 final  Map<String, dynamic> _flnodesProject;
@override@JsonKey() Map<String, dynamic> get flnodesProject {
  if (_flnodesProject is EqualUnmodifiableMapView) return _flnodesProject;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_flnodesProject);
}

@override@JsonKey() final  String version;
@override final  DateTime? createdAt;
@override final  DateTime? updatedAt;
@override@JsonKey() final  double zoom;
@override@JsonKey() final  OffsetJson viewportOffset;
 final  List<String> _tags;
@override@JsonKey() List<String> get tags {
  if (_tags is EqualUnmodifiableListView) return _tags;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_tags);
}

/// ID of the original store program this was forked from (installed from).
/// Null for creator-owned programs.
@override final  String? forkedFromId;
/// The version string of the original at install time.
/// Used to detect when a newer version is available from the creator.
@override final  String? forkedFromVersion;
/// Set by server cascade when the creator unpublishes or deletes.
/// When true the card is shown greyed-out with an "Unavailable" overlay.
@override@JsonKey() final  bool parentUnpublished;
/// User preference: backend applies fork updates on new store publishes when
/// true. Mobile does not poll; refresh via FCM + `GET /api/programs/`.
@override@JsonKey() final  bool autoUpdate;
/// Whether this program is currently published to the Store.
/// Kept in sync from the top-level API `published` document attribute.
@override@JsonKey() final  bool published;
/// Moderation state: draft, pending, approved, rejected, etc.
@override@JsonKey() final  String publishStatus;
/// Moderator or system remark when [publishStatus] is rejected.
@override final  String? publishRemark;
/// From list/detail API (`isLiked`, `userHasLiked`, etc.) — no per-card fetch.
@override@JsonKey() final  bool isLiked;
/// From list/detail API.
@override@JsonKey() final  int likeCount;
/// Original creator display name (top-level API field).
@override@JsonKey() final  String authorName;
/// Creator avatar URL when genesis is complete.
@override@JsonKey() final  String authorAvatar;
/// Stable creator avatar id for [NoaAvatar] cache.
@override final  String? authorAvatarId;
/// Stable creator avatar version for [NoaAvatar] cache.
@override final  int? authorAvatarVersion;
/// The card picture's own cache key from the server
/// (`<avatarId>@<version>:happy_bust`): [authorAvatar] is the happy-bust
/// pose, which must not share the map's full-body `avatarId@version`.
@override final  String? authorAvatarCacheKey;
/// Creator genesis state string (e.g. `not_started`, `hatched`).
@override@JsonKey() final  String authorGenesisState;
/// Creator genesis onboarding step for embryo fallback artwork.
@override@JsonKey() final  int authorGenesisOnboardingStep;
/// Whether the creator finished genesis onboarding.
@override@JsonKey() final  bool authorIsGenesisCompleted;
/// Name of the original store app when this is a fork/remix.
@override@JsonKey() final  String forkedFromName;
/// Server-managed list of JSON-encoded version snapshots.
/// Each entry: { tag, changelog, flnodesProject, publishedAt }.
/// Read-only on the client — written only by the backend.
 final  List<String> _versionHistory;
/// Server-managed list of JSON-encoded version snapshots.
/// Each entry: { tag, changelog, flnodesProject, publishedAt }.
/// Read-only on the client — written only by the backend.
@override@JsonKey() List<String> get versionHistory {
  if (_versionHistory is EqualUnmodifiableListView) return _versionHistory;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_versionHistory);
}


/// Create a copy of Program
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ProgramCopyWith<_Program> get copyWith => __$ProgramCopyWithImpl<_Program>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ProgramToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Program&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.description, description) || other.description == description)&&(identical(other.icon, icon) || other.icon == icon)&&(identical(other.color, color) || other.color == color)&&(identical(other.favorite, favorite) || other.favorite == favorite)&&(identical(other.active, active) || other.active == active)&&(identical(other.voiceCommand, voiceCommand) || other.voiceCommand == voiceCommand)&&const DeepCollectionEquality().equals(other.nodes, _nodes)&&const DeepCollectionEquality().equals(other.connections, _connections)&&const DeepCollectionEquality().equals(other.flnodesProject, _flnodesProject)&&(identical(other.version, version) || other.version == version)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt)&&(identical(other.zoom, zoom) || other.zoom == zoom)&&(identical(other.viewportOffset, viewportOffset) || other.viewportOffset == viewportOffset)&&const DeepCollectionEquality().equals(other.tags, _tags)&&(identical(other.forkedFromId, forkedFromId) || other.forkedFromId == forkedFromId)&&(identical(other.forkedFromVersion, forkedFromVersion) || other.forkedFromVersion == forkedFromVersion)&&(identical(other.parentUnpublished, parentUnpublished) || other.parentUnpublished == parentUnpublished)&&(identical(other.autoUpdate, autoUpdate) || other.autoUpdate == autoUpdate)&&(identical(other.published, published) || other.published == published)&&(identical(other.publishStatus, publishStatus) || other.publishStatus == publishStatus)&&(identical(other.publishRemark, publishRemark) || other.publishRemark == publishRemark)&&(identical(other.isLiked, isLiked) || other.isLiked == isLiked)&&(identical(other.likeCount, likeCount) || other.likeCount == likeCount)&&(identical(other.authorName, authorName) || other.authorName == authorName)&&(identical(other.authorAvatar, authorAvatar) || other.authorAvatar == authorAvatar)&&(identical(other.authorAvatarId, authorAvatarId) || other.authorAvatarId == authorAvatarId)&&(identical(other.authorAvatarVersion, authorAvatarVersion) || other.authorAvatarVersion == authorAvatarVersion)&&(identical(other.authorAvatarCacheKey, authorAvatarCacheKey) || other.authorAvatarCacheKey == authorAvatarCacheKey)&&(identical(other.authorGenesisState, authorGenesisState) || other.authorGenesisState == authorGenesisState)&&(identical(other.authorGenesisOnboardingStep, authorGenesisOnboardingStep) || other.authorGenesisOnboardingStep == authorGenesisOnboardingStep)&&(identical(other.authorIsGenesisCompleted, authorIsGenesisCompleted) || other.authorIsGenesisCompleted == authorIsGenesisCompleted)&&(identical(other.forkedFromName, forkedFromName) || other.forkedFromName == forkedFromName)&&const DeepCollectionEquality().equals(other.versionHistory, _versionHistory));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hashAll([runtimeType,id,name,description,icon,color,favorite,active,voiceCommand,const DeepCollectionEquality().hash(_nodes),const DeepCollectionEquality().hash(_connections),const DeepCollectionEquality().hash(_flnodesProject),version,createdAt,updatedAt,zoom,viewportOffset,const DeepCollectionEquality().hash(_tags),forkedFromId,forkedFromVersion,parentUnpublished,autoUpdate,published,publishStatus,publishRemark,isLiked,likeCount,authorName,authorAvatar,authorAvatarId,authorAvatarVersion,authorAvatarCacheKey,authorGenesisState,authorGenesisOnboardingStep,authorIsGenesisCompleted,forkedFromName,const DeepCollectionEquality().hash(_versionHistory)]);
}

@override
String toString() {
    return 'Program(id: $id, name: $name, description: $description, icon: $icon, color: $color, favorite: $favorite, active: $active, voiceCommand: $voiceCommand, nodes: $nodes, connections: $connections, flnodesProject: $flnodesProject, version: $version, createdAt: $createdAt, updatedAt: $updatedAt, zoom: $zoom, viewportOffset: $viewportOffset, tags: $tags, forkedFromId: $forkedFromId, forkedFromVersion: $forkedFromVersion, parentUnpublished: $parentUnpublished, autoUpdate: $autoUpdate, published: $published, publishStatus: $publishStatus, publishRemark: $publishRemark, isLiked: $isLiked, likeCount: $likeCount, authorName: $authorName, authorAvatar: $authorAvatar, authorAvatarId: $authorAvatarId, authorAvatarVersion: $authorAvatarVersion, authorAvatarCacheKey: $authorAvatarCacheKey, authorGenesisState: $authorGenesisState, authorGenesisOnboardingStep: $authorGenesisOnboardingStep, authorIsGenesisCompleted: $authorIsGenesisCompleted, forkedFromName: $forkedFromName, versionHistory: $versionHistory)';
}


}

/// @nodoc
abstract mixin class _$ProgramCopyWith<$Res> implements $ProgramCopyWith<$Res> {
  factory _$ProgramCopyWith(_Program value, $Res Function(_Program) _then) = __$ProgramCopyWithImpl;
@override @useResult
$Res call({
 String id, String name, String description, String icon, ArgbColor color, bool favorite, bool active, String? voiceCommand,@Deprecated('Use flnodesProject instead') List<ProgramNode> nodes,@Deprecated('Use flnodesProject instead') List<ProgramConnection> connections, Map<String, dynamic> flnodesProject, String version, DateTime? createdAt, DateTime? updatedAt, double zoom, OffsetJson viewportOffset, List<String> tags, String? forkedFromId, String? forkedFromVersion, bool parentUnpublished, bool autoUpdate, bool published, String publishStatus, String? publishRemark, bool isLiked, int likeCount, String authorName, String authorAvatar, String? authorAvatarId, int? authorAvatarVersion, String? authorAvatarCacheKey, String authorGenesisState, int authorGenesisOnboardingStep, bool authorIsGenesisCompleted, String forkedFromName, List<String> versionHistory
});


@override $OffsetJsonCopyWith<$Res> get viewportOffset;

}
/// @nodoc
class __$ProgramCopyWithImpl<$Res>
    implements _$ProgramCopyWith<$Res> {
  __$ProgramCopyWithImpl(this._self, this._then);

  final _Program _self;
  final $Res Function(_Program) _then;

/// Create a copy of Program
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? description = null,Object? icon = null,Object? color = null,Object? favorite = null,Object? active = null,Object? voiceCommand = freezed,Object? nodes = null,Object? connections = null,Object? flnodesProject = null,Object? version = null,Object? createdAt = freezed,Object? updatedAt = freezed,Object? zoom = null,Object? viewportOffset = null,Object? tags = null,Object? forkedFromId = freezed,Object? forkedFromVersion = freezed,Object? parentUnpublished = null,Object? autoUpdate = null,Object? published = null,Object? publishStatus = null,Object? publishRemark = freezed,Object? isLiked = null,Object? likeCount = null,Object? authorName = null,Object? authorAvatar = null,Object? authorAvatarId = freezed,Object? authorAvatarVersion = freezed,Object? authorAvatarCacheKey = freezed,Object? authorGenesisState = null,Object? authorGenesisOnboardingStep = null,Object? authorIsGenesisCompleted = null,Object? forkedFromName = null,Object? versionHistory = null,}) {
  return _then(_Program(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,icon: null == icon ? _self.icon : icon // ignore: cast_nullable_to_non_nullable
as String,color: null == color ? _self.color : color // ignore: cast_nullable_to_non_nullable
as ArgbColor,favorite: null == favorite ? _self.favorite : favorite // ignore: cast_nullable_to_non_nullable
as bool,active: null == active ? _self.active : active // ignore: cast_nullable_to_non_nullable
as bool,voiceCommand: freezed == voiceCommand ? _self.voiceCommand : voiceCommand // ignore: cast_nullable_to_non_nullable
as String?,nodes: null == nodes ? _self._nodes : nodes // ignore: cast_nullable_to_non_nullable
as List<ProgramNode>,connections: null == connections ? _self._connections : connections // ignore: cast_nullable_to_non_nullable
as List<ProgramConnection>,flnodesProject: null == flnodesProject ? _self._flnodesProject : flnodesProject // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,zoom: null == zoom ? _self.zoom : zoom // ignore: cast_nullable_to_non_nullable
as double,viewportOffset: null == viewportOffset ? _self.viewportOffset : viewportOffset // ignore: cast_nullable_to_non_nullable
as OffsetJson,tags: null == tags ? _self._tags : tags // ignore: cast_nullable_to_non_nullable
as List<String>,forkedFromId: freezed == forkedFromId ? _self.forkedFromId : forkedFromId // ignore: cast_nullable_to_non_nullable
as String?,forkedFromVersion: freezed == forkedFromVersion ? _self.forkedFromVersion : forkedFromVersion // ignore: cast_nullable_to_non_nullable
as String?,parentUnpublished: null == parentUnpublished ? _self.parentUnpublished : parentUnpublished // ignore: cast_nullable_to_non_nullable
as bool,autoUpdate: null == autoUpdate ? _self.autoUpdate : autoUpdate // ignore: cast_nullable_to_non_nullable
as bool,published: null == published ? _self.published : published // ignore: cast_nullable_to_non_nullable
as bool,publishStatus: null == publishStatus ? _self.publishStatus : publishStatus // ignore: cast_nullable_to_non_nullable
as String,publishRemark: freezed == publishRemark ? _self.publishRemark : publishRemark // ignore: cast_nullable_to_non_nullable
as String?,isLiked: null == isLiked ? _self.isLiked : isLiked // ignore: cast_nullable_to_non_nullable
as bool,likeCount: null == likeCount ? _self.likeCount : likeCount // ignore: cast_nullable_to_non_nullable
as int,authorName: null == authorName ? _self.authorName : authorName // ignore: cast_nullable_to_non_nullable
as String,authorAvatar: null == authorAvatar ? _self.authorAvatar : authorAvatar // ignore: cast_nullable_to_non_nullable
as String,authorAvatarId: freezed == authorAvatarId ? _self.authorAvatarId : authorAvatarId // ignore: cast_nullable_to_non_nullable
as String?,authorAvatarVersion: freezed == authorAvatarVersion ? _self.authorAvatarVersion : authorAvatarVersion // ignore: cast_nullable_to_non_nullable
as int?,authorAvatarCacheKey: freezed == authorAvatarCacheKey ? _self.authorAvatarCacheKey : authorAvatarCacheKey // ignore: cast_nullable_to_non_nullable
as String?,authorGenesisState: null == authorGenesisState ? _self.authorGenesisState : authorGenesisState // ignore: cast_nullable_to_non_nullable
as String,authorGenesisOnboardingStep: null == authorGenesisOnboardingStep ? _self.authorGenesisOnboardingStep : authorGenesisOnboardingStep // ignore: cast_nullable_to_non_nullable
as int,authorIsGenesisCompleted: null == authorIsGenesisCompleted ? _self.authorIsGenesisCompleted : authorIsGenesisCompleted // ignore: cast_nullable_to_non_nullable
as bool,forkedFromName: null == forkedFromName ? _self.forkedFromName : forkedFromName // ignore: cast_nullable_to_non_nullable
as String,versionHistory: null == versionHistory ? _self._versionHistory : versionHistory // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}

/// Create a copy of Program
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$OffsetJsonCopyWith<$Res> get viewportOffset {
  
  return $OffsetJsonCopyWith<$Res>(_self.viewportOffset, (value) {
    return _then(_self.copyWith(viewportOffset: value));
  });
}
}


/// @nodoc
mixin _$TriggerMapping {

 String? get doubleTapProgramId; String? get longPressProgramId; String? get holdProgramId; int get patternMaxIntervalMs; List<PatternBinding> get patterns;
/// Create a copy of TriggerMapping
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TriggerMappingCopyWith<TriggerMapping> get copyWith => _$TriggerMappingCopyWithImpl<TriggerMapping>(this as TriggerMapping, _$identity);

  /// Serializes this TriggerMapping to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as TriggerMapping;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TriggerMapping&&(identical(other.doubleTapProgramId, _this.doubleTapProgramId) || other.doubleTapProgramId == _this.doubleTapProgramId)&&(identical(other.longPressProgramId, _this.longPressProgramId) || other.longPressProgramId == _this.longPressProgramId)&&(identical(other.holdProgramId, _this.holdProgramId) || other.holdProgramId == _this.holdProgramId)&&(identical(other.patternMaxIntervalMs, _this.patternMaxIntervalMs) || other.patternMaxIntervalMs == _this.patternMaxIntervalMs)&&const DeepCollectionEquality().equals(other.patterns, _this.patterns));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as TriggerMapping;
  return Object.hash(runtimeType,_this.doubleTapProgramId,_this.longPressProgramId,_this.holdProgramId,_this.patternMaxIntervalMs,const DeepCollectionEquality().hash(_this.patterns));
}

@override
String toString() {
  final _this = this as TriggerMapping;
  return 'TriggerMapping(doubleTapProgramId: ${_this.doubleTapProgramId}, longPressProgramId: ${_this.longPressProgramId}, holdProgramId: ${_this.holdProgramId}, patternMaxIntervalMs: ${_this.patternMaxIntervalMs}, patterns: ${_this.patterns})';
}


}

/// @nodoc
abstract mixin class $TriggerMappingCopyWith<$Res>  {
  factory $TriggerMappingCopyWith(TriggerMapping value, $Res Function(TriggerMapping) _then) = _$TriggerMappingCopyWithImpl;
@useResult
$Res call({
 String? doubleTapProgramId, String? longPressProgramId, String? holdProgramId, int patternMaxIntervalMs, List<PatternBinding> patterns
});




}
/// @nodoc
class _$TriggerMappingCopyWithImpl<$Res>
    implements $TriggerMappingCopyWith<$Res> {
  _$TriggerMappingCopyWithImpl(this._self, this._then);

  final TriggerMapping _self;
  final $Res Function(TriggerMapping) _then;

/// Create a copy of TriggerMapping
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? doubleTapProgramId = freezed,Object? longPressProgramId = freezed,Object? holdProgramId = freezed,Object? patternMaxIntervalMs = null,Object? patterns = null,}) {
  return _then(TriggerMapping(
doubleTapProgramId: freezed == doubleTapProgramId ? _self.doubleTapProgramId : doubleTapProgramId // ignore: cast_nullable_to_non_nullable
as String?,longPressProgramId: freezed == longPressProgramId ? _self.longPressProgramId : longPressProgramId // ignore: cast_nullable_to_non_nullable
as String?,holdProgramId: freezed == holdProgramId ? _self.holdProgramId : holdProgramId // ignore: cast_nullable_to_non_nullable
as String?,patternMaxIntervalMs: null == patternMaxIntervalMs ? _self.patternMaxIntervalMs : patternMaxIntervalMs // ignore: cast_nullable_to_non_nullable
as int,patterns: null == patterns ? _self.patterns : patterns // ignore: cast_nullable_to_non_nullable
as List<PatternBinding>,
  ));
}

}


/// Adds pattern-matching-related methods to [TriggerMapping].
extension TriggerMappingPatterns on TriggerMapping {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TriggerMapping value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TriggerMapping() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TriggerMapping value)  $default,){
final _that = this;
switch (_that) {
case _TriggerMapping():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TriggerMapping value)?  $default,){
final _that = this;
switch (_that) {
case _TriggerMapping() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String? doubleTapProgramId,  String? longPressProgramId,  String? holdProgramId,  int patternMaxIntervalMs,  List<PatternBinding> patterns)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TriggerMapping() when $default != null:
return $default(_that.doubleTapProgramId,_that.longPressProgramId,_that.holdProgramId,_that.patternMaxIntervalMs,_that.patterns);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String? doubleTapProgramId,  String? longPressProgramId,  String? holdProgramId,  int patternMaxIntervalMs,  List<PatternBinding> patterns)  $default,) {final _that = this;
switch (_that) {
case _TriggerMapping():
return $default(_that.doubleTapProgramId,_that.longPressProgramId,_that.holdProgramId,_that.patternMaxIntervalMs,_that.patterns);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String? doubleTapProgramId,  String? longPressProgramId,  String? holdProgramId,  int patternMaxIntervalMs,  List<PatternBinding> patterns)?  $default,) {final _that = this;
switch (_that) {
case _TriggerMapping() when $default != null:
return $default(_that.doubleTapProgramId,_that.longPressProgramId,_that.holdProgramId,_that.patternMaxIntervalMs,_that.patterns);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _TriggerMapping implements TriggerMapping {
  const _TriggerMapping({this.doubleTapProgramId, this.longPressProgramId, this.holdProgramId, this.patternMaxIntervalMs = 400,  List<PatternBinding> patterns = const <PatternBinding>[]}): _patterns = patterns;
  factory _TriggerMapping.fromJson(Map<String, dynamic> json) => _$TriggerMappingFromJson(json);

@override final  String? doubleTapProgramId;
@override final  String? longPressProgramId;
@override final  String? holdProgramId;
@override@JsonKey() final  int patternMaxIntervalMs;
 final  List<PatternBinding> _patterns;
@override@JsonKey() List<PatternBinding> get patterns {
  if (_patterns is EqualUnmodifiableListView) return _patterns;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_patterns);
}


/// Create a copy of TriggerMapping
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TriggerMappingCopyWith<_TriggerMapping> get copyWith => __$TriggerMappingCopyWithImpl<_TriggerMapping>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TriggerMappingToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TriggerMapping&&(identical(other.doubleTapProgramId, doubleTapProgramId) || other.doubleTapProgramId == doubleTapProgramId)&&(identical(other.longPressProgramId, longPressProgramId) || other.longPressProgramId == longPressProgramId)&&(identical(other.holdProgramId, holdProgramId) || other.holdProgramId == holdProgramId)&&(identical(other.patternMaxIntervalMs, patternMaxIntervalMs) || other.patternMaxIntervalMs == patternMaxIntervalMs)&&const DeepCollectionEquality().equals(other.patterns, _patterns));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,doubleTapProgramId,longPressProgramId,holdProgramId,patternMaxIntervalMs,const DeepCollectionEquality().hash(_patterns));
}

@override
String toString() {
    return 'TriggerMapping(doubleTapProgramId: $doubleTapProgramId, longPressProgramId: $longPressProgramId, holdProgramId: $holdProgramId, patternMaxIntervalMs: $patternMaxIntervalMs, patterns: $patterns)';
}


}

/// @nodoc
abstract mixin class _$TriggerMappingCopyWith<$Res> implements $TriggerMappingCopyWith<$Res> {
  factory _$TriggerMappingCopyWith(_TriggerMapping value, $Res Function(_TriggerMapping) _then) = __$TriggerMappingCopyWithImpl;
@override @useResult
$Res call({
 String? doubleTapProgramId, String? longPressProgramId, String? holdProgramId, int patternMaxIntervalMs, List<PatternBinding> patterns
});




}
/// @nodoc
class __$TriggerMappingCopyWithImpl<$Res>
    implements _$TriggerMappingCopyWith<$Res> {
  __$TriggerMappingCopyWithImpl(this._self, this._then);

  final _TriggerMapping _self;
  final $Res Function(_TriggerMapping) _then;

/// Create a copy of TriggerMapping
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? doubleTapProgramId = freezed,Object? longPressProgramId = freezed,Object? holdProgramId = freezed,Object? patternMaxIntervalMs = null,Object? patterns = null,}) {
  return _then(_TriggerMapping(
doubleTapProgramId: freezed == doubleTapProgramId ? _self.doubleTapProgramId : doubleTapProgramId // ignore: cast_nullable_to_non_nullable
as String?,longPressProgramId: freezed == longPressProgramId ? _self.longPressProgramId : longPressProgramId // ignore: cast_nullable_to_non_nullable
as String?,holdProgramId: freezed == holdProgramId ? _self.holdProgramId : holdProgramId // ignore: cast_nullable_to_non_nullable
as String?,patternMaxIntervalMs: null == patternMaxIntervalMs ? _self.patternMaxIntervalMs : patternMaxIntervalMs // ignore: cast_nullable_to_non_nullable
as int,patterns: null == patterns ? _self._patterns : patterns // ignore: cast_nullable_to_non_nullable
as List<PatternBinding>,
  ));
}


}


/// @nodoc
mixin _$VoiceCommand {

 String get phrase; String get programId; bool get enabled;
/// Create a copy of VoiceCommand
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VoiceCommandCopyWith<VoiceCommand> get copyWith => _$VoiceCommandCopyWithImpl<VoiceCommand>(this as VoiceCommand, _$identity);

  /// Serializes this VoiceCommand to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as VoiceCommand;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is VoiceCommand&&(identical(other.phrase, _this.phrase) || other.phrase == _this.phrase)&&(identical(other.programId, _this.programId) || other.programId == _this.programId)&&(identical(other.enabled, _this.enabled) || other.enabled == _this.enabled));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as VoiceCommand;
  return Object.hash(runtimeType,_this.phrase,_this.programId,_this.enabled);
}

@override
String toString() {
  final _this = this as VoiceCommand;
  return 'VoiceCommand(phrase: ${_this.phrase}, programId: ${_this.programId}, enabled: ${_this.enabled})';
}


}

/// @nodoc
abstract mixin class $VoiceCommandCopyWith<$Res>  {
  factory $VoiceCommandCopyWith(VoiceCommand value, $Res Function(VoiceCommand) _then) = _$VoiceCommandCopyWithImpl;
@useResult
$Res call({
 String phrase, String programId, bool enabled
});




}
/// @nodoc
class _$VoiceCommandCopyWithImpl<$Res>
    implements $VoiceCommandCopyWith<$Res> {
  _$VoiceCommandCopyWithImpl(this._self, this._then);

  final VoiceCommand _self;
  final $Res Function(VoiceCommand) _then;

/// Create a copy of VoiceCommand
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? phrase = null,Object? programId = null,Object? enabled = null,}) {
  return _then(VoiceCommand(
phrase: null == phrase ? _self.phrase : phrase // ignore: cast_nullable_to_non_nullable
as String,programId: null == programId ? _self.programId : programId // ignore: cast_nullable_to_non_nullable
as String,enabled: null == enabled ? _self.enabled : enabled // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [VoiceCommand].
extension VoiceCommandPatterns on VoiceCommand {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _VoiceCommand value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _VoiceCommand() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _VoiceCommand value)  $default,){
final _that = this;
switch (_that) {
case _VoiceCommand():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _VoiceCommand value)?  $default,){
final _that = this;
switch (_that) {
case _VoiceCommand() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String phrase,  String programId,  bool enabled)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _VoiceCommand() when $default != null:
return $default(_that.phrase,_that.programId,_that.enabled);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String phrase,  String programId,  bool enabled)  $default,) {final _that = this;
switch (_that) {
case _VoiceCommand():
return $default(_that.phrase,_that.programId,_that.enabled);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String phrase,  String programId,  bool enabled)?  $default,) {final _that = this;
switch (_that) {
case _VoiceCommand() when $default != null:
return $default(_that.phrase,_that.programId,_that.enabled);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _VoiceCommand implements VoiceCommand {
  const _VoiceCommand({required this.phrase, required this.programId, this.enabled = true});
  factory _VoiceCommand.fromJson(Map<String, dynamic> json) => _$VoiceCommandFromJson(json);

@override final  String phrase;
@override final  String programId;
@override@JsonKey() final  bool enabled;

/// Create a copy of VoiceCommand
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$VoiceCommandCopyWith<_VoiceCommand> get copyWith => __$VoiceCommandCopyWithImpl<_VoiceCommand>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$VoiceCommandToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _VoiceCommand&&(identical(other.phrase, phrase) || other.phrase == phrase)&&(identical(other.programId, programId) || other.programId == programId)&&(identical(other.enabled, enabled) || other.enabled == enabled));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,phrase,programId,enabled);
}

@override
String toString() {
    return 'VoiceCommand(phrase: $phrase, programId: $programId, enabled: $enabled)';
}


}

/// @nodoc
abstract mixin class _$VoiceCommandCopyWith<$Res> implements $VoiceCommandCopyWith<$Res> {
  factory _$VoiceCommandCopyWith(_VoiceCommand value, $Res Function(_VoiceCommand) _then) = __$VoiceCommandCopyWithImpl;
@override @useResult
$Res call({
 String phrase, String programId, bool enabled
});




}
/// @nodoc
class __$VoiceCommandCopyWithImpl<$Res>
    implements _$VoiceCommandCopyWith<$Res> {
  __$VoiceCommandCopyWithImpl(this._self, this._then);

  final _VoiceCommand _self;
  final $Res Function(_VoiceCommand) _then;

/// Create a copy of VoiceCommand
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? phrase = null,Object? programId = null,Object? enabled = null,}) {
  return _then(_VoiceCommand(
phrase: null == phrase ? _self.phrase : phrase // ignore: cast_nullable_to_non_nullable
as String,programId: null == programId ? _self.programId : programId // ignore: cast_nullable_to_non_nullable
as String,enabled: null == enabled ? _self.enabled : enabled // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}


/// @nodoc
mixin _$NodeParamSchema {

 String get label; String get type; String? get description; dynamic get defaultValue; List<dynamic>? get enumValues; bool get showInBasicMode; bool get required;
/// Create a copy of NodeParamSchema
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$NodeParamSchemaCopyWith<NodeParamSchema> get copyWith => _$NodeParamSchemaCopyWithImpl<NodeParamSchema>(this as NodeParamSchema, _$identity);

  /// Serializes this NodeParamSchema to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as NodeParamSchema;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is NodeParamSchema&&(identical(other.label, _this.label) || other.label == _this.label)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.description, _this.description) || other.description == _this.description)&&const DeepCollectionEquality().equals(other.defaultValue, _this.defaultValue)&&const DeepCollectionEquality().equals(other.enumValues, _this.enumValues)&&(identical(other.showInBasicMode, _this.showInBasicMode) || other.showInBasicMode == _this.showInBasicMode)&&(identical(other.required, _this.required) || other.required == _this.required));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as NodeParamSchema;
  return Object.hash(runtimeType,_this.label,_this.type,_this.description,const DeepCollectionEquality().hash(_this.defaultValue),const DeepCollectionEquality().hash(_this.enumValues),_this.showInBasicMode,_this.required);
}

@override
String toString() {
  final _this = this as NodeParamSchema;
  return 'NodeParamSchema(label: ${_this.label}, type: ${_this.type}, description: ${_this.description}, defaultValue: ${_this.defaultValue}, enumValues: ${_this.enumValues}, showInBasicMode: ${_this.showInBasicMode}, required: ${_this.required})';
}


}

/// @nodoc
abstract mixin class $NodeParamSchemaCopyWith<$Res>  {
  factory $NodeParamSchemaCopyWith(NodeParamSchema value, $Res Function(NodeParamSchema) _then) = _$NodeParamSchemaCopyWithImpl;
@useResult
$Res call({
 String label, String type, String? description, dynamic defaultValue, List<dynamic>? enumValues, bool showInBasicMode, bool required
});




}
/// @nodoc
class _$NodeParamSchemaCopyWithImpl<$Res>
    implements $NodeParamSchemaCopyWith<$Res> {
  _$NodeParamSchemaCopyWithImpl(this._self, this._then);

  final NodeParamSchema _self;
  final $Res Function(NodeParamSchema) _then;

/// Create a copy of NodeParamSchema
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? label = null,Object? type = null,Object? description = freezed,Object? defaultValue = freezed,Object? enumValues = freezed,Object? showInBasicMode = null,Object? required = null,}) {
  return _then(NodeParamSchema(
label: null == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,defaultValue: freezed == defaultValue ? _self.defaultValue : defaultValue // ignore: cast_nullable_to_non_nullable
as dynamic,enumValues: freezed == enumValues ? _self.enumValues : enumValues // ignore: cast_nullable_to_non_nullable
as List<dynamic>?,showInBasicMode: null == showInBasicMode ? _self.showInBasicMode : showInBasicMode // ignore: cast_nullable_to_non_nullable
as bool,required: null == required ? _self.required : required // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [NodeParamSchema].
extension NodeParamSchemaPatterns on NodeParamSchema {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _NodeParamSchema value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _NodeParamSchema() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _NodeParamSchema value)  $default,){
final _that = this;
switch (_that) {
case _NodeParamSchema():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _NodeParamSchema value)?  $default,){
final _that = this;
switch (_that) {
case _NodeParamSchema() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String label,  String type,  String? description,  dynamic defaultValue,  List<dynamic>? enumValues,  bool showInBasicMode,  bool required)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _NodeParamSchema() when $default != null:
return $default(_that.label,_that.type,_that.description,_that.defaultValue,_that.enumValues,_that.showInBasicMode,_that.required);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String label,  String type,  String? description,  dynamic defaultValue,  List<dynamic>? enumValues,  bool showInBasicMode,  bool required)  $default,) {final _that = this;
switch (_that) {
case _NodeParamSchema():
return $default(_that.label,_that.type,_that.description,_that.defaultValue,_that.enumValues,_that.showInBasicMode,_that.required);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String label,  String type,  String? description,  dynamic defaultValue,  List<dynamic>? enumValues,  bool showInBasicMode,  bool required)?  $default,) {final _that = this;
switch (_that) {
case _NodeParamSchema() when $default != null:
return $default(_that.label,_that.type,_that.description,_that.defaultValue,_that.enumValues,_that.showInBasicMode,_that.required);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _NodeParamSchema implements NodeParamSchema {
  const _NodeParamSchema({required this.label, required this.type, this.description, this.defaultValue,  List<dynamic>? enumValues, this.showInBasicMode = true, this.required = false}): _enumValues = enumValues;
  factory _NodeParamSchema.fromJson(Map<String, dynamic> json) => _$NodeParamSchemaFromJson(json);

@override final  String label;
@override final  String type;
@override final  String? description;
@override final  dynamic defaultValue;
 final  List<dynamic>? _enumValues;
@override List<dynamic>? get enumValues {
  final value = _enumValues;
  if (value == null) return null;
  if (_enumValues is EqualUnmodifiableListView) return _enumValues;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(value);
}

@override@JsonKey() final  bool showInBasicMode;
@override@JsonKey() final  bool required;

/// Create a copy of NodeParamSchema
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$NodeParamSchemaCopyWith<_NodeParamSchema> get copyWith => __$NodeParamSchemaCopyWithImpl<_NodeParamSchema>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$NodeParamSchemaToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _NodeParamSchema&&(identical(other.label, label) || other.label == label)&&(identical(other.type, type) || other.type == type)&&(identical(other.description, description) || other.description == description)&&const DeepCollectionEquality().equals(other.defaultValue, defaultValue)&&const DeepCollectionEquality().equals(other.enumValues, _enumValues)&&(identical(other.showInBasicMode, showInBasicMode) || other.showInBasicMode == showInBasicMode)&&(identical(other.required, required) || other.required == required));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,label,type,description,const DeepCollectionEquality().hash(defaultValue),const DeepCollectionEquality().hash(_enumValues),showInBasicMode,required);
}

@override
String toString() {
    return 'NodeParamSchema(label: $label, type: $type, description: $description, defaultValue: $defaultValue, enumValues: $enumValues, showInBasicMode: $showInBasicMode, required: $required)';
}


}

/// @nodoc
abstract mixin class _$NodeParamSchemaCopyWith<$Res> implements $NodeParamSchemaCopyWith<$Res> {
  factory _$NodeParamSchemaCopyWith(_NodeParamSchema value, $Res Function(_NodeParamSchema) _then) = __$NodeParamSchemaCopyWithImpl;
@override @useResult
$Res call({
 String label, String type, String? description, dynamic defaultValue, List<dynamic>? enumValues, bool showInBasicMode, bool required
});




}
/// @nodoc
class __$NodeParamSchemaCopyWithImpl<$Res>
    implements _$NodeParamSchemaCopyWith<$Res> {
  __$NodeParamSchemaCopyWithImpl(this._self, this._then);

  final _NodeParamSchema _self;
  final $Res Function(_NodeParamSchema) _then;

/// Create a copy of NodeParamSchema
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? label = null,Object? type = null,Object? description = freezed,Object? defaultValue = freezed,Object? enumValues = freezed,Object? showInBasicMode = null,Object? required = null,}) {
  return _then(_NodeParamSchema(
label: null == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,defaultValue: freezed == defaultValue ? _self.defaultValue : defaultValue // ignore: cast_nullable_to_non_nullable
as dynamic,enumValues: freezed == enumValues ? _self._enumValues : enumValues // ignore: cast_nullable_to_non_nullable
as List<dynamic>?,showInBasicMode: null == showInBasicMode ? _self.showInBasicMode : showInBasicMode // ignore: cast_nullable_to_non_nullable
as bool,required: null == required ? _self.required : required // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}


/// @nodoc
mixin _$NodeSchema {

 String get type; String get title; String get description; String get icon; Map<String, NodeParamSchema> get params; String? get executorKey; List<NodePort> get ports;
/// Create a copy of NodeSchema
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$NodeSchemaCopyWith<NodeSchema> get copyWith => _$NodeSchemaCopyWithImpl<NodeSchema>(this as NodeSchema, _$identity);

  /// Serializes this NodeSchema to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as NodeSchema;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is NodeSchema&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.title, _this.title) || other.title == _this.title)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.icon, _this.icon) || other.icon == _this.icon)&&const DeepCollectionEquality().equals(other.params, _this.params)&&(identical(other.executorKey, _this.executorKey) || other.executorKey == _this.executorKey)&&const DeepCollectionEquality().equals(other.ports, _this.ports));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as NodeSchema;
  return Object.hash(runtimeType,_this.type,_this.title,_this.description,_this.icon,const DeepCollectionEquality().hash(_this.params),_this.executorKey,const DeepCollectionEquality().hash(_this.ports));
}

@override
String toString() {
  final _this = this as NodeSchema;
  return 'NodeSchema(type: ${_this.type}, title: ${_this.title}, description: ${_this.description}, icon: ${_this.icon}, params: ${_this.params}, executorKey: ${_this.executorKey}, ports: ${_this.ports})';
}


}

/// @nodoc
abstract mixin class $NodeSchemaCopyWith<$Res>  {
  factory $NodeSchemaCopyWith(NodeSchema value, $Res Function(NodeSchema) _then) = _$NodeSchemaCopyWithImpl;
@useResult
$Res call({
 String type, String title, String description, String icon, Map<String, NodeParamSchema> params, String? executorKey, List<NodePort> ports
});




}
/// @nodoc
class _$NodeSchemaCopyWithImpl<$Res>
    implements $NodeSchemaCopyWith<$Res> {
  _$NodeSchemaCopyWithImpl(this._self, this._then);

  final NodeSchema _self;
  final $Res Function(NodeSchema) _then;

/// Create a copy of NodeSchema
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? type = null,Object? title = null,Object? description = null,Object? icon = null,Object? params = null,Object? executorKey = freezed,Object? ports = null,}) {
  return _then(NodeSchema(
type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,icon: null == icon ? _self.icon : icon // ignore: cast_nullable_to_non_nullable
as String,params: null == params ? _self.params : params // ignore: cast_nullable_to_non_nullable
as Map<String, NodeParamSchema>,executorKey: freezed == executorKey ? _self.executorKey : executorKey // ignore: cast_nullable_to_non_nullable
as String?,ports: null == ports ? _self.ports : ports // ignore: cast_nullable_to_non_nullable
as List<NodePort>,
  ));
}

}


/// Adds pattern-matching-related methods to [NodeSchema].
extension NodeSchemaPatterns on NodeSchema {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _NodeSchema value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _NodeSchema() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _NodeSchema value)  $default,){
final _that = this;
switch (_that) {
case _NodeSchema():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _NodeSchema value)?  $default,){
final _that = this;
switch (_that) {
case _NodeSchema() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String type,  String title,  String description,  String icon,  Map<String, NodeParamSchema> params,  String? executorKey,  List<NodePort> ports)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _NodeSchema() when $default != null:
return $default(_that.type,_that.title,_that.description,_that.icon,_that.params,_that.executorKey,_that.ports);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String type,  String title,  String description,  String icon,  Map<String, NodeParamSchema> params,  String? executorKey,  List<NodePort> ports)  $default,) {final _that = this;
switch (_that) {
case _NodeSchema():
return $default(_that.type,_that.title,_that.description,_that.icon,_that.params,_that.executorKey,_that.ports);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String type,  String title,  String description,  String icon,  Map<String, NodeParamSchema> params,  String? executorKey,  List<NodePort> ports)?  $default,) {final _that = this;
switch (_that) {
case _NodeSchema() when $default != null:
return $default(_that.type,_that.title,_that.description,_that.icon,_that.params,_that.executorKey,_that.ports);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _NodeSchema implements NodeSchema {
  const _NodeSchema({required this.type, required this.title, this.description = '', this.icon = '',  Map<String, NodeParamSchema> params = const <String, NodeParamSchema>{}, this.executorKey,  List<NodePort> ports = const <NodePort>[]}): _params = params,_ports = ports;
  factory _NodeSchema.fromJson(Map<String, dynamic> json) => _$NodeSchemaFromJson(json);

@override final  String type;
@override final  String title;
@override@JsonKey() final  String description;
@override@JsonKey() final  String icon;
 final  Map<String, NodeParamSchema> _params;
@override@JsonKey() Map<String, NodeParamSchema> get params {
  if (_params is EqualUnmodifiableMapView) return _params;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_params);
}

@override final  String? executorKey;
 final  List<NodePort> _ports;
@override@JsonKey() List<NodePort> get ports {
  if (_ports is EqualUnmodifiableListView) return _ports;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_ports);
}


/// Create a copy of NodeSchema
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$NodeSchemaCopyWith<_NodeSchema> get copyWith => __$NodeSchemaCopyWithImpl<_NodeSchema>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$NodeSchemaToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _NodeSchema&&(identical(other.type, type) || other.type == type)&&(identical(other.title, title) || other.title == title)&&(identical(other.description, description) || other.description == description)&&(identical(other.icon, icon) || other.icon == icon)&&const DeepCollectionEquality().equals(other.params, _params)&&(identical(other.executorKey, executorKey) || other.executorKey == executorKey)&&const DeepCollectionEquality().equals(other.ports, _ports));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,type,title,description,icon,const DeepCollectionEquality().hash(_params),executorKey,const DeepCollectionEquality().hash(_ports));
}

@override
String toString() {
    return 'NodeSchema(type: $type, title: $title, description: $description, icon: $icon, params: $params, executorKey: $executorKey, ports: $ports)';
}


}

/// @nodoc
abstract mixin class _$NodeSchemaCopyWith<$Res> implements $NodeSchemaCopyWith<$Res> {
  factory _$NodeSchemaCopyWith(_NodeSchema value, $Res Function(_NodeSchema) _then) = __$NodeSchemaCopyWithImpl;
@override @useResult
$Res call({
 String type, String title, String description, String icon, Map<String, NodeParamSchema> params, String? executorKey, List<NodePort> ports
});




}
/// @nodoc
class __$NodeSchemaCopyWithImpl<$Res>
    implements _$NodeSchemaCopyWith<$Res> {
  __$NodeSchemaCopyWithImpl(this._self, this._then);

  final _NodeSchema _self;
  final $Res Function(_NodeSchema) _then;

/// Create a copy of NodeSchema
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? type = null,Object? title = null,Object? description = null,Object? icon = null,Object? params = null,Object? executorKey = freezed,Object? ports = null,}) {
  return _then(_NodeSchema(
type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,icon: null == icon ? _self.icon : icon // ignore: cast_nullable_to_non_nullable
as String,params: null == params ? _self._params : params // ignore: cast_nullable_to_non_nullable
as Map<String, NodeParamSchema>,executorKey: freezed == executorKey ? _self.executorKey : executorKey // ignore: cast_nullable_to_non_nullable
as String?,ports: null == ports ? _self._ports : ports // ignore: cast_nullable_to_non_nullable
as List<NodePort>,
  ));
}


}


/// @nodoc
mixin _$NodePort {

 String get name; String get label; String get description; String get color;
/// Create a copy of NodePort
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$NodePortCopyWith<NodePort> get copyWith => _$NodePortCopyWithImpl<NodePort>(this as NodePort, _$identity);

  /// Serializes this NodePort to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as NodePort;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is NodePort&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.label, _this.label) || other.label == _this.label)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.color, _this.color) || other.color == _this.color));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as NodePort;
  return Object.hash(runtimeType,_this.name,_this.label,_this.description,_this.color);
}

@override
String toString() {
  final _this = this as NodePort;
  return 'NodePort(name: ${_this.name}, label: ${_this.label}, description: ${_this.description}, color: ${_this.color})';
}


}

/// @nodoc
abstract mixin class $NodePortCopyWith<$Res>  {
  factory $NodePortCopyWith(NodePort value, $Res Function(NodePort) _then) = _$NodePortCopyWithImpl;
@useResult
$Res call({
 String name, String label, String description, String color
});




}
/// @nodoc
class _$NodePortCopyWithImpl<$Res>
    implements $NodePortCopyWith<$Res> {
  _$NodePortCopyWithImpl(this._self, this._then);

  final NodePort _self;
  final $Res Function(NodePort) _then;

/// Create a copy of NodePort
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? name = null,Object? label = null,Object? description = null,Object? color = null,}) {
  return _then(NodePort(
name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,label: null == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,color: null == color ? _self.color : color // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [NodePort].
extension NodePortPatterns on NodePort {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _NodePort value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _NodePort() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _NodePort value)  $default,){
final _that = this;
switch (_that) {
case _NodePort():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _NodePort value)?  $default,){
final _that = this;
switch (_that) {
case _NodePort() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String name,  String label,  String description,  String color)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _NodePort() when $default != null:
return $default(_that.name,_that.label,_that.description,_that.color);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String name,  String label,  String description,  String color)  $default,) {final _that = this;
switch (_that) {
case _NodePort():
return $default(_that.name,_that.label,_that.description,_that.color);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String name,  String label,  String description,  String color)?  $default,) {final _that = this;
switch (_that) {
case _NodePort() when $default != null:
return $default(_that.name,_that.label,_that.description,_that.color);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _NodePort implements NodePort {
  const _NodePort({required this.name, this.label = '', this.description = '', this.color = ''});
  factory _NodePort.fromJson(Map<String, dynamic> json) => _$NodePortFromJson(json);

@override final  String name;
@override@JsonKey() final  String label;
@override@JsonKey() final  String description;
@override@JsonKey() final  String color;

/// Create a copy of NodePort
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$NodePortCopyWith<_NodePort> get copyWith => __$NodePortCopyWithImpl<_NodePort>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$NodePortToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _NodePort&&(identical(other.name, name) || other.name == name)&&(identical(other.label, label) || other.label == label)&&(identical(other.description, description) || other.description == description)&&(identical(other.color, color) || other.color == color));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,name,label,description,color);
}

@override
String toString() {
    return 'NodePort(name: $name, label: $label, description: $description, color: $color)';
}


}

/// @nodoc
abstract mixin class _$NodePortCopyWith<$Res> implements $NodePortCopyWith<$Res> {
  factory _$NodePortCopyWith(_NodePort value, $Res Function(_NodePort) _then) = __$NodePortCopyWithImpl;
@override @useResult
$Res call({
 String name, String label, String description, String color
});




}
/// @nodoc
class __$NodePortCopyWithImpl<$Res>
    implements _$NodePortCopyWith<$Res> {
  __$NodePortCopyWithImpl(this._self, this._then);

  final _NodePort _self;
  final $Res Function(_NodePort) _then;

/// Create a copy of NodePort
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? name = null,Object? label = null,Object? description = null,Object? color = null,}) {
  return _then(_NodePort(
name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,label: null == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,color: null == color ? _self.color : color // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$NodePreset {

 String get id; ProgramNodeType get nodeType; String get name; String get description; Map<String, dynamic> get config;
/// Create a copy of NodePreset
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$NodePresetCopyWith<NodePreset> get copyWith => _$NodePresetCopyWithImpl<NodePreset>(this as NodePreset, _$identity);

  /// Serializes this NodePreset to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as NodePreset;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is NodePreset&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.nodeType, _this.nodeType) || other.nodeType == _this.nodeType)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.description, _this.description) || other.description == _this.description)&&const DeepCollectionEquality().equals(other.config, _this.config));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as NodePreset;
  return Object.hash(runtimeType,_this.id,_this.nodeType,_this.name,_this.description,const DeepCollectionEquality().hash(_this.config));
}

@override
String toString() {
  final _this = this as NodePreset;
  return 'NodePreset(id: ${_this.id}, nodeType: ${_this.nodeType}, name: ${_this.name}, description: ${_this.description}, config: ${_this.config})';
}


}

/// @nodoc
abstract mixin class $NodePresetCopyWith<$Res>  {
  factory $NodePresetCopyWith(NodePreset value, $Res Function(NodePreset) _then) = _$NodePresetCopyWithImpl;
@useResult
$Res call({
 String id, ProgramNodeType nodeType, String name, String description, Map<String, dynamic> config
});




}
/// @nodoc
class _$NodePresetCopyWithImpl<$Res>
    implements $NodePresetCopyWith<$Res> {
  _$NodePresetCopyWithImpl(this._self, this._then);

  final NodePreset _self;
  final $Res Function(NodePreset) _then;

/// Create a copy of NodePreset
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? nodeType = null,Object? name = null,Object? description = null,Object? config = null,}) {
  return _then(NodePreset(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,nodeType: null == nodeType ? _self.nodeType : nodeType // ignore: cast_nullable_to_non_nullable
as ProgramNodeType,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,config: null == config ? _self.config : config // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,
  ));
}

}


/// Adds pattern-matching-related methods to [NodePreset].
extension NodePresetPatterns on NodePreset {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _NodePreset value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _NodePreset() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _NodePreset value)  $default,){
final _that = this;
switch (_that) {
case _NodePreset():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _NodePreset value)?  $default,){
final _that = this;
switch (_that) {
case _NodePreset() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  ProgramNodeType nodeType,  String name,  String description,  Map<String, dynamic> config)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _NodePreset() when $default != null:
return $default(_that.id,_that.nodeType,_that.name,_that.description,_that.config);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  ProgramNodeType nodeType,  String name,  String description,  Map<String, dynamic> config)  $default,) {final _that = this;
switch (_that) {
case _NodePreset():
return $default(_that.id,_that.nodeType,_that.name,_that.description,_that.config);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  ProgramNodeType nodeType,  String name,  String description,  Map<String, dynamic> config)?  $default,) {final _that = this;
switch (_that) {
case _NodePreset() when $default != null:
return $default(_that.id,_that.nodeType,_that.name,_that.description,_that.config);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _NodePreset implements NodePreset {
  const _NodePreset({required this.id, required this.nodeType, required this.name, this.description = '',  Map<String, dynamic> config = const <String, dynamic>{}}): _config = config;
  factory _NodePreset.fromJson(Map<String, dynamic> json) => _$NodePresetFromJson(json);

@override final  String id;
@override final  ProgramNodeType nodeType;
@override final  String name;
@override@JsonKey() final  String description;
 final  Map<String, dynamic> _config;
@override@JsonKey() Map<String, dynamic> get config {
  if (_config is EqualUnmodifiableMapView) return _config;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_config);
}


/// Create a copy of NodePreset
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$NodePresetCopyWith<_NodePreset> get copyWith => __$NodePresetCopyWithImpl<_NodePreset>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$NodePresetToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _NodePreset&&(identical(other.id, id) || other.id == id)&&(identical(other.nodeType, nodeType) || other.nodeType == nodeType)&&(identical(other.name, name) || other.name == name)&&(identical(other.description, description) || other.description == description)&&const DeepCollectionEquality().equals(other.config, _config));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,nodeType,name,description,const DeepCollectionEquality().hash(_config));
}

@override
String toString() {
    return 'NodePreset(id: $id, nodeType: $nodeType, name: $name, description: $description, config: $config)';
}


}

/// @nodoc
abstract mixin class _$NodePresetCopyWith<$Res> implements $NodePresetCopyWith<$Res> {
  factory _$NodePresetCopyWith(_NodePreset value, $Res Function(_NodePreset) _then) = __$NodePresetCopyWithImpl;
@override @useResult
$Res call({
 String id, ProgramNodeType nodeType, String name, String description, Map<String, dynamic> config
});




}
/// @nodoc
class __$NodePresetCopyWithImpl<$Res>
    implements _$NodePresetCopyWith<$Res> {
  __$NodePresetCopyWithImpl(this._self, this._then);

  final _NodePreset _self;
  final $Res Function(_NodePreset) _then;

/// Create a copy of NodePreset
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? nodeType = null,Object? name = null,Object? description = null,Object? config = null,}) {
  return _then(_NodePreset(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,nodeType: null == nodeType ? _self.nodeType : nodeType // ignore: cast_nullable_to_non_nullable
as ProgramNodeType,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,config: null == config ? _self._config : config // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>,
  ));
}


}


/// @nodoc
mixin _$PatternBinding {

 List<int> get pattern; String get programId;
/// Create a copy of PatternBinding
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PatternBindingCopyWith<PatternBinding> get copyWith => _$PatternBindingCopyWithImpl<PatternBinding>(this as PatternBinding, _$identity);

  /// Serializes this PatternBinding to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PatternBinding;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PatternBinding&&const DeepCollectionEquality().equals(other.pattern, _this.pattern)&&(identical(other.programId, _this.programId) || other.programId == _this.programId));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PatternBinding;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.pattern),_this.programId);
}

@override
String toString() {
  final _this = this as PatternBinding;
  return 'PatternBinding(pattern: ${_this.pattern}, programId: ${_this.programId})';
}


}

/// @nodoc
abstract mixin class $PatternBindingCopyWith<$Res>  {
  factory $PatternBindingCopyWith(PatternBinding value, $Res Function(PatternBinding) _then) = _$PatternBindingCopyWithImpl;
@useResult
$Res call({
 List<int> pattern, String programId
});




}
/// @nodoc
class _$PatternBindingCopyWithImpl<$Res>
    implements $PatternBindingCopyWith<$Res> {
  _$PatternBindingCopyWithImpl(this._self, this._then);

  final PatternBinding _self;
  final $Res Function(PatternBinding) _then;

/// Create a copy of PatternBinding
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? pattern = null,Object? programId = null,}) {
  return _then(PatternBinding(
pattern: null == pattern ? _self.pattern : pattern // ignore: cast_nullable_to_non_nullable
as List<int>,programId: null == programId ? _self.programId : programId // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [PatternBinding].
extension PatternBindingPatterns on PatternBinding {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PatternBinding value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PatternBinding() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PatternBinding value)  $default,){
final _that = this;
switch (_that) {
case _PatternBinding():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PatternBinding value)?  $default,){
final _that = this;
switch (_that) {
case _PatternBinding() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( List<int> pattern,  String programId)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PatternBinding() when $default != null:
return $default(_that.pattern,_that.programId);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( List<int> pattern,  String programId)  $default,) {final _that = this;
switch (_that) {
case _PatternBinding():
return $default(_that.pattern,_that.programId);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( List<int> pattern,  String programId)?  $default,) {final _that = this;
switch (_that) {
case _PatternBinding() when $default != null:
return $default(_that.pattern,_that.programId);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PatternBinding implements PatternBinding {
  const _PatternBinding({ List<int> pattern = const <int>[], required this.programId}): _pattern = pattern;
  factory _PatternBinding.fromJson(Map<String, dynamic> json) => _$PatternBindingFromJson(json);

 final  List<int> _pattern;
@override@JsonKey() List<int> get pattern {
  if (_pattern is EqualUnmodifiableListView) return _pattern;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_pattern);
}

@override final  String programId;

/// Create a copy of PatternBinding
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PatternBindingCopyWith<_PatternBinding> get copyWith => __$PatternBindingCopyWithImpl<_PatternBinding>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PatternBindingToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PatternBinding&&const DeepCollectionEquality().equals(other.pattern, _pattern)&&(identical(other.programId, programId) || other.programId == programId));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_pattern),programId);
}

@override
String toString() {
    return 'PatternBinding(pattern: $pattern, programId: $programId)';
}


}

/// @nodoc
abstract mixin class _$PatternBindingCopyWith<$Res> implements $PatternBindingCopyWith<$Res> {
  factory _$PatternBindingCopyWith(_PatternBinding value, $Res Function(_PatternBinding) _then) = __$PatternBindingCopyWithImpl;
@override @useResult
$Res call({
 List<int> pattern, String programId
});




}
/// @nodoc
class __$PatternBindingCopyWithImpl<$Res>
    implements _$PatternBindingCopyWith<$Res> {
  __$PatternBindingCopyWithImpl(this._self, this._then);

  final _PatternBinding _self;
  final $Res Function(_PatternBinding) _then;

/// Create a copy of PatternBinding
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? pattern = null,Object? programId = null,}) {
  return _then(_PatternBinding(
pattern: null == pattern ? _self._pattern : pattern // ignore: cast_nullable_to_non_nullable
as List<int>,programId: null == programId ? _self.programId : programId // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
