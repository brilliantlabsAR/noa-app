import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';

void main() {
  test('fromFcmMap parses in_app_notification_id for next interact POST', () {
    final parsed = GenesisV3InteractResponse.fromFcmMap({
      'onboarding_step': 2,
      'next_onboarding_step': 3,
      'state': 'answering',
      'scenario': 'What is your quest?',
      'in_app_notification_id': '501',
    }, submittedStep: 2);

    expect(parsed.onboardingStep, 2);
    expect(parsed.nextOnboardingStep, 3);
    expect(parsed.inboxNotificationId, '501');
    expect(parsed.scenario, 'What is your quest?');
  });

  group('nameNotSaved', () {
    test('a refused name asks again on the naming step', () {
      final parsed = GenesisV3InteractResponse.fromFcmMap({
        'state': 'hatched',
        'onboarding_step': 4,
        'next_onboarding_step': 5,
        'is_complete': false,
        'system_response':
            "I can't be called that. What else would you like to name me?",
      }, submittedStep: GenesisV3Steps.nameStep);

      expect(parsed.nameNotSaved, isTrue);
      expect(
        parsed.systemResponse,
        "I can't be called that. What else would you like to name me?",
      );
    });

    test('an unchecked name asks again too', () {
      final parsed = GenesisV3InteractResponse.fromFcmMap({
        'state': 'hatched',
        'onboarding_step': 4,
        'next_onboarding_step': '5',
        'is_complete': 'false',
        'system_response':
            "Hmm, I didn't quite catch that. What should my name be?",
      }, submittedStep: GenesisV3Steps.nameStep);

      expect(parsed.nameNotSaved, isTrue);
    });

    test('a saved name does not', () {
      final parsed = GenesisV3InteractResponse.fromFcmMap({
        'state': 'hatched',
        'onboarding_step': 5,
        'is_complete': true,
        'system_response': 'Bramble it is.',
      }, submittedStep: GenesisV3Steps.nameStep);

      expect(parsed.nameNotSaved, isFalse);
    });
  });

  test('fromFcmMap leaves inboxNotificationId null when absent', () {
    final parsed = GenesisV3InteractResponse.fromFcmMap({
      'state': 'answering',
      'onboarding_step': 1,
    }, submittedStep: 1);
    expect(parsed.inboxNotificationId, isNull);
  });
}
