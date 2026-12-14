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

  test('fromFcmMap leaves inboxNotificationId null when absent', () {
    final parsed = GenesisV3InteractResponse.fromFcmMap({
      'state': 'answering',
      'onboarding_step': 1,
    }, submittedStep: 1);
    expect(parsed.inboxNotificationId, isNull);
  });
}
