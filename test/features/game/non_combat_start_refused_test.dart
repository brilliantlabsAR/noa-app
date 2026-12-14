import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/game/providers/non_combat_pve_session_service.dart';
import 'package:riverpod/riverpod.dart';

void main() {
  const cooldownFlat = <String, dynamic>{
    'code': 'cooldown',
    'npc_name': 'Rex',
    'profile_slug': 'rex',
    'cooldown_until': '2026-10-22T06:25:00',
    'retryable': false,
    'title': 'Just Talked',
    'body': 'You just talked to Rex. Come back a little later to talk again.',
  };

  group('nonCombatStartRefusedHint', () {
    test('cooldown shows the server copy', () {
      expect(
        nonCombatStartRefusedHint(cooldownFlat),
        'You just talked to Rex. Come back a little later to talk again.',
      );
    });

    test('cooldown reads `message` when there is no `body`', () {
      expect(
        nonCombatStartRefusedHint({
          'code': 'cooldown',
          'message': 'Come back later.',
        }),
        'Come back later.',
      );
    });

    test('cooldown without server copy uses the local cooldown line', () {
      expect(
        nonCombatStartRefusedHint({'code': 'cooldown', 'profile_slug': 'rex'}),
        InteractionConstants.npcCooldownRefused,
      );
    });

    test('too_far keeps the short walk-closer line', () {
      expect(
        nonCombatStartRefusedHint({
          'code': 'too_far',
          'body': 'Rex is too far away.',
        }),
        InteractionConstants.npcWalkCloserHint(0),
      );
    });

    test('unknown code without copy uses the generic line', () {
      expect(
        nonCombatStartRefusedHint({'code': 'something_else'}),
        InteractionConstants.npcStartRefused,
      );
    });
  });

  group('reopenActiveFromRefusal', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer();
    });

    tearDown(() {
      container.dispose();
    });

    test('cooldown never takes the reopen path', () async {
      final service = container.read(nonCombatPveSessionServiceProvider);
      expect(
        await service.reopenActiveFromRefusal({
          ...cooldownFlat,
          // Even with session fields present, only `encounter_active` reopens.
          'session_id': '42',
          'encounter_type': 'non_combat_pve',
        }),
        isFalse,
      );
    });
  });
}
