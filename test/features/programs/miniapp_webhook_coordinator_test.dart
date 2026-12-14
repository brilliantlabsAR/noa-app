import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/notifications/miniapp_webhook_handler.dart';
import 'package:noa/features/programs/notifications/miniapp_webhook_received.dart';

void main() {
  group('MiniappWebhookCoordinator', () {
    test('deliver completes a matching waiter', () async {
      final coordinator = MiniappWebhookCoordinator();
      final future = coordinator.waitFor(programId: 'prog-1', nodeId: 'node-1');

      final delivered = coordinator.deliver(
        const MiniappWebhookReceived(
          programId: 'prog-1',
          nodeId: 'node-1',
          webhookId: 'hook-1',
          payload: {'ok': true},
        ),
      );

      expect(delivered, isTrue);
      final event = await future;
      expect(event, isNotNull);
      expect(event!.payload['ok'], isTrue);
      expect(event.webhookId, 'hook-1');
    });

    test('mismatch program or node is ignored', () async {
      final coordinator = MiniappWebhookCoordinator();
      var completed = false;
      coordinator
          .waitFor(programId: 'prog-1', nodeId: 'node-1')
          .then((_) => completed = true);

      final ignored = coordinator.deliver(
        const MiniappWebhookReceived(
          programId: 'prog-other',
          nodeId: 'node-1',
          webhookId: 'hook-1',
          payload: {'ok': true},
        ),
      );
      expect(ignored, isFalse);

      final stillIgnored = coordinator.deliver(
        const MiniappWebhookReceived(
          programId: 'prog-1',
          nodeId: 'node-other',
          webhookId: 'hook-1',
          payload: {'ok': true},
        ),
      );
      expect(stillIgnored, isFalse);
      expect(completed, isFalse);

      coordinator.cancelWait(programId: 'prog-1', nodeId: 'node-1');
    });
  });
}
