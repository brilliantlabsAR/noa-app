// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'avatar_source.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
AvatarSource _$AvatarSourceFromJson(
  Map<String, dynamic> json
) {
        switch (json['runtimeType']) {
                  case 'storageFile':
          return StorageFileAvatarSource.fromJson(
            json
          );
                case 'url':
          return UrlAvatarSource.fromJson(
            json
          );
                case 'bytes':
          return BytesAvatarSource.fromJson(
            json
          );
                case 'asset':
          return AssetAvatarSource.fromJson(
            json
          );
        
          default:
            throw CheckedFromJsonException(
  json,
  'runtimeType',
  'AvatarSource',
  'Invalid union type "${json['runtimeType']}"!'
);
        }
      
}

/// @nodoc
mixin _$AvatarSource {



  /// Serializes this AvatarSource to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is AvatarSource);
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'AvatarSource()';
}


}

/// @nodoc
class $AvatarSourceCopyWith<$Res>  {
$AvatarSourceCopyWith(AvatarSource _, $Res Function(AvatarSource) __);
}


/// Adds pattern-matching-related methods to [AvatarSource].
extension AvatarSourcePatterns on AvatarSource {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( StorageFileAvatarSource value)?  storageFile,TResult Function( UrlAvatarSource value)?  url,TResult Function( BytesAvatarSource value)?  bytes,TResult Function( AssetAvatarSource value)?  asset,required TResult orElse(),}){
final _that = this;
switch (_that) {
case StorageFileAvatarSource() when storageFile != null:
return storageFile(_that);case UrlAvatarSource() when url != null:
return url(_that);case BytesAvatarSource() when bytes != null:
return bytes(_that);case AssetAvatarSource() when asset != null:
return asset(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( StorageFileAvatarSource value)  storageFile,required TResult Function( UrlAvatarSource value)  url,required TResult Function( BytesAvatarSource value)  bytes,required TResult Function( AssetAvatarSource value)  asset,}){
final _that = this;
switch (_that) {
case StorageFileAvatarSource():
return storageFile(_that);case UrlAvatarSource():
return url(_that);case BytesAvatarSource():
return bytes(_that);case AssetAvatarSource():
return asset(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( StorageFileAvatarSource value)?  storageFile,TResult? Function( UrlAvatarSource value)?  url,TResult? Function( BytesAvatarSource value)?  bytes,TResult? Function( AssetAvatarSource value)?  asset,}){
final _that = this;
switch (_that) {
case StorageFileAvatarSource() when storageFile != null:
return storageFile(_that);case UrlAvatarSource() when url != null:
return url(_that);case BytesAvatarSource() when bytes != null:
return bytes(_that);case AssetAvatarSource() when asset != null:
return asset(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String bucketId,  String fileId)?  storageFile,TResult Function( String url)?  url,TResult Function(@Uint8ListConverter()  Uint8List bytes)?  bytes,TResult Function( String assetPath)?  asset,required TResult orElse(),}) {final _that = this;
switch (_that) {
case StorageFileAvatarSource() when storageFile != null:
return storageFile(_that.bucketId,_that.fileId);case UrlAvatarSource() when url != null:
return url(_that.url);case BytesAvatarSource() when bytes != null:
return bytes(_that.bytes);case AssetAvatarSource() when asset != null:
return asset(_that.assetPath);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String bucketId,  String fileId)  storageFile,required TResult Function( String url)  url,required TResult Function(@Uint8ListConverter()  Uint8List bytes)  bytes,required TResult Function( String assetPath)  asset,}) {final _that = this;
switch (_that) {
case StorageFileAvatarSource():
return storageFile(_that.bucketId,_that.fileId);case UrlAvatarSource():
return url(_that.url);case BytesAvatarSource():
return bytes(_that.bytes);case AssetAvatarSource():
return asset(_that.assetPath);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String bucketId,  String fileId)?  storageFile,TResult? Function( String url)?  url,TResult? Function(@Uint8ListConverter()  Uint8List bytes)?  bytes,TResult? Function( String assetPath)?  asset,}) {final _that = this;
switch (_that) {
case StorageFileAvatarSource() when storageFile != null:
return storageFile(_that.bucketId,_that.fileId);case UrlAvatarSource() when url != null:
return url(_that.url);case BytesAvatarSource() when bytes != null:
return bytes(_that.bytes);case AssetAvatarSource() when asset != null:
return asset(_that.assetPath);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class StorageFileAvatarSource implements AvatarSource {
  const StorageFileAvatarSource({required this.bucketId, required this.fileId,  String? $type}): $type = $type ?? 'storageFile';
  factory StorageFileAvatarSource.fromJson(Map<String, dynamic> json) => _$StorageFileAvatarSourceFromJson(json);

 final  String bucketId;
 final  String fileId;

@JsonKey(name: 'runtimeType')
final String $type;


/// Create a copy of AvatarSource
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$StorageFileAvatarSourceCopyWith<StorageFileAvatarSource> get copyWith => _$StorageFileAvatarSourceCopyWithImpl<StorageFileAvatarSource>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$StorageFileAvatarSourceToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is StorageFileAvatarSource&&(identical(other.bucketId, bucketId) || other.bucketId == bucketId)&&(identical(other.fileId, fileId) || other.fileId == fileId));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,bucketId,fileId);
}

