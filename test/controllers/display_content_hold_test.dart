import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/display/display_content_hold.dart';

void main() {
  group('DisplayContentHold', () {
    test(
      'awaitBeforeDisplace waits remaining delay when content is latched',
      () async {
        final hold = DisplayContentHold();
        hold.scheduleMinimumDisplaceDelay(const Duration(milliseconds: 200));

        final started = DateTime.now();
        await hold.awaitBeforeDisplace(contentLatched: true);
        final elapsed = DateTime.now().difference(started);

        expect(elapsed.inMilliseconds, greaterThanOrEqualTo(150));
        expect(hold.isDelayActive, isFalse);
      },
    );

    test('release cancels delay so displacing runs immediately', () async {
      final hold = DisplayContentHold();
      hold.scheduleMinimumDisplaceDelay(const Duration(seconds: 5));
      hold.release();

      final started = DateTime.now();
      await hold.awaitBeforeDisplace(contentLatched: true);
      final elapsed = DateTime.now().difference(started);

      expect(elapsed.inMilliseconds, lessThan(50));
      expect(hold.isDelayActive, isFalse);
    });

    test(
      'scheduleMinimumDisplaceDelay extends window when called again',
      () async {
        final hold = DisplayContentHold();
        hold.scheduleMinimumDisplaceDelay(const Duration(milliseconds: 50));
        await Future<void>.delayed(const Duration(milliseconds: 30));
        hold.scheduleMinimumDisplaceDelay(const Duration(milliseconds: 200));

        final started = DateTime.now();
        await hold.awaitBeforeDisplace(contentLatched: true);
        final elapsed = DateTime.now().difference(started);

        expect(elapsed.inMilliseconds, greaterThanOrEqualTo(150));
      },
    );

    test('awaitBeforeDisplace skips when content is not latched', () async {
      final hold = DisplayContentHold();
      hold.scheduleMinimumDisplaceDelay(const Duration(seconds: 1));

      final started = DateTime.now();
      await hold.awaitBeforeDisplace(contentLatched: false);
      final elapsed = DateTime.now().difference(started);

      expect(elapsed.inMilliseconds, lessThan(20));
      expect(hold.isDelayActive, isTrue);
    });

    test(
      'expired delay does not imply content ended — latch is external',
      () async {
        final hold = DisplayContentHold();
        hold.scheduleMinimumDisplaceDelay(const Duration(milliseconds: 30));
        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(hold.isDelayActive, isFalse);
        expect(hold.remainingMs, 0);

        final started = DateTime.now();
        await hold.awaitBeforeDisplace(contentLatched: true);
        final elapsed = DateTime.now().difference(started);

        expect(elapsed.inMilliseconds, lessThan(20));
      },
    );
  });
}
