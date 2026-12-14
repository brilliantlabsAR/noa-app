import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:noa/features/notifications/services/notification_parser.dart';
import 'package:noa/services/game/game_inbox_payload.dart';
import 'package:noa/services/messaging/app_message.dart';
import 'package:noa/services/messaging/app_message_channel.dart';
import 'package:noa/core/constants/realtime_types.dart';
import 'package:noa/services/messaging/app_message_type_aliases.dart';

/// Parses FCM and WebSocket envelopes into a unified [AppMessage].
abstract final class AppMessageParser {
  /// Parse a foreground or background FCM data payload.
  static AppMessage? parseFromFcm(
    Map<String, dynamic> data, {
    AppMessageChannel channel = AppMessageChannel.fcmForeground,
    String? title,
    String? body,
    String? messageId,
  }) {
    if (data.isEmpty) {
      return null;
    }
    return _parse(
      data,
      channel: channel,
      title: title,
      body: body,
      messageId: messageId,
    );
  }

  /// Parse `FirebaseMessaging.onMessage` / tap payloads.
  static AppMessage? parseFromRemoteMessage(
    RemoteMessage message, {
    AppMessageChannel channel = AppMessageChannel.fcmForeground,
  }) {
    final data = Map<String, dynamic>.from(message.data);
    if (data.isEmpty) {
      return null;
    }
    return parseFromFcm(
      data,
      channel: channel,
      title: message.notification?.title,
      body: message.notification?.body,
      messageId: message.messageId,
    );
  }

  /// Parse a JSON object received over the realtime WebSocket.
  static AppMessage? parseFromWebSocket(Map<String, dynamic> json) {
    if (json.isEmpty) {
      return null;
    }
    return _parse(json, channel: AppMessageChannel.websocket);
  }

  /// Parse tap payload from local notification JSON.
  static AppMessage? parseFromTapPayload(Map<String, dynamic> data) {
    return parseFromFcm(data, channel: AppMessageChannel.fcmTap);
  }

  /// Flatten + normalize type on a raw envelope (for coordinator delivery).
  static Map<String, dynamic> normalizeRawPayload(Map<String, dynamic> raw) {
    final flat = _buildFlat(raw);
    final normalizedType = normalizeAppMessageType(flat['type'] as String?);
    if (normalizedType.isNotEmpty) {
      flat['type'] = normalizedType;
    }
    return flat;
  }

  static AppMessage? _parse(
    Map<String, dynamic> raw, {
    required AppMessageChannel channel,
    String? title,
    String? body,
    String? messageId,
  }) {
    final flat = _buildFlat(raw);
    var type = normalizeAppMessageType(flat['type'] as String?);
    if (type.isEmpty) {
      type = normalizeAppMessageType(raw['type'] as String?);
    }
    if (type.isEmpty) {
      type = normalizeAppMessageType(
        flat[RealtimePayloadKeys.event] as String? ??
            raw[RealtimePayloadKeys.event] as String?,
      );
    }
    if (type.isEmpty) {
      return null;
    }
    if (isRealtimeControlMessageType(type) &&
        !isRoutableAsyncJobErrorEnvelope(raw) &&
        !isRoutableAsyncJobErrorEnvelope(flat)) {
      return null;
    }

    flat['type'] = type;
    final category = flat['category'] as String? ?? raw['category'] as String?;
    final silent = _isSilent(raw, flat);

    return AppMessage(
      channel: channel,
      type: type,
      category: category,
      raw: Map<String, dynamic>.from(raw),
      flat: flat,
      silent: silent,
      title: title ?? raw['title'] as String?,
      body: body ?? raw['body'] as String?,
      messageId: messageId,
    );
  }

  static Map<String, dynamic> _buildFlat(Map<String, dynamic> raw) {
    return flattenNotificationFcmData(raw);
  }

  static bool _isSilent(Map<String, dynamic> raw, Map<String, dynamic> flat) {
    if (isSilentFcmData(raw)) {
      return true;
    }
    final silent = flat['silent'] ?? raw['silent'];
    if (silent == true || silent == 'true' || silent == '1') {
      return true;
    }
    return false;
  }
}
