import 'package:noa/services/messaging/app_message_channel.dart';

/// Normalized app message — identical shape regardless of FCM or WebSocket.
class AppMessage {
  final AppMessageChannel channel;
  final String type;
  final String? category;
  final Map<String, dynamic> raw;
  final Map<String, dynamic> flat;
  final bool silent;
  final String? title;
  final String? body;
  final String? messageId;

  const AppMessage({
    required this.channel,
    required this.type,
    required this.raw,
    required this.flat,
    this.category,
    this.silent = false,
    this.title,
    this.body,
    this.messageId,
  });

  /// Rebuild with a normalized flat map (e.g. after type alias).
  AppMessage copyWithFlat(Map<String, dynamic> flat) {
    return AppMessage(
      channel: channel,
      type: flat['type'] as String? ?? type,
      category: flat['category'] as String? ?? category,
      raw: raw,
      flat: flat,
      silent: silent,
      title: title,
      body: body,
      messageId: messageId,
    );
  }
}
