// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'notification.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$InboxNotification {

@JsonKey(name: '\$id') String get id; String get userId; String get title; String? get body; NotificationType get type; NotificationCategory get category;/// Optional extra payload (typically JSON-encoded string).
///
/// NOTE: This is intentionally NOT named `data` because some legacy rows
/// use the top-level `data` key internally.
 String? get payload; bool get read; bool get dismissed; bool get dismissable; String? get actionUrl; String? get expiresAt; String? get messageId;@JsonKey(name: '\$createdAt') String get createdAt;@JsonKey(name: '\$updatedAt') String get updatedAt;
/// Create a copy of InboxNotification
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$InboxNotificationCopyWith<InboxNotification> get copyWith => _$InboxNotificationCopyWithImpl<InboxNotification>(this as InboxNotification, _$identity);

  /// Serializes this InboxNotification to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as InboxNotification;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is InboxNotification&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.userId, _this.userId) || other.userId == _this.userId)&&(identical(other.title, _this.title) || other.title == _this.title)&&(identical(other.body, _this.body) || other.body == _this.body)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.category, _this.category) || other.category == _this.category)&&(identical(other.payload, _this.payload) || other.payload == _this.payload)&&(identical(other.read, _this.read) || other.read == _this.read)&&(identical(other.dismissed, _this.dismissed) || other.dismissed == _this.dismissed)&&(identical(other.dismissable, _this.dismissable) || other.dismissable == _this.dismissable)&&(identical(other.actionUrl, _this.actionUrl) || other.actionUrl == _this.actionUrl)&&(identical(other.expiresAt, _this.expiresAt) || other.expiresAt == _this.expiresAt)&&(identical(other.messageId, _this.messageId) || other.messageId == _this.messageId)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as InboxNotification;
  return Object.hash(runtimeType,_this.id,_this.userId,_this.title,_this.body,_this.type,_this.category,_this.payload,_this.read,_this.dismissed,_this.dismissable,_this.actionUrl,_this.expiresAt,_this.messageId,_this.createdAt,_this.updatedAt);
}

@override
String toString() {
  final _this = this as InboxNotification;
  return 'InboxNotification(id: ${_this.id}, userId: ${_this.userId}, title: ${_this.title}, body: ${_this.body}, type: ${_this.type}, category: ${_this.category}, payload: ${_this.payload}, read: ${_this.read}, dismissed: ${_this.dismissed}, dismissable: ${_this.dismissable}, actionUrl: ${_this.actionUrl}, expiresAt: ${_this.expiresAt}, messageId: ${_this.messageId}, createdAt: ${_this.createdAt}, updatedAt: ${_this.updatedAt})';
}


}