@override
String toString() {
    return 'AvatarSource.storageFile(bucketId: $bucketId, fileId: $fileId)';
}


}

/// @nodoc
abstract mixin class $StorageFileAvatarSourceCopyWith<$Res> implements $AvatarSourceCopyWith<$Res> {
  factory $StorageFileAvatarSourceCopyWith(StorageFileAvatarSource value, $Res Function(StorageFileAvatarSource) _then) = _$StorageFileAvatarSourceCopyWithImpl;
@useResult
$Res call({
 String bucketId, String fileId
});




}
/// @nodoc
class _$StorageFileAvatarSourceCopyWithImpl<$Res>
    implements $StorageFileAvatarSourceCopyWith<$Res> {
  _$StorageFileAvatarSourceCopyWithImpl(this._self, this._then);

  final StorageFileAvatarSource _self;
  final $Res Function(StorageFileAvatarSource) _then;

/// Create a copy of AvatarSource
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? bucketId = null,Object? fileId = null,}) {
  return _then(StorageFileAvatarSource(
bucketId: null == bucketId ? _self.bucketId : bucketId // ignore: cast_nullable_to_non_nullable
as String,fileId: null == fileId ? _self.fileId : fileId // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
@JsonSerializable()

class UrlAvatarSource implements AvatarSource {
  const UrlAvatarSource(this.url, { String? $type}): $type = $type ?? 'url';
  factory UrlAvatarSource.fromJson(Map<String, dynamic> json) => _$UrlAvatarSourceFromJson(json);

 final  String url;

@JsonKey(name: 'runtimeType')
final String $type;


/// Create a copy of AvatarSource
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$UrlAvatarSourceCopyWith<UrlAvatarSource> get copyWith => _$UrlAvatarSourceCopyWithImpl<UrlAvatarSource>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$UrlAvatarSourceToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is UrlAvatarSource&&(identical(other.url, url) || other.url == url));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,url);
}

@override
String toString() {
    return 'AvatarSource.url(url: $url)';
}


}

