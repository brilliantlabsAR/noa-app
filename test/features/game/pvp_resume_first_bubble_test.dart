import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/repositories/friends_repository.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/game/providers/pvp_session_service.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/models/game/encounter_models.dart';

/// Captures what the resume hands to [beginPvpTurnState].
class _CapturingEncounterController extends EncounterController {
  EncounterPayload? payload;
  String? opponentNarrative;
  String? movePrompt;

  @override
  Future<void> beginPvpTurnState({
    required EncounterPayload payload,
    required String sessionId,
    required String opponentId,
    String? challengeId,
    String? opponentNarrative,
    String? pvpContextNarrative,
    String? movePrompt,
    int roundIndex = 0,
    bool showIntroScreen = false,
    int? serverRound,
    String? serverPhase,
  }) async {
    this.payload = payload;
    this.opponentNarrative = opponentNarrative;
    this.movePrompt = movePrompt;
  }
}

/// No network in tests: the opponent avatar fetch fails fast.
class _OfflineFriendsRepository implements FriendsRepository {
  @override
  Future<FriendSearchUser> fetchDiscoverUser(String userId) async =>
      throw Exception('offline');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('responder resume: first bubble after the Y/N intro keeps scene + '
      'opponent move; prompt goes to the placeholder only', () async {
    final fake = _CapturingEncounterController();
    final container = ProviderContainer(
      overrides: [
        encounterControllerProvider.overrideWith(() => fake),
        userIdProvider.overrideWithValue('defender-1'),
        friendsRepositoryProvider.overrideWithValue(
          _OfflineFriendsRepository(),
        ),
      ],
    );
    addTearDown(container.dispose);

    const scene = 'Rain hammers the rooftop.';
    const move = 'Ari lunges with a broom.';
    const prompt = 'How do you respond?';

    final started = await container
        .read(pvpSessionServiceProvider)
        .resumeChallengeFromInboxPayload(
          challengeId: 'c1',
          sessionId: 's1',
          inboxFlat: const {
            'type': 'challenge_turn',
            'challenger_id': 'challenger-1',
            'defender_id': 'defender-1',
            'challenger_name': 'Ari',
            'prompt': prompt,
            'round': 1,
            'phase': 'responder_turn',
          },
          // What pvpLastChallengeRawFromState joins from the GET.
          carryoverText: '$scene\n$move',
          round: 1,
        );

    expect(started, isTrue);
    expect(fake.opponentNarrative, '$scene\n$move');
    expect(fake.movePrompt, prompt);
    // `_startCombat` seeds the first combat bubble from openerDialogue
    // after the intro — it must not be the prompt alone.
    expect(fake.payload?.opponent.openerDialogue, fake.opponentNarrative);
    expect(fake.payload?.opponent.name, 'Ari');
  });
}
