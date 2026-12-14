import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/vlm_caption_queue.dart';

class _Frame {
  const _Frame({required this.captureTimestamp, required this.deviceLabel});

  final DateTime captureTimestamp;
  final String deviceLabel;
}

void main() {
  final ts = DateTime.fromMillisecondsSinceEpoch(1000);

  test('removes the completed frame only when it is the identical head', () {
    final head = _Frame(captureTimestamp: ts, deviceLabel: 'halo');
    final queue = <_Frame>[
      head,
      _Frame(captureTimestamp: ts, deviceLabel: 'halo'),
    ];

    expect(VlmCaptionQueue.removeCompletedFrame(queue, head), isTrue);
    expect(queue.length, 1);
    expect(identical(queue.first, head), isFalse);
  });

  test('mismatch of equal field values leaves the queue unchanged', () {
    final head = _Frame(captureTimestamp: ts, deviceLabel: 'halo');
    final other = _Frame(captureTimestamp: ts, deviceLabel: 'halo');
    final queue = <_Frame>[head];

    expect(VlmCaptionQueue.removeCompletedFrame(queue, other), isFalse);
    expect(queue.length, 1);
    expect(identical(queue.first, head), isTrue);
  });

  test('empty queue is a no-op', () {
    final queue = <_Frame>[];
    final frame = _Frame(captureTimestamp: ts, deviceLabel: 'halo');

    expect(VlmCaptionQueue.removeCompletedFrame(queue, frame), isFalse);
    expect(queue, isEmpty);
  });
}
