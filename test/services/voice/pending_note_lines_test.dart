import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/captured_speech_publisher.dart';

PendingNoteLine _line(String text) => PendingNoteLine(
  text: text,
  captureTimestamp: DateTime(2026, 9, 25),
  device: 'halo',
  speaker: 'user',
);

void main() {
  test('PendingNoteLines: FIFO, removeFirst, cap drops the oldest', () {
    final q = PendingNoteLines(cap: 2);
    expect(q.isEmpty, isTrue);
    expect(q.add(_line('a')), isNull);
    expect(q.add(_line('b')), isNull);
    expect(q.length, 2);
    expect(q.first.text, 'a');

    final dropped = q.add(_line('c'));
    expect(dropped?.text, 'a');
    expect(q.length, 2);
    expect(q.first.text, 'b');

    q.removeFirst();
    expect(q.first.text, 'c');
    q.removeFirst();
    expect(q.isNotEmpty, isFalse);
  });
}
