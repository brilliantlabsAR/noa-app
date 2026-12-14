import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/onboarding/providers/location_gate_provider.dart';

void main() {
  group('LocationGateState.isAnswered', () {
    test('waits while location is undecided or denied', () {
      expect(const LocationGateState().isAnswered, isFalse);
      expect(
        const LocationGateState(
          status: LocationGateStatus.softAsk,
          osPromptAttempted: true,
        ).isAnswered,
        isFalse,
      );
      expect(
        const LocationGateState(status: LocationGateStatus.hardBlocked)
            .isAnswered,
        isFalse,
      );
    });

    test('answered once granted', () {
      expect(
        const LocationGateState(status: LocationGateStatus.granted).isAnswered,
        isTrue,
      );
    });

    test('answered after Not now, even with location off', () {
      expect(
        const LocationGateState(
          status: LocationGateStatus.hardBlocked,
          dismissed: true,
        ).isAnswered,
        isTrue,
      );
    });
  });

  group('LocationGateNotifier.dismissedAfterCheck', () {
    bool? check(LocationGateStatus next, {bool osPromptAttempted = false}) =>
        LocationGateNotifier.dismissedAfterCheck(
          next,
          osPromptAttempted: osPromptAttempted,
        );

    test('a grant clears the choice', () {
      expect(check(LocationGateStatus.granted), isFalse);
    });

    test('a denial hides the card instead of asking again', () {
      expect(check(LocationGateStatus.hardBlocked), isTrue);
      expect(
        check(LocationGateStatus.softAsk, osPromptAttempted: true),
        isTrue,
      );
    });

    test('before the OS prompt the saved choice is kept', () {
      expect(check(LocationGateStatus.softAsk), isNull);
      expect(check(LocationGateStatus.unknown), isNull);
    });

    test('after a denial the card is not on screen', () {
      final dismissed = check(LocationGateStatus.hardBlocked)!;
      final gate = LocationGateState(
        status: LocationGateStatus.hardBlocked,
        osPromptAttempted: true,
        dismissed: dismissed,
      );
      expect(gate.showsGateUi, isFalse);
      expect(gate.blocksApp, isFalse);
      expect(gate.isAnswered, isTrue);
      expect(gate.isOff, isTrue);
    });
  });
}
