import 'package:flutter_test/flutter_test.dart';
import 'package:noa/models/game/pvp_answer_clock.dart';

void main() {
  group('PvpAnswerClock.fromMap', () {
    test('null fields mean no clock', () {
      expect(
        PvpAnswerClock.fromMap({
          'answer_deadline': null,
          'answer_deadline_for': null,
          'answer_window_seconds': null,
          'seconds_remaining': null,
          'server_time': null,
        }),
        isNull,
      );
      expect(PvpAnswerClock.fromMap(const {}), isNull);
    });

    test('expiredFor is a closed window for that player', () {
      final clock = PvpAnswerClock.expiredFor('me');
      expect(clock.isFor('me'), isTrue);
      expect(clock.isFor('you'), isFalse);
      expect(clock.isExpired(), isTrue);
      expect(clock.secondsRemaining(), 0);
    });

    test('push strings parse like ints', () {
      final now = DateTime.now().toUtc();
      final clock = PvpAnswerClock.fromMap({
        'answer_deadline': now
            .add(const Duration(seconds: 30))
            .toIso8601String(),
        'answer_deadline_for': 'bob',
        'answer_window_seconds': '30',
        'seconds_remaining': '30',
        'server_time': now.toIso8601String(),
      });
      expect(clock, isNotNull);
      expect(clock!.windowSeconds, 30);
      expect(clock.isFor('bob'), isTrue);
      expect(clock.isFor('alice'), isFalse);
      expect(clock.secondsRemaining(now: now), 30);
    });

    test('a phone clock two minutes fast still shows ~30 s', () {
      final server = DateTime.utc(2026, 10, 10, 9, 15, 0);
      final phoneNow = server.add(const Duration(minutes: 2));
      // Parse happens "now" on the phone; emulate by building directly.
      final clock = PvpAnswerClock(
        deadline: server.add(const Duration(seconds: 30)),
        forUserId: 'bob',
        windowSeconds: 30,
        phoneOffset: server.difference(phoneNow),
      );
      expect(clock.secondsRemaining(now: phoneNow), 30);
      expect(
        clock.secondsRemaining(now: phoneNow.add(const Duration(seconds: 8))),
        22,
      );
      expect(
        clock.isExpired(now: phoneNow.add(const Duration(seconds: 31))),
        isTrue,
      );
    });

    test('remaining never goes negative and formats m:ss', () {
      final now = DateTime.now().toUtc();
      final clock = PvpAnswerClock(
        deadline: now.subtract(const Duration(seconds: 5)),
        forUserId: 'bob',
        windowSeconds: 30,
        phoneOffset: Duration.zero,
      );
      expect(clock.secondsRemaining(now: now), 0);
      expect(PvpAnswerClock.format(0), '0:00');
      expect(PvpAnswerClock.format(27), '0:27');
      expect(PvpAnswerClock.format(90), '1:30');
    });
  });
}
