import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/avatar/embryo/hatching_state_provider.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/avatar/genesis/notifications/genesis_hatch_notification_handler.dart';

void main() {
  group('shouldRecoverGenesisNamingFromAvatarReady', () {
    test('true when name prompt load error is set', () {
      expect(
        shouldRecoverGenesisNamingFromAvatarReady(
          genesisSubmitError: InteractionConstants.genesisNamePromptLoadError,
          showingQuestionnaire: true,
          v3CurrentStep: GenesisV3Steps.nameStep,
          v3Scenario: null,
        ),
        isTrue,
      );
    });

    test('true when name step is stuck empty without farewell or load', () {
      expect(
        shouldRecoverGenesisNamingFromAvatarReady(
          genesisSubmitError: null,
          showingQuestionnaire: true,
          v3CurrentStep: GenesisV3Steps.nameStep,
          v3Scenario: '   ',
          pendingGenesisCheck: false,
          v3SystemResponse: null,
        ),
        isTrue,
      );
    });

    test('false while name prompt is still loading', () {
      expect(
        shouldRecoverGenesisNamingFromAvatarReady(
          genesisSubmitError: null,
          showingQuestionnaire: true,
          v3CurrentStep: GenesisV3Steps.nameStep,
          v3Scenario: null,
          pendingGenesisCheck: true,
        ),
        isFalse,
      );
    });

    test('false during post-name farewell', () {
      expect(
        shouldRecoverGenesisNamingFromAvatarReady(
          genesisSubmitError: null,
          showingQuestionnaire: true,
          v3CurrentStep: GenesisV3Steps.nameStep,
          v3Scenario: null,
          v3SystemResponse: 'Nice to meet you, Lumen.',
          nameFarewellPending: true,
        ),
        isFalse,
      );
    });

    test('false when name prompt is already loaded', () {
      expect(
        shouldRecoverGenesisNamingFromAvatarReady(
          genesisSubmitError: null,
          showingQuestionnaire: true,
          v3CurrentStep: GenesisV3Steps.nameStep,
          v3Scenario: 'What will you call me?',
        ),
        isFalse,
      );
    });
  });

  group('isGenesisHatchMidCeremony', () {
    test('true for blasting phase', () {
      expect(
        isGenesisHatchMidCeremony(
          genesisHatchRevealPending: false,
          hatching: HatchingPhase.blasting,
          showingQuestionnaire: false,
          genesisSubmitError: null,
          v3Scenario: null,
        ),
        isTrue,
      );
    });

    test('false for naming load error (recoverable, not mid-ceremony)', () {
      expect(
        isGenesisHatchMidCeremony(
          genesisHatchRevealPending: false,
          hatching: HatchingPhase.idle,
          showingQuestionnaire: true,
          genesisSubmitError: InteractionConstants.genesisNamePromptLoadError,
          v3Scenario: null,
        ),
        isFalse,
      );
    });

    test('true while name prompt is loading', () {
      expect(
        isGenesisHatchMidCeremony(
          genesisHatchRevealPending: false,
          hatching: HatchingPhase.idle,
          showingQuestionnaire: true,
          genesisSubmitError: null,
          v3Scenario: null,
          pendingGenesisCheck: true,
        ),
        isTrue,
      );
    });

    test('true during farewell system response', () {
      expect(
        isGenesisHatchMidCeremony(
          genesisHatchRevealPending: false,
          hatching: HatchingPhase.idle,
          showingQuestionnaire: true,
          genesisSubmitError: null,
          v3Scenario: null,
          v3SystemResponse: 'Nice to meet you.',
        ),
        isTrue,
      );
    });

    test('true when active name prompt has scenario', () {
      expect(
        isGenesisHatchMidCeremony(
          genesisHatchRevealPending: false,
          hatching: HatchingPhase.idle,
          showingQuestionnaire: true,
          genesisSubmitError: null,
          v3Scenario: 'Name me',
        ),
        isTrue,
      );
    });
  });

  group('shouldPreserveExpandedChatForGenesisCeremony', () {
    test('true when meet prompt just started after Avatar Ready', () {
      expect(
        shouldPreserveExpandedChatForGenesisCeremony(
          showingQuestionnaire: true,
          genesisHatchRevealPending: false,
          v3State: GenesisV3State.hatched,
          genesisHatchMeetPrompt: 'Meet your avatar',
        ),
        isTrue,
      );
    });

    test('true during hatch naming questionnaire', () {
      expect(
        shouldPreserveExpandedChatForGenesisCeremony(
          showingQuestionnaire: true,
          genesisHatchRevealPending: false,
          v3State: GenesisV3State.hatched,
          genesisHatchMeetPrompt: null,
        ),
        isTrue,
      );
    });

    test('false for normal expanded chat after Genesis Q4', () {
      expect(
        shouldPreserveExpandedChatForGenesisCeremony(
          showingQuestionnaire: false,
          genesisHatchRevealPending: false,
          v3State: GenesisV3State.readyToHatch,
          genesisHatchMeetPrompt: null,
        ),
        isFalse,
      );
    });
  });
}
