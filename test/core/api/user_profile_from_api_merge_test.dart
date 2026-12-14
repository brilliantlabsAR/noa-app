import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/mappers/user_profile_from_api.dart';
import 'package:noa/models/api/user_profile_detail.dart';

void main() {
  const cached = UserProfileDetail(
    userId: 'user-1',
    email: 'user@example.com',
    isUserOnboarded: true,
    userOnboardingStep: '10',
    plan: 'plus',
    planExpiry: '2027-01-01T00:00:00Z',
  );

  group('unwrapUserProfileApiJson', () {
    test('unwraps nested user when top level has no identity', () {
      final unwrapped = unwrapUserProfileApiJson({
        'user': {
          'userId': 'user-1',
          'email': 'user@example.com',
          'isUserOnboarded': true,
          'plan': 'plus',
        },
      });
      expect(unwrapped['userId'], 'user-1');
      expect(unwrapped['plan'], 'plus');
    });

    test('keeps flat identity payloads', () {
      final unwrapped = unwrapUserProfileApiJson({
        'userId': 'user-1',
        'plan': 'pro',
      });
      expect(unwrapped['plan'], 'pro');
    });
  });

  group('userProfileDetailFromApiJson mergeWith', () {
    test('empty payload keeps cached onboarding and plan', () {
      final merged = userProfileDetailFromApiJson(const {}, mergeWith: cached);
      expect(merged.isUserOnboarded, isTrue);
      expect(merged.plan, 'plus');
      expect(merged.userId, 'user-1');
      expect(merged.userOnboardingStep, '10');
    });

    test('omitted isUserOnboarded does not rewind completed tutorial', () {
      final merged = userProfileDetailFromApiJson({
        'userId': 'user-1',
        'email': 'user@example.com',
        'plan': 'plus',
      }, mergeWith: cached);
      expect(merged.isUserOnboarded, isTrue);
      expect(merged.plan, 'plus');
    });

    test('omitted isGenesisCompleted does not rewind hatched account', () {
      const hatched = UserProfileDetail(
        userId: 'user-1',
        email: 'user@example.com',
        isUserOnboarded: true,
        isGenesisCompleted: true,
      );
      final merged = userProfileDetailFromApiJson({
        'userId': 'user-1',
        'email': 'user@example.com',
        'isUserOnboarded': true,
      }, mergeWith: hatched);
      expect(merged.isGenesisCompleted, isTrue);
    });

    test('explicit false still keeps cached onboarded (monotonic)', () {
      final merged = userProfileDetailFromApiJson({
        'userId': 'user-1',
        'email': 'user@example.com',
        'isUserOnboarded': false,
        'plan': 'plus',
      }, mergeWith: cached);
      expect(merged.isUserOnboarded, isTrue);
    });

    test('omitted plan does not default overwrite to free', () {
      final merged = userProfileDetailFromApiJson({
        'userId': 'user-1',
        'email': 'user@example.com',
        'isUserOnboarded': true,
      }, mergeWith: cached);
      expect(merged.plan, 'plus');
      expect(merged.planExpiry, '2027-01-01T00:00:00Z');
    });

    test('explicit plan change is applied', () {
      final merged = userProfileDetailFromApiJson({
        'userId': 'user-1',
        'email': 'user@example.com',
        'isUserOnboarded': true,
        'plan': 'pro',
      }, mergeWith: cached);
      expect(merged.plan, 'pro');
    });
  });

  group('mergeProfileDetail', () {
    test('does not rewind isUserOnboarded', () {
      const next = UserProfileDetail(
        userId: 'user-1',
        email: 'user@example.com',
        isUserOnboarded: false,
        plan: 'free',
      );
      final merged = mergeProfileDetail(cached, next);
      expect(merged.isUserOnboarded, isTrue);
      expect(merged.userId, 'user-1');
    });

    test('does not rewind isGenesisCompleted', () {
      const previous = UserProfileDetail(
        userId: 'user-1',
        email: 'user@example.com',
        isUserOnboarded: true,
        isGenesisCompleted: true,
      );
      const next = UserProfileDetail(
        userId: 'user-1',
        email: 'user@example.com',
        isUserOnboarded: true,
        isGenesisCompleted: false,
      );
      final merged = mergeProfileDetail(previous, next);
      expect(merged.isGenesisCompleted, isTrue);
    });
  });
}
