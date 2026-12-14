import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/overlay/support/cinematic_line_gate.dart';

void main() {
  const hold = Duration(milliseconds: 40);

  test('a newer sequence waits until the line is typed and read', () async {
    final gate = CinematicLineGate(holdAfterTyping: hold);
    final order = <String>[];

    gate.lineStarted(); // bubble A starts typing
    final next = gate.whenReadable(() async => order.add('B'));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(order, isEmpty, reason: 'A still typing');

    gate.lineTyped(); // A fully written
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(order, isEmpty, reason: 'A still in its read hold');

    await next;
    expect(order, ['B']);
  });

  test('only the newest queued sequence runs', () async {
    final gate = CinematicLineGate(holdAfterTyping: hold);
    final order = <String>[];
    gate.lineStarted();
    final b = gate.whenReadable(() async => order.add('B'));
    final c = gate.whenReadable(() async => order.add('C'));
    gate.lineTyped();
    await Future.wait([b, c]);
    expect(order, ['C']);
  });

  test('nothing protected → runs at once', () async {
    final gate = CinematicLineGate(holdAfterTyping: hold);
    var ran = false;
    await gate.whenReadable(() async => ran = true);
    expect(ran, isTrue);
  });

  test('release (overlay closed / reset) cuts the wait immediately', () async {
    final gate = CinematicLineGate(
      holdAfterTyping: const Duration(seconds: 10),
    );
    final order = <String>[];
    gate.lineStarted();
    final next = gate.whenReadable(() async => order.add('B'));
    gate.release();
    await next;
    expect(order, ['B']);
  });

  test('a second line started inside the window extends the wait', () async {
    final gate = CinematicLineGate(holdAfterTyping: hold);
    final order = <String>[];
    gate.lineStarted(); // reaction
    final next = gate.whenReadable(() async => order.add('next'));
    gate.lineTyped();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    gate.lineStarted(); // question of the same step starts before hold ends
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(order, isEmpty, reason: 'question still typing');
    gate.lineTyped();
    await next;
    expect(order, ['next']);
  });
}
