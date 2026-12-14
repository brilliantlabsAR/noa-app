import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/halo_wake_fault.dart';

void main() {
  group('HaloWakeFaultTracker lines', () {
    test('camera and display wake failures count, other lines do not', () {
      expect(
        HaloWakeFaultTracker.isWakeFailureLine(
          'LOOP_ERROR:[string "main.lua"]:1713: Failed to exit power save mode: -19',
        ),
        isTrue,
      );
      expect(
        HaloWakeFaultTracker.isWakeFailureLine('DISPLAY_WAKE_FAIL'),
        isTrue,
      );
      expect(
        HaloWakeFaultTracker.isWakeFailureLine(
          'Display power_save error (attempt 3): Failed to exit power save mode: -11',
        ),
        isTrue,
      );
      expect(
        HaloWakeFaultTracker.isWakeFailureLine('CAPTURE REQUEST'),
        isFalse,
      );
      expect(
        HaloWakeFaultTracker.isWakeFailureLine(
          'Photo capture timed out, resetting camera',
        ),
        isFalse,
      );
    });

    test('wake layout ready is the success line', () {
      expect(
        HaloWakeFaultTracker.isWakeSuccessLine('Wake layout ready'),
        isTrue,
      );
      expect(
        HaloWakeFaultTracker.isWakeSuccessLine('Wake display partial'),
        isFalse,
      );
    });
  });

  group('HaloWakeFaultTracker latch', () {
    test('latches on the second failure inside the window', () {
      final t = HaloWakeFaultTracker();
      final now = DateTime(2026, 10, 8, 9);
      expect(t.noteFailure(now), isFalse);
      expect(t.noteFailure(now.add(const Duration(seconds: 60))), isTrue);
    });

    test('a lone failure long ago does not count', () {
      final t = HaloWakeFaultTracker();
      final now = DateTime(2026, 10, 8, 9);
      expect(t.noteFailure(now), isFalse);
      expect(t.noteFailure(now.add(const Duration(minutes: 10))), isFalse);
    });

    test('reset forgets earlier failures', () {
      final t = HaloWakeFaultTracker();
      final now = DateTime(2026, 10, 8, 9);
      t.noteFailure(now);
      t.reset();
      expect(t.noteFailure(now.add(const Duration(seconds: 5))), isFalse);
    });
  });
}
