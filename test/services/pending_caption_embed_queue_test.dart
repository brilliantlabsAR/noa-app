import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/pending_caption_embed_queue.dart';

PendingCaptionEmbed _embed(int i) {
  return PendingCaptionEmbed(
    caption: 'caption $i',
    captureTimestamp: DateTime.fromMillisecondsSinceEpoch(1000 + i),
    deviceLabel: 'halo',
    totalMs: 100 + i,
    inferMs: 50 + i,
  );
}

void main() {
  group('PendingCaptionEmbedQueue', () {
    test('drains oldest first with original capture timestamps', () {
      final queue = PendingCaptionEmbedQueue(maxEntries: 5);
      queue.add(_embed(1));
      queue.add(_embed(2));
      queue.add(_embed(3));

      final first = queue.takeOldest()!;
      final second = queue.takeOldest()!;

      expect(first.caption, 'caption 1');
      expect(first.captureTimestamp.millisecondsSinceEpoch, 1001);
      expect(second.caption, 'caption 2');
      expect(second.captureTimestamp.millisecondsSinceEpoch, 1002);
      expect(queue.length, 1);
    });

    test('keeps caption timing metadata for the delayed embed publish', () {
      final queue = PendingCaptionEmbedQueue();
      queue.add(_embed(7));

      final entry = queue.takeOldest()!;

      expect(entry.totalMs, 107);
      expect(entry.inferMs, 57);
      expect(entry.deviceLabel, 'halo');
    });

    test('drops oldest entries beyond the cap and keeps the newest', () {
      final queue = PendingCaptionEmbedQueue(maxEntries: 3);
      final dropped = <PendingCaptionEmbed>[];
      for (var i = 1; i <= 5; i++) {
        dropped.addAll(queue.add(_embed(i)));
      }

      expect(dropped.map((e) => e.caption), ['caption 1', 'caption 2']);
      expect(queue.length, 3);
      expect(queue.takeOldest()!.caption, 'caption 3');
      expect(queue.takeOldest()!.caption, 'caption 4');
      expect(queue.takeOldest()!.caption, 'caption 5');
      expect(queue.takeOldest(), isNull);
    });

    test('requeueFront retries a preempted embed first at the next idle', () {
      final queue = PendingCaptionEmbedQueue(maxEntries: 3);
      queue.add(_embed(1));
      queue.add(_embed(2));

      // Drain takes the oldest, voice preempts mid-embed, entry goes back.
      final preempted = queue.takeOldest()!;
      queue.requeueFront(preempted);

      expect(queue.length, 2);
      expect(queue.takeOldest()!.caption, 'caption 1');
      expect(queue.takeOldest()!.caption, 'caption 2');
    });

    test('takeAll returns held captions oldest first and empties queue', () {
      final queue = PendingCaptionEmbedQueue();
      queue.add(_embed(1));
      queue.add(_embed(2));

      final all = queue.takeAll();

      expect(all.map((e) => e.caption), ['caption 1', 'caption 2']);
      expect(queue.isEmpty, isTrue);
    });

    test('clear empties the queue', () {
      final queue = PendingCaptionEmbedQueue();
      queue.add(_embed(1));
      queue.add(_embed(2));

      queue.clear();

      expect(queue.isEmpty, isTrue);
      expect(queue.takeOldest(), isNull);
    });
  });

  group('CaptionPublishLedger', () {
    test('held caption publishes exactly once across requeue + drain', () {
      final queue = PendingCaptionEmbedQueue();
      final ledger = CaptionPublishLedger();
      var published = 0;
      void publish(PendingCaptionEmbed e) {
        if (ledger.claim(e.captureTimestamp)) {
          published++;
        }
      }

      queue.add(_embed(1));
      // Drain 1: voice preempts the embed -> requeued, not published.
      queue.requeueFront(queue.takeOldest()!);
      // Drain 2: embed succeeds -> published.
      publish(queue.takeOldest()!);
      // A stray retry / flush / eviction of the same capture must not resend.
      publish(_embed(1));
      queue.add(_embed(1));
      for (final e in queue.takeAll()) {
        publish(e);
      }

      expect(published, 1);
      expect(queue.isEmpty, isTrue);
    });

    test('distinct captures each claim once', () {
      final ledger = CaptionPublishLedger(maxEntries: 2);
      expect(ledger.claim(DateTime.fromMillisecondsSinceEpoch(1)), isTrue);
      expect(ledger.claim(DateTime.fromMillisecondsSinceEpoch(2)), isTrue);
      expect(ledger.claim(DateTime.fromMillisecondsSinceEpoch(2)), isFalse);
    });
  });
}
