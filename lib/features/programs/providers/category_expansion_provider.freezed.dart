// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'category_expansion_provider.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$CategoryExpansionData {

 String get categoryId; ExpansionContext get context; bool get isExpanded; int get usageCount; DateTime? get lastUsed; DateTime? get lastToggled; bool get isUserPreference; bool get isPinned; Map<String, dynamic>? get metadata;
/// Create a copy of CategoryExpansionData
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CategoryExpansionDataCopyWith<CategoryExpansionData> get copyWith => _$CategoryExpansionDataCopyWithImpl<CategoryExpansionData>(this as CategoryExpansionData, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as CategoryExpansionData;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CategoryExpansionData&&(identical(other.categoryId, _this.categoryId) || other.categoryId == _this.categoryId)&&(identical(other.context, _this.context) || other.context == _this.context)&&(identical(other.isExpanded, _this.isExpanded) || other.isExpanded == _this.isExpanded)&&(identical(other.usageCount, _this.usageCount) || other.usageCount == _this.usageCount)&&(identical(other.lastUsed, _this.lastUsed) || other.lastUsed == _this.lastUsed)&&(identical(other.lastToggled, _this.lastToggled) || other.lastToggled == _this.lastToggled)&&(identical(other.isUserPreference, _this.isUserPreference) || other.isUserPreference == _this.isUserPreference)&&(identical(other.isPinned, _this.isPinned) || other.isPinned == _this.isPinned)&&const DeepCollectionEquality().equals(other.metadata, _this.metadata));
}


@override
int get hashCode {
  final _this = this as CategoryExpansionData;
  return Object.hash(runtimeType,_this.categoryId,_this.context,_this.isExpanded,_this.usageCount,_this.lastUsed,_this.lastToggled,_this.isUserPreference,_this.isPinned,const DeepCollectionEquality().hash(_this.metadata));
}

@override
String toString() {
  final _this = this as CategoryExpansionData;
  return 'CategoryExpansionData(categoryId: ${_this.categoryId}, context: ${_this.context}, isExpanded: ${_this.isExpanded}, usageCount: ${_this.usageCount}, lastUsed: ${_this.lastUsed}, lastToggled: ${_this.lastToggled}, isUserPreference: ${_this.isUserPreference}, isPinned: ${_this.isPinned}, metadata: ${_this.metadata})';
}


}

/// @nodoc
abstract mixin class $CategoryExpansionDataCopyWith<$Res>  {
  factory $CategoryExpansionDataCopyWith(CategoryExpansionData value, $Res Function(CategoryExpansionData) _then) = _$CategoryExpansionDataCopyWithImpl;
@useResult
$Res call({
 String categoryId, ExpansionContext context, bool isExpanded, int usageCount, DateTime? lastUsed, DateTime? lastToggled, bool isUserPreference, bool isPinned, Map<String, dynamic>? metadata
});




}
/// @nodoc
class _$CategoryExpansionDataCopyWithImpl<$Res>
    implements $CategoryExpansionDataCopyWith<$Res> {
  _$CategoryExpansionDataCopyWithImpl(this._self, this._then);

  final CategoryExpansionData _self;
  final $Res Function(CategoryExpansionData) _then;

/// Create a copy of CategoryExpansionData
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? categoryId = null,Object? context = null,Object? isExpanded = null,Object? usageCount = null,Object? lastUsed = freezed,Object? lastToggled = freezed,Object? isUserPreference = null,Object? isPinned = null,Object? metadata = freezed,}) {
  return _then(CategoryExpansionData(
categoryId: null == categoryId ? _self.categoryId : categoryId // ignore: cast_nullable_to_non_nullable
as String,context: null == context ? _self.context : context // ignore: cast_nullable_to_non_nullable
as ExpansionContext,isExpanded: null == isExpanded ? _self.isExpanded : isExpanded // ignore: cast_nullable_to_non_nullable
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


/// Adds pattern-matching-related methods to [CategoryExpansionData].
extension CategoryExpansionDataPatterns on CategoryExpansionData {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _CategoryExpansionData value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _CategoryExpansionData() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _CategoryExpansionData value)  $default,){
final _that = this;
switch (_that) {
case _CategoryExpansionData():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _CategoryExpansionData value)?  $default,){
final _that = this;
switch (_that) {
case _CategoryExpansionData() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String categoryId,  ExpansionContext context,  bool isExpanded,  int usageCount,  DateTime? lastUsed,  DateTime? lastToggled,  bool isUserPreference,  bool isPinned,  Map<String, dynamic>? metadata)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _CategoryExpansionData() when $default != null:
return $default(_that.categoryId,_that.context,_that.isExpanded,_that.usageCount,_that.lastUsed,_that.lastToggled,_that.isUserPreference,_that.isPinned,_that.metadata);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String categoryId,  ExpansionContext context,  bool isExpanded,  int usageCount,  DateTime? lastUsed,  DateTime? lastToggled,  bool isUserPreference,  bool isPinned,  Map<String, dynamic>? metadata)  $default,) {final _that = this;
switch (_that) {
case _CategoryExpansionData():
return $default(_that.categoryId,_that.context,_that.isExpanded,_that.usageCount,_that.lastUsed,_that.lastToggled,_that.isUserPreference,_that.isPinned,_that.metadata);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String categoryId,  ExpansionContext context,  bool isExpanded,  int usageCount,  DateTime? lastUsed,  DateTime? lastToggled,  bool isUserPreference,  bool isPinned,  Map<String, dynamic>? metadata)?  $default,) {final _that = this;
switch (_that) {
case _CategoryExpansionData() when $default != null:
return $default(_that.categoryId,_that.context,_that.isExpanded,_that.usageCount,_that.lastUsed,_that.lastToggled,_that.isUserPreference,_that.isPinned,_that.metadata);case _:
  return null;

}
}

}

