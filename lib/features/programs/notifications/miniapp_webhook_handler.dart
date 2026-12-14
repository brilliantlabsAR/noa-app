import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/programs/notifications/miniapp_webhook_received.dart';
import 'package:noa/services/messaging/app_message.dart';

final _log = Logger('MiniappWebhookHandler');

/// Completes pending [webhookTrigger] waits from WebSocket events.
final miniappWebhookCoordinatorProvider = Provider<MiniappWebhookCoordinator>((
  ref,
) {
  final coordinator = MiniappWebhookCoordinator();
  ref.onDispose(coordinator.cancelAll);
  return coordinator;
});

class MiniappWebhookCoordinator {
  final Map<String, Completer<MiniappWebhookReceived?>> _pending = {};

  /// Delivery ids already handed to a waiter, newest last. The server
  /// publishes at least once, so a repeat of one call must not satisfy a
  /// later wait as if the webhook fired again.
  final List<String> _seenDeliveryIds = [];
  static const int _seenDeliveryIdsCap = 64;

  static String waiterKey(String programId, String nodeId) =>
      '${programId.trim()}|${nodeId.trim()}';

  Future<MiniappWebhookReceived?> waitFor({
    required String programId,
    required String nodeId,
  }) {
    final key = waiterKey(programId, nodeId);
    if (programId.trim().isEmpty || nodeId.trim().isEmpty) {
      return Future.error(ArgumentError('programId and nodeId are required'));
    }
    final existing = _pending[key];
    if (existing != null && !existing.isCompleted) {
      return existing.future;
    }
    final completer = Completer<MiniappWebhookReceived?>();
    _pending[key] = completer;
    return completer.future;
  }

  bool deliver(MiniappWebhookReceived event) {
    if (event.deliveryId.isNotEmpty) {
      if (_seenDeliveryIds.contains(event.deliveryId)) {
        _log.info(
          'miniapp.webhook.received redelivered — dropped '
          'delivery=${event.deliveryId} node=${event.nodeId}',
        );
        return false;
      }
      _seenDeliveryIds.add(event.deliveryId);
      if (_seenDeliveryIds.length > _seenDeliveryIdsCap) {
        _seenDeliveryIds.removeAt(0);
      }
    }
    final completer = _pending.remove(waiterKey(event.programId, event.nodeId));
    if (completer == null) {
      _log.fine(
        'No waiter for miniapp.webhook.received '
        'program=${event.programId} node=${event.nodeId}',
      );
      return false;
    }
    if (!completer.isCompleted) {
      completer.complete(event);
    }
    return true;
  }

  bool deliverFromRaw(Map<String, dynamic> raw) {
    final event = MiniappWebhookReceived.tryParse(raw);
    if (event == null) {
      return false;
    }
    return deliver(event);
  }

  void cancelWait({required String programId, required String nodeId}) {
    final completer = _pending.remove(waiterKey(programId, nodeId));
    if (completer != null && !completer.isCompleted) {
      completer.complete(null);
    }
  }

  void cancelAll() {
    for (final completer in _pending.values) {
      if (!completer.isCompleted) {
        completer.complete(null);
      }
    }
    _pending.clear();
  }
}

class MiniappWebhookHandler {
  MiniappWebhookHandler(this._ref);

  final Ref _ref;

  void handle(AppMessage message) {
    final delivered = _ref
        .read(miniappWebhookCoordinatorProvider)
        .deliverFromRaw(message.raw);
    if (!delivered) {
      _log.fine('miniapp.webhook.received had no active waiter — dropped');
    }
  }
}