/// @nodoc
abstract mixin class $InboxNotificationCopyWith<$Res>  {
  factory $InboxNotificationCopyWith(InboxNotification value, $Res Function(InboxNotification) _then) = _$InboxNotificationCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: '\$id') String id, String userId, String title, String? body, NotificationType type, NotificationCategory category, String? payload, bool read, bool dismissed, bool dismissable, String? actionUrl, String? expiresAt, String? messageId,@JsonKey(name: '\$createdAt') String createdAt,@JsonKey(name: '\$updatedAt') String updatedAt
});




}
/// @nodoc
class _$InboxNotificationCopyWithImpl<$Res>
    implements $InboxNotificationCopyWith<$Res> {
  _$InboxNotificationCopyWithImpl(this._self, this._then);

  final InboxNotification _self;
  final $Res Function(InboxNotification) _then;

/// Create a copy of InboxNotification
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? userId = null,Object? title = null,Object? body = freezed,Object? type = null,Object? category = null,Object? payload = freezed,Object? read = null,Object? dismissed = null,Object? dismissable = null,Object? actionUrl = freezed,Object? expiresAt = freezed,Object? messageId = freezed,Object? createdAt = null,Object? updatedAt = null,}) {
  return _then(InboxNotification(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,body: freezed == body ? _self.body : body // ignore: cast_nullable_to_non_nullable
as String?,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as NotificationType,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as NotificationCategory,payload: freezed == payload ? _self.payload : payload // ignore: cast_nullable_to_non_nullable
as String?,read: null == read ? _self.read : read // ignore: cast_nullable_to_non_nullable
as bool,dismissed: null == dismissed ? _self.dismissed : dismissed // ignore: cast_nullable_to_non_nullable
as bool,dismissable: null == dismissable ? _self.dismissable : dismissable // ignore: cast_nullable_to_non_nullable
as bool,actionUrl: freezed == actionUrl ? _self.actionUrl : actionUrl // ignore: cast_nullable_to_non_nullable
as String?,expiresAt: freezed == expiresAt ? _self.expiresAt : expiresAt // ignore: cast_nullable_to_non_nullable
as String?,messageId: freezed == messageId ? _self.messageId : messageId // ignore: cast_nullable_to_non_nullable
as String?,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as String,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [InboxNotification].
extension InboxNotificationPatterns on InboxNotification {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _InboxNotification value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _InboxNotification() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _InboxNotification value)  $default,){
final _that = this;
switch (_that) {
case _InboxNotification():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _InboxNotification value)?  $default,){
final _that = this;
switch (_that) {
case _InboxNotification() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: '\$id')  String id,  String userId,  String title,  String? body,  NotificationType type,  NotificationCategory category,  String? payload,  bool read,  bool dismissed,  bool dismissable,  String? actionUrl,  String? expiresAt,  String? messageId, @JsonKey(name: '\$createdAt')  String createdAt, @JsonKey(name: '\$updatedAt')  String updatedAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _InboxNotification() when $default != null:
return $default(_that.id,_that.userId,_that.title,_that.body,_that.type,_that.category,_that.payload,_that.read,_that.dismissed,_that.dismissable,_that.actionUrl,_that.expiresAt,_that.messageId,_that.createdAt,_that.updatedAt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: '\$id')  String id,  String userId,  String title,  String? body,  NotificationType type,  NotificationCategory category,  String? payload,  bool read,  bool dismissed,  bool dismissable,  String? actionUrl,  String? expiresAt,  String? messageId, @JsonKey(name: '\$createdAt')  String createdAt, @JsonKey(name: '\$updatedAt')  String updatedAt)  $default,) {final _that = this;
switch (_that) {
case _InboxNotification():
return $default(_that.id,_that.userId,_that.title,_that.body,_that.type,_that.category,_that.payload,_that.read,_that.dismissed,_that.dismissable,_that.actionUrl,_that.expiresAt,_that.messageId,_that.createdAt,_that.updatedAt);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: '\$id')  String id,  String userId,  String title,  String? body,  NotificationType type,  NotificationCategory category,  String? payload,  bool read,  bool dismissed,  bool dismissable,  String? actionUrl,  String? expiresAt,  String? messageId, @JsonKey(name: '\$createdAt')  String createdAt, @JsonKey(name: '\$updatedAt')  String updatedAt)?  $default,) {final _that = this;
switch (_that) {
case _InboxNotification() when $default != null:
return $default(_that.id,_that.userId,_that.title,_that.body,_that.type,_that.category,_that.payload,_that.read,_that.dismissed,_that.dismissable,_that.actionUrl,_that.expiresAt,_that.messageId,_that.createdAt,_that.updatedAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _InboxNotification extends InboxNotification {
  const _InboxNotification({@JsonKey(name: '\$id') required this.id, required this.userId, required this.title, this.body, this.type = NotificationType.inApp, this.category = NotificationCategory.assistant, this.payload, this.read = false, this.dismissed = false, this.dismissable = true, this.actionUrl, this.expiresAt, this.messageId, @JsonKey(name: '\$createdAt') required this.createdAt, @JsonKey(name: '\$updatedAt') required this.updatedAt}): super._();
  factory _InboxNotification.fromJson(Map<String, dynamic> json) => _$InboxNotificationFromJson(json);

@override@JsonKey(name: '\$id') final  String id;
@override final  String userId;
@override final  String title;
@override final  String? body;
@override@JsonKey() final  NotificationType type;
@override@JsonKey() final  NotificationCategory category;
/// Optional extra payload (typically JSON-encoded string).
///
/// NOTE: This is intentionally NOT named `data` because some legacy rows
/// use the top-level `data` key internally.
@override final  String? payload;
@override@JsonKey() final  bool read;
@override@JsonKey() final  bool dismissed;
@override@JsonKey() final  bool dismissable;
@override final  String? actionUrl;
@override final  String? expiresAt;
@override final  String? messageId;
@override@JsonKey(name: '\$createdAt') final  String createdAt;
@override@JsonKey(name: '\$updatedAt') final  String updatedAt;

/// Create a copy of InboxNotification
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$InboxNotificationCopyWith<_InboxNotification> get copyWith => __$InboxNotificationCopyWithImpl<_InboxNotification>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$InboxNotificationToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _InboxNotification&&(identical(other.id, id) || other.id == id)&&(identical(other.userId, userId) || other.userId == userId)&&(identical(other.title, title) || other.title == title)&&(identical(other.body, body) || other.body == body)&&(identical(other.type, type) || other.type == type)&&(identical(other.category, category) || other.category == category)&&(identical(other.payload, payload) || other.payload == payload)&&(identical(other.read, read) || other.read == read)&&(identical(other.dismissed, dismissed) || other.dismissed == dismissed)&&(identical(other.dismissable, dismissable) || other.dismissable == dismissable)&&(identical(other.actionUrl, actionUrl) || other.actionUrl == actionUrl)&&(identical(other.expiresAt, expiresAt) || other.expiresAt == expiresAt)&&(identical(other.messageId, messageId) || other.messageId == messageId)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,userId,title,body,type,category,payload,read,dismissed,dismissable,actionUrl,expiresAt,messageId,createdAt,updatedAt);
}

@override
String toString() {
    return 'InboxNotification(id: $id, userId: $userId, title: $title, body: $body, type: $type, category: $category, payload: $payload, read: $read, dismissed: $dismissed, dismissable: $dismissable, actionUrl: $actionUrl, expiresAt: $expiresAt, messageId: $messageId, createdAt: $createdAt, updatedAt: $updatedAt)';
}


}

/// @nodoc
abstract mixin class _$InboxNotificationCopyWith<$Res> implements $InboxNotificationCopyWith<$Res> {
  factory _$InboxNotificationCopyWith(_InboxNotification value, $Res Function(_InboxNotification) _then) = __$InboxNotificationCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: '\$id') String id, String userId, String title, String? body, NotificationType type, NotificationCategory category, String? payload, bool read, bool dismissed, bool dismissable, String? actionUrl, String? expiresAt, String? messageId,@JsonKey(name: '\$createdAt') String createdAt,@JsonKey(name: '\$updatedAt') String updatedAt
});




}
/// @nodoc
class __$InboxNotificationCopyWithImpl<$Res>
    implements _$InboxNotificationCopyWith<$Res> {
  __$InboxNotificationCopyWithImpl(this._self, this._then);

  final _InboxNotification _self;
  final $Res Function(_InboxNotification) _then;

/// Create a copy of InboxNotification
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? userId = null,Object? title = null,Object? body = freezed,Object? type = null,Object? category = null,Object? payload = freezed,Object? read = null,Object? dismissed = null,Object? dismissable = null,Object? actionUrl = freezed,Object? expiresAt = freezed,Object? messageId = freezed,Object? createdAt = null,Object? updatedAt = null,}) {
  return _then(_InboxNotification(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,userId: null == userId ? _self.userId : userId // ignore: cast_nullable_to_non_nullable
as String,title: null == title ? _self.title : title // ignore: cast_nullable_to_non_nullable
as String,body: freezed == body ? _self.body : body // ignore: cast_nullable_to_non_nullable
as String?,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as NotificationType,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as NotificationCategory,payload: freezed == payload ? _self.payload : payload // ignore: cast_nullable_to_non_nullable
as String?,read: null == read ? _self.read : read // ignore: cast_nullable_to_non_nullable
as bool,dismissed: null == dismissed ? _self.dismissed : dismissed // ignore: cast_nullable_to_non_nullable
as bool,dismissable: null == dismissable ? _self.dismissable : dismissable // ignore: cast_nullable_to_non_nullable
as bool,actionUrl: freezed == actionUrl ? _self.actionUrl : actionUrl // ignore: cast_nullable_to_non_nullable
as String?,expiresAt: freezed == expiresAt ? _self.expiresAt : expiresAt // ignore: cast_nullable_to_non_nullable
as String?,messageId: freezed == messageId ? _self.messageId : messageId // ignore: cast_nullable_to_non_nullable
as String?,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as String,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
