// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'notification.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_InboxNotification _$InboxNotificationFromJson(Map<String, dynamic> json) =>
    _InboxNotification(
      id: json[r'$id'] as String,
      userId: json['userId'] as String,
      title: json['title'] as String,
      body: json['body'] as String?,
      type:
          $enumDecodeNullable(_$NotificationTypeEnumMap, json['type']) ??
          NotificationType.inApp,
      category:
          $enumDecodeNullable(
            _$NotificationCategoryEnumMap,
            json['category'],
          ) ??
          NotificationCategory.assistant,
      payload: json['payload'] as String?,
      read: json['read'] as bool? ?? false,
      dismissed: json['dismissed'] as bool? ?? false,
      dismissable: json['dismissable'] as bool? ?? true,
      actionUrl: json['actionUrl'] as String?,
      expiresAt: json['expiresAt'] as String?,
      messageId: json['messageId'] as String?,
      createdAt: json[r'$createdAt'] as String,
      updatedAt: json[r'$updatedAt'] as String,
    );

Map<String, dynamic> _$InboxNotificationToJson(_InboxNotification instance) =>
    <String, dynamic>{
      r'$id': instance.id,
      'userId': instance.userId,
      'title': instance.title,
      'body': instance.body,
      'type': _$NotificationTypeEnumMap[instance.type]!,
      'category': _$NotificationCategoryEnumMap[instance.category]!,
      'payload': instance.payload,
      'read': instance.read,
      'dismissed': instance.dismissed,
      'dismissable': instance.dismissable,
      'actionUrl': instance.actionUrl,
      'expiresAt': instance.expiresAt,
      'messageId': instance.messageId,
      r'$createdAt': instance.createdAt,
      r'$updatedAt': instance.updatedAt,
    };

const _$NotificationTypeEnumMap = {
  NotificationType.push: 'push',
  NotificationType.inApp: 'in_app',
  NotificationType.toast: 'toast',
  NotificationType.action: 'action',
};

const _$NotificationCategoryEnumMap = {
  NotificationCategory.device: 'device',
  NotificationCategory.game: 'game',
  NotificationCategory.assistant: 'assistant',
  NotificationCategory.social: 'social',
  NotificationCategory.challenge: 'challenge',
  NotificationCategory.challengeAccepted: 'challenge_accepted',
  NotificationCategory.challengeTurn: 'challenge_turn',
  NotificationCategory.challengeResult: 'challenge_result',
  NotificationCategory.challengeDeclined: 'challenge_declined',
  NotificationCategory.store: 'store',
  NotificationCategory.app: 'app',
  NotificationCategory.programRun: 'program_run',
};