/// @nodoc
abstract mixin class $UrlAvatarSourceCopyWith<$Res> implements $AvatarSourceCopyWith<$Res> {
  factory $UrlAvatarSourceCopyWith(UrlAvatarSource value, $Res Function(UrlAvatarSource) _then) = _$UrlAvatarSourceCopyWithImpl;
@useResult
$Res call({
 String url
});




}
/// @nodoc
class _$UrlAvatarSourceCopyWithImpl<$Res>
    implements $UrlAvatarSourceCopyWith<$Res> {
  _$UrlAvatarSourceCopyWithImpl(this._self, this._then);

  final UrlAvatarSource _self;
  final $Res Function(UrlAvatarSource) _then;

/// Create a copy of AvatarSource
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? url = null,}) {
  return _then(UrlAvatarSource(
null == url ? _self.url : url // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
@JsonSerializable()

class BytesAvatarSource implements AvatarSource {
  const BytesAvatarSource(@Uint8ListConverter() this.bytes, { String? $type}): $type = $type ?? 'bytes';
  factory BytesAvatarSource.fromJson(Map<String, dynamic> json) => _$BytesAvatarSourceFromJson(json);

@Uint8ListConverter() final  Uint8List bytes;

@JsonKey(name: 'runtimeType')
final String $type;


/// Create a copy of AvatarSource
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BytesAvatarSourceCopyWith<BytesAvatarSource> get copyWith => _$BytesAvatarSourceCopyWithImpl<BytesAvatarSource>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$BytesAvatarSourceToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BytesAvatarSource&&const DeepCollectionEquality().equals(other.bytes, bytes));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(bytes));
}

@override
String toString() {
    return 'AvatarSource.bytes(bytes: $bytes)';
}


}

/// @nodoc
abstract mixin class $BytesAvatarSourceCopyWith<$Res> implements $AvatarSourceCopyWith<$Res> {
  factory $BytesAvatarSourceCopyWith(BytesAvatarSource value, $Res Function(BytesAvatarSource) _then) = _$BytesAvatarSourceCopyWithImpl;
@useResult
$Res call({
@Uint8ListConverter() Uint8List bytes
});




}
/// @nodoc
class _$BytesAvatarSourceCopyWithImpl<$Res>
    implements $BytesAvatarSourceCopyWith<$Res> {
  _$BytesAvatarSourceCopyWithImpl(this._self, this._then);

  final BytesAvatarSource _self;
  final $Res Function(BytesAvatarSource) _then;

/// Create a copy of AvatarSource
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? bytes = null,}) {
  return _then(BytesAvatarSource(
null == bytes ? _self.bytes : bytes // ignore: cast_nullable_to_non_nullable
as Uint8List,
  ));
}


}

/// @nodoc
@JsonSerializable()

class AssetAvatarSource implements AvatarSource {
  const AssetAvatarSource(this.assetPath, { String? $type}): $type = $type ?? 'asset';
  factory AssetAvatarSource.fromJson(Map<String, dynamic> json) => _$AssetAvatarSourceFromJson(json);

 final  String assetPath;

@JsonKey(name: 'runtimeType')
final String $type;


/// Create a copy of AvatarSource
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AssetAvatarSourceCopyWith<AssetAvatarSource> get copyWith => _$AssetAvatarSourceCopyWithImpl<AssetAvatarSource>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$AssetAvatarSourceToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is AssetAvatarSource&&(identical(other.assetPath, assetPath) || other.assetPath == assetPath));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,assetPath);
}

@override
String toString() {
    return 'AvatarSource.asset(assetPath: $assetPath)';
}


}

/// @nodoc
abstract mixin class $AssetAvatarSourceCopyWith<$Res> implements $AvatarSourceCopyWith<$Res> {
  factory $AssetAvatarSourceCopyWith(AssetAvatarSource value, $Res Function(AssetAvatarSource) _then) = _$AssetAvatarSourceCopyWithImpl;
@useResult
$Res call({
 String assetPath
});




}
/// @nodoc
class _$AssetAvatarSourceCopyWithImpl<$Res>
    implements $AssetAvatarSourceCopyWith<$Res> {
  _$AssetAvatarSourceCopyWithImpl(this._self, this._then);

  final AssetAvatarSource _self;
  final $Res Function(AssetAvatarSource) _then;

/// Create a copy of AvatarSource
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? assetPath = null,}) {
  return _then(AssetAvatarSource(
null == assetPath ? _self.assetPath : assetPath // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