/// @nodoc


class _CategoryExpansionData extends CategoryExpansionData {
  const _CategoryExpansionData({required this.categoryId, required this.context, this.isExpanded = false, this.usageCount = 0, this.lastUsed, this.lastToggled, this.isUserPreference = false, this.isPinned = false,  Map<String, dynamic>? metadata}): _metadata = metadata,super._();
  

@override final  String categoryId;
@override final  ExpansionContext context;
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


/// Create a copy of CategoryExpansionData
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CategoryExpansionDataCopyWith<_CategoryExpansionData> get copyWith => __$CategoryExpansionDataCopyWithImpl<_CategoryExpansionData>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _CategoryExpansionData&&(identical(other.categoryId, categoryId) || other.categoryId == categoryId)&&(identical(other.context, context) || other.context == context)&&(identical(other.isExpanded, isExpanded) || other.isExpanded == isExpanded)&&(identical(other.usageCount, usageCount) || other.usageCount == usageCount)&&(identical(other.lastUsed, lastUsed) || other.lastUsed == lastUsed)&&(identical(other.lastToggled, lastToggled) || other.lastToggled == lastToggled)&&(identical(other.isUserPreference, isUserPreference) || other.isUserPreference == isUserPreference)&&(identical(other.isPinned, isPinned) || other.isPinned == isPinned)&&const DeepCollectionEquality().equals(other.metadata, _metadata));
}


@override
int get hashCode {
    return Object.hash(runtimeType,categoryId,context,isExpanded,usageCount,lastUsed,lastToggled,isUserPreference,isPinned,const DeepCollectionEquality().hash(_metadata));
}

@override
String toString() {
    return 'CategoryExpansionData(categoryId: $categoryId, context: $context, isExpanded: $isExpanded, usageCount: $usageCount, lastUsed: $lastUsed, lastToggled: $lastToggled, isUserPreference: $isUserPreference, isPinned: $isPinned, metadata: $metadata)';
}


}

