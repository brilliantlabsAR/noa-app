import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/display/display_command_queue.dart';

void main() {
  group('DisplayCommandQueue', () {
    test('executes operations in FIFO order', () async {
      final queue = DisplayCommandQueue();
      final order = <int>[];

      await Future.wait([
        queue.enqueue('first', () async {
          await Future<void>.delayed(const Duration(milliseconds: 30));
          order.add(1);
        }),
        queue.enqueue('second', () async {
          order.add(2);
        }),
        queue.enqueue('third', () async {
          order.add(3);
        }),
      ]);

      expect(order, [1, 2, 3]);
    });

    test('depth reflects pending work', () async {
      final queue = DisplayCommandQueue();
      final completer = Completer<void>();

      unawaited(queue.enqueue('block', () => completer.future));
      await Future<void>.delayed(Duration.zero);
      expect(queue.hasPendingWork, isTrue);

      completer.complete();
      await Future<void>.delayed(Duration.zero);
      expect(queue.hasPendingWork, isFalse);
    });
  });
}
