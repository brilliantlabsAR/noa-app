import 'dart:convert';

import 'package:noa/core/constants/realtime_types.dart';
import 'package:noa/services/messaging/app_message_type_aliases.dart';

/// Parsed `miniapp.webhook.received` envelope.
///
/// Reads nested `data.payload` from the raw WebSocket object. Flattened FCM
/// maps promote `payload` and would scramble the JSON object.
class MiniappWebhookReceived {
  final String programId;
  final String nodeId;
  final String webhookId;
  final Map<String, dynamic> payload;

  /// noaapi `data.deliveryId`: a new uuid per accepted call.
  /// Two calls of the same webhook now differ; a redelivery of one call
  /// repeats it. Empty on older servers.
  final String deliveryId;

  const MiniappWebhookReceived({
    required this.programId,
    required this.nodeId,
    required this.webhookId,
    required this.payload,
    this.deliveryId = '',
  });

  /// Node output so `{{webhookPayload}}` and dotted paths resolve.
  Map<String, dynamic> toNodeResult() {
    return {
      'payload': payload,
      'webhookId': webhookId,
      'webhookPayload': payload,
      if (deliveryId.isNotEmpty) 'deliveryId': deliveryId,
    };
  }

  /// Largest webhook payload accepted, as JSON characters.
  static const int maxPayloadChars = 128 * 1024;

  static MiniappWebhookReceived? tryParse(Map<String, dynamic> raw) {
    final nested = raw[RealtimePayloadKeys.data];
    final data = nested is Map
        ? Map<String, dynamic>.from(nested)
        : <String, dynamic>{};

    final type = normalizeAppMessageType(
      (raw[RealtimePayloadKeys.type] ??
              data[RealtimePayloadKeys.type] ??
              data[RealtimePayloadKeys.event])
          ?.toString(),
    );
    if (type != RealtimeAppMessageTypes.miniappWebhookReceived) {
      return null;
    }

    final programId =
        (data['programId'] ?? data['program_id'] ?? raw['programId'] ?? '')
            .toString()
            .trim();
    final nodeId = (data['nodeId'] ?? data['node_id'] ?? raw['nodeId'] ?? '')
        .toString()
        .trim();
    final webhookId =
        (data['webhookId'] ?? data['webhook_id'] ?? raw['webhookId'] ?? '')
            .toString()
            .trim();
    if (programId.isEmpty || nodeId.isEmpty) {
      return null;
    }

    final payloadRaw = data['payload'];
    final payload = payloadRaw is Map
        ? Map<String, dynamic>.from(payloadRaw)
        : <String, dynamic>{};
    // The server caps a webhook body at 64 KB; refuse anything far bigger.
    if (jsonEncode(payload).length > maxPayloadChars) {
      return null;
    }
    final deliveryId = (data['deliveryId'] ?? data['delivery_id'] ?? '')
        .toString()
        .trim();

    return MiniappWebhookReceived(
      programId: programId,
      nodeId: nodeId,
      webhookId: webhookId,
      payload: payload,
      deliveryId: deliveryId,
    );
  }
}