/// @nodoc
abstract mixin class _$CategoryExpansionDataCopyWith<$Res> implements $CategoryExpansionDataCopyWith<$Res> {
  factory _$CategoryExpansionDataCopyWith(_CategoryExpansionData value, $Res Function(_CategoryExpansionData) _then) = __$CategoryExpansionDataCopyWithImpl;
@override @useResult
$Res call({
 String categoryId, ExpansionContext context, bool isExpanded, int usageCount, DateTime? lastUsed, DateTime? lastToggled, bool isUserPreference, bool isPinned, Map<String, dynamic>? metadata
});




}
/// @nodoc
class __$CategoryExpansionDataCopyWithImpl<$Res>
    implements _$CategoryExpansionDataCopyWith<$Res> {
  __$CategoryExpansionDataCopyWithImpl(this._self, this._then);

  final _CategoryExpansionData _self;
  final $Res Function(_CategoryExpansionData) _then;

/// Create a copy of CategoryExpansionData
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? categoryId = null,Object? context = null,Object? isExpanded = null,Object? usageCount = null,Object? lastUsed = freezed,Object? lastToggled = freezed,Object? isUserPreference = null,Object? isPinned = null,Object? metadata = freezed,}) {
  return _then(_CategoryExpansionData(
categoryId: null == categoryId ? _self.categoryId : categoryId // ignore: cast_nullable_to_non_nullable
as String,context: null == context ? _self.context : context // ignore: cast_nullable_to_non_nullable
as ExpansionContext,isExpanded: null == isExpanded ? _self.isExpanded : isExpanded // ignore: cast_nullable_to_non_nullable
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
mixin _$CategoryExpansionState {

 Map<String, CategoryExpansionData> get expansions; bool get isLoading; String? get lastError; List<String> get smartSuggestions; DateTime? get lastSync;
/// Create a copy of CategoryExpansionState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CategoryExpansionStateCopyWith<CategoryExpansionState> get copyWith => _$CategoryExpansionStateCopyWithImpl<CategoryExpansionState>(this as CategoryExpansionState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as CategoryExpansionState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CategoryExpansionState&&const DeepCollectionEquality().equals(other.expansions, _this.expansions)&&(identical(other.isLoading, _this.isLoading) || other.isLoading == _this.isLoading)&&(identical(other.lastError, _this.lastError) || other.lastError == _this.lastError)&&const DeepCollectionEquality().equals(other.smartSuggestions, _this.smartSuggestions)&&(identical(other.lastSync, _this.lastSync) || other.lastSync == _this.lastSync));
}


@override
int get hashCode {
  final _this = this as CategoryExpansionState;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.expansions),_this.isLoading,_this.lastError,const DeepCollectionEquality().hash(_this.smartSuggestions),_this.lastSync);
}

@override
String toString() {
  final _this = this as CategoryExpansionState;
  return 'CategoryExpansionState(expansions: ${_this.expansions}, isLoading: ${_this.isLoading}, lastError: ${_this.lastError}, smartSuggestions: ${_this.smartSuggestions}, lastSync: ${_this.lastSync})';
}


}

/// @nodoc
abstract mixin class $CategoryExpansionStateCopyWith<$Res>  {
  factory $CategoryExpansionStateCopyWith(CategoryExpansionState value, $Res Function(CategoryExpansionState) _then) = _$CategoryExpansionStateCopyWithImpl;
@useResult
$Res call({
 Map<String, CategoryExpansionData> expansions, bool isLoading, String? lastError, List<String> smartSuggestions, DateTime? lastSync
});




}
/// @nodoc
class _$CategoryExpansionStateCopyWithImpl<$Res>
    implements $CategoryExpansionStateCopyWith<$Res> {
  _$CategoryExpansionStateCopyWithImpl(this._self, this._then);

  final CategoryExpansionState _self;
  final $Res Function(CategoryExpansionState) _then;

/// Create a copy of CategoryExpansionState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? expansions = null,Object? isLoading = null,Object? lastError = freezed,Object? smartSuggestions = null,Object? lastSync = freezed,}) {
  return _then(CategoryExpansionState(
expansions: null == expansions ? _self.expansions : expansions // ignore: cast_nullable_to_non_nullable
as Map<String, CategoryExpansionData>,isLoading: null == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool,lastError: freezed == lastError ? _self.lastError : lastError // ignore: cast_nullable_to_non_nullable
as String?,smartSuggestions: null == smartSuggestions ? _self.smartSuggestions : smartSuggestions // ignore: cast_nullable_to_non_nullable
as List<String>,lastSync: freezed == lastSync ? _self.lastSync : lastSync // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}

}


/// Adds pattern-matching-related methods to [CategoryExpansionState].
extension CategoryExpansionStatePatterns on CategoryExpansionState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _CategoryExpansionState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _CategoryExpansionState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _CategoryExpansionState value)  $default,){
final _that = this;
switch (_that) {
case _CategoryExpansionState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _CategoryExpansionState value)?  $default,){
final _that = this;
switch (_that) {
case _CategoryExpansionState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( Map<String, CategoryExpansionData> expansions,  bool isLoading,  String? lastError,  List<String> smartSuggestions,  DateTime? lastSync)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _CategoryExpansionState() when $default != null:
return $default(_that.expansions,_that.isLoading,_that.lastError,_that.smartSuggestions,_that.lastSync);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( Map<String, CategoryExpansionData> expansions,  bool isLoading,  String? lastError,  List<String> smartSuggestions,  DateTime? lastSync)  $default,) {final _that = this;
switch (_that) {
case _CategoryExpansionState():
return $default(_that.expansions,_that.isLoading,_that.lastError,_that.smartSuggestions,_that.lastSync);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( Map<String, CategoryExpansionData> expansions,  bool isLoading,  String? lastError,  List<String> smartSuggestions,  DateTime? lastSync)?  $default,) {final _that = this;
switch (_that) {
case _CategoryExpansionState() when $default != null:
return $default(_that.expansions,_that.isLoading,_that.lastError,_that.smartSuggestions,_that.lastSync);case _:
  return null;

}
}

}

/// @nodoc


class _CategoryExpansionState extends CategoryExpansionState {
  const _CategoryExpansionState({ Map<String, CategoryExpansionData> expansions = const <String, CategoryExpansionData>{}, this.isLoading = false, this.lastError,  List<String> smartSuggestions = const <String>[], this.lastSync}): _expansions = expansions,_smartSuggestions = smartSuggestions,super._();
  

 final  Map<String, CategoryExpansionData> _expansions;
@override@JsonKey() Map<String, CategoryExpansionData> get expansions {
  if (_expansions is EqualUnmodifiableMapView) return _expansions;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_expansions);
}

@override@JsonKey() final  bool isLoading;
@override final  String? lastError;
 final  List<String> _smartSuggestions;
@override@JsonKey() List<String> get smartSuggestions {
  if (_smartSuggestions is EqualUnmodifiableListView) return _smartSuggestions;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_smartSuggestions);
}

