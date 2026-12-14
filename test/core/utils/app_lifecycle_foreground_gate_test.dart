// ignore_for_file: depend_on_referenced_packages

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/app_lifecycle_foreground_gate.dart';

void main() {
  group('AppLifecycleForegroundGate.shouldSkipHeavyResumeWork', () {
    final now = DateTime(2026, 8, 18, 15);

    test('skips when background was never committed', () {
      expect(
        AppLifecycleForegroundGate.shouldSkipHeavyResumeWork(
          backgroundWasCommitted: false,
          pauseBeganAt: now,
          now: now,
        ),
        isTrue,
      );
    });

    test('skips a committed pause that is still inside the overlay window', () {
      expect(
        AppLifecycleForegroundGate.shouldSkipHeavyResumeWork(
          backgroundWasCommitted: true,
          pauseBeganAt: now.subtract(const Duration(seconds: 2)),
          now: now,
        ),
        isTrue,
      );
    });

    test('does not skip after a long committed pause', () {
      expect(
        AppLifecycleForegroundGate.shouldSkipHeavyResumeWork(
          backgroundWasCommitted: true,
          pauseBeganAt: now.subtract(const Duration(seconds: 6)),
          now: now,
        ),
        isFalse,
      );
    });
  });

  group('AppLifecycleForegroundController', () {
    test('inactive then resume never backgrounds', () {
      fakeAsync((async) {
        var foreground = true;
        var backgroundCommitted = 0;
        final controller = AppLifecycleForegroundController(
          onForegroundChanged: (isForeground) {
            foreground = isForeground;
          },
          onBackgroundCommitted: (_) {
            backgroundCommitted += 1;
          },
          backgroundCommitDelay: const Duration(milliseconds: 50),
        );

        expect(controller.handle(AppLifecycleState.inactive), isFalse);
        async.elapse(const Duration(milliseconds: 80));
        expect(foreground, isTrue);
        expect(backgroundCommitted, 0);
        expect(controller.isForeground, isTrue);
        expect(controller.handle(AppLifecycleState.resumed), isFalse);

        controller.dispose();
      });
    });

    test('paused then resume before delay skips heavy resume', () {
      fakeAsync((async) {
        var foreground = true;
        var backgroundCommitted = 0;
        final controller = AppLifecycleForegroundController(
          onForegroundChanged: (isForeground) {
            foreground = isForeground;
          },
          onBackgroundCommitted: (_) {
            backgroundCommitted += 1;
          },
          backgroundCommitDelay: const Duration(milliseconds: 50),
        );

        expect(controller.handle(AppLifecycleState.paused), isFalse);
        async.elapse(const Duration(milliseconds: 20));
        expect(foreground, isTrue);
        expect(backgroundCommitted, 0);
        expect(controller.handle(AppLifecycleState.resumed), isFalse);
        expect(foreground, isTrue);

        controller.dispose();
      });
    });

    test('true background then later resume runs heavy work', () {
      fakeAsync((async) {
        var now = DateTime(2026, 8, 18, 15);
        var foreground = true;
        var backgroundCommitted = 0;
        final controller = AppLifecycleForegroundController(
          onForegroundChanged: (isForeground) {
            foreground = isForeground;
          },
          onBackgroundCommitted: (_) {
            backgroundCommitted += 1;
          },
          backgroundCommitDelay: const Duration(milliseconds: 50),
          shortOverlayResumeSkip: const Duration(milliseconds: 200),
          clock: () {
            return now;
          },
        );

        expect(controller.handle(AppLifecycleState.paused), isFalse);
        async.elapse(const Duration(milliseconds: 80));
        expect(foreground, isFalse);
        expect(backgroundCommitted, 1);

        now = now.add(const Duration(milliseconds: 250));
        expect(controller.handle(AppLifecycleState.resumed), isTrue);
        expect(foreground, isTrue);

        controller.dispose();
      });
    });
  });
}