@override final  DateTime? lastSync;

/// Create a copy of CategoryExpansionState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CategoryExpansionStateCopyWith<_CategoryExpansionState> get copyWith => __$CategoryExpansionStateCopyWithImpl<_CategoryExpansionState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _CategoryExpansionState&&const DeepCollectionEquality().equals(other.expansions, _expansions)&&(identical(other.isLoading, isLoading) || other.isLoading == isLoading)&&(identical(other.lastError, lastError) || other.lastError == lastError)&&const DeepCollectionEquality().equals(other.smartSuggestions, _smartSuggestions)&&(identical(other.lastSync, lastSync) || other.lastSync == lastSync));
}


@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_expansions),isLoading,lastError,const DeepCollectionEquality().hash(_smartSuggestions),lastSync);
}

@override
String toString() {
    return 'CategoryExpansionState(expansions: $expansions, isLoading: $isLoading, lastError: $lastError, smartSuggestions: $smartSuggestions, lastSync: $lastSync)';
}


}

/// @nodoc
abstract mixin class _$CategoryExpansionStateCopyWith<$Res> implements $CategoryExpansionStateCopyWith<$Res> {
  factory _$CategoryExpansionStateCopyWith(_CategoryExpansionState value, $Res Function(_CategoryExpansionState) _then) = __$CategoryExpansionStateCopyWithImpl;
@override @useResult
$Res call({
 Map<String, CategoryExpansionData> expansions, bool isLoading, String? lastError, List<String> smartSuggestions, DateTime? lastSync
});




}
/// @nodoc
class __$CategoryExpansionStateCopyWithImpl<$Res>
    implements _$CategoryExpansionStateCopyWith<$Res> {
  __$CategoryExpansionStateCopyWithImpl(this._self, this._then);

  final _CategoryExpansionState _self;
  final $Res Function(_CategoryExpansionState) _then;

/// Create a copy of CategoryExpansionState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? expansions = null,Object? isLoading = null,Object? lastError = freezed,Object? smartSuggestions = null,Object? lastSync = freezed,}) {
  return _then(_CategoryExpansionState(
expansions: null == expansions ? _self._expansions : expansions // ignore: cast_nullable_to_non_nullable
as Map<String, CategoryExpansionData>,isLoading: null == isLoading ? _self.isLoading : isLoading // ignore: cast_nullable_to_non_nullable
as bool,lastError: freezed == lastError ? _self.lastError : lastError // ignore: cast_nullable_to_non_nullable
as String?,smartSuggestions: null == smartSuggestions ? _self._smartSuggestions : smartSuggestions // ignore: cast_nullable_to_non_nullable
as List<String>,lastSync: freezed == lastSync ? _self.lastSync : lastSync // ignore: cast_nullable_to_non_nullable
as DateTime?,
  ));
}


}

// dart format on
