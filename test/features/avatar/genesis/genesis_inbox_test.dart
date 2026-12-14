import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/avatar/genesis/genesis_inbox.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/models/api/avatar_images.dart';
import 'package:noa/models/api/user_profile_detail.dart';
import 'package:noa/models/records/notification.dart';

InboxNotification _assistantInbox({required String id, String? payload}) {
  final now = DateTime.now().toIso8601String();
  return InboxNotification(
    id: id,
    userId: 'user-1',
    title: 'Genesis',
    body: 'Answer',
    type: NotificationType.inApp,
    category: NotificationCategory.assistant,
    payload: payload,
    read: false,
    dismissed: false,
    dismissable: true,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  group('isGenesisStepInboxPayload', () {
    test('accepts genesis_step_complete and ready_to_hatch', () {
      expect(
        isGenesisStepInboxPayload({'type': GenesisFcmTypes.stepComplete}),
        isTrue,
      );
      expect(
        isGenesisStepInboxPayload({'type': GenesisFcmTypes.readyToHatch}),
        isTrue,
      );
    });

    test('rejects hatch_completed', () {
      expect(
        isGenesisStepInboxPayload({'type': GenesisFcmTypes.hatchCompleted}),
        isFalse,
      );
    });

    test('rejects hatch_failed (not a Genesis question)', () {
      expect(
        isGenesisStepInboxPayload({
          'type': GenesisFcmTypes.hatchFailed,
          'category': 'genesis',
        }),
        isFalse,
      );
    });

    test('accepts category genesis or onboarding_step', () {
      expect(isGenesisStepInboxPayload({'category': 'genesis'}), isTrue);
      expect(isGenesisStepInboxPayload({'onboarding_step': 3}), isTrue);
    });
  });

  group('isGenesisStepInboxNotification', () {
    test('matches assistant row with genesis step payload', () {
      final n = _assistantInbox(
        id: '42',
        payload: jsonEncode({'type': GenesisFcmTypes.stepComplete}),
      );
      expect(isGenesisStepInboxNotification(n), isTrue);
    });

    test('rejects hatch_completed payload', () {
      final n = _assistantInbox(
        id: '43',
        payload: jsonEncode({
          'type': GenesisFcmTypes.hatchCompleted,
          'system_response': 'Meet your avatar',
        }),
      );
      expect(isGenesisStepInboxNotification(n), isFalse);
    });

    test('rejects non-assistant category', () {
      final now = DateTime.now().toIso8601String();
      final n = InboxNotification(
        id: '44',
        userId: 'user-1',
        title: 'Game',
        body: '',
        type: NotificationType.inApp,
        category: NotificationCategory.game,
        read: false,
        dismissed: false,
        dismissable: true,
        createdAt: now,
        updatedAt: now,
      );
      expect(isGenesisStepInboxNotification(n), isFalse);
    });
  });

  group('stagedInboxRawForGenesisPost', () {
    test('uses step staged id before name step', () {
      expect(
        stagedInboxRawForGenesisPost(
          onboardingStep: 3,
          nameStep: GenesisV3Steps.nameStep,
          stepStagedId: '100',
          hatchPendingId: '200',
        ),
        '100',
      );
    });

    test('uses hatch pending id at name step and above', () {
      expect(
        stagedInboxRawForGenesisPost(
          onboardingStep: GenesisV3Steps.nameStep,
          nameStep: GenesisV3Steps.nameStep,
          stepStagedId: '100',
          hatchPendingId: '200',
        ),
        '200',
      );
    });
  });

  group('nextGenesisStepInboxStagedId', () {
    test('does not re-stage id already sent on POST', () {
      expect(
        nextGenesisStepInboxStagedId(
          consumedOnPost: '42',
          fromFcmResponse: '42',
        ),
        isNull,
      );
    });

    test('stages new id from FCM', () {
      expect(
        nextGenesisStepInboxStagedId(
          consumedOnPost: '42',
          fromFcmResponse: '43',
        ),
        '43',
      );
    });
  });

  group('cachedPortraitLooksNamedHatched', () {
    test('true when onboarded with url and name', () {
      expect(
        cachedPortraitLooksNamedHatched(
          avatarUrl: 'https://cdn.example/a.png',
          avatarName: 'Lumen',
          isUserOnboarded: true,
        ),
        isTrue,
      );
    });

    test('false without url even if named and onboarded', () {
      expect(
        cachedPortraitLooksNamedHatched(
          avatarUrl: '',
          avatarName: 'Lumen',
          isUserOnboarded: true,
        ),
        isFalse,
      );
    });

    test('false when not onboarded', () {
      expect(
        cachedPortraitLooksNamedHatched(
          avatarUrl: 'https://cdn.example/a.png',
          avatarName: 'Lumen',
          isUserOnboarded: false,
        ),
        isFalse,
      );
    });
  });

  group('profileGenesisNamingComplete', () {
    // noaapi: isGenesisCompleted = onboarding_step >= 4 and avatarName falls
    // back to the account name — neither means the avatar was named.
    test('false at ready_to_hatch even with account-name fallback', () {
      const profile = UserProfileDetail(
        isUserOnboarded: true,
        isGenesisCompleted: true,
        genesisState: 'ready_to_hatch',
        genesisOnboardingStep: GenesisV3Steps.lastStoryStep,
        avatarName: 'Robin',
      );
      expect(profileGenesisNamingComplete(profile), isFalse);
      expect(profileAwaitingGenesisNaming(profile), isFalse);
    });

    test('hatched before step 5 is awaiting naming, not named', () {
      const profile = UserProfileDetail(
        isUserOnboarded: true,
        isGenesisCompleted: true,
        genesisState: 'hatched',
        genesisOnboardingStep: GenesisV3Steps.lastStoryStep,
        avatarName: 'Robin',
      );
      expect(profileGenesisNamingComplete(profile), isFalse);
      expect(profileAwaitingGenesisNaming(profile), isTrue);
    });

    test('hatched at step 5 is named', () {
      const profile = UserProfileDetail(
        isGenesisCompleted: true,
        genesisState: 'hatched',
        genesisOnboardingStep: GenesisV3Steps.nameStep,
        avatarName: 'Lumen',
      );
      expect(profileGenesisNamingComplete(profile), isTrue);
      expect(profileAwaitingGenesisNaming(profile), isFalse);
    });
  });

  group('shouldExposeHatchedAvatarBytes', () {
    const idle = (
      showingQuestionnaire: false,
      genesisHatchRevealPending: false,
      genesisHatchMeetPrompt: null,
      v3CurrentStep: 0,
      hatchingInProgress: false,
    );

    test('null profile keeps embryo (no cache yet)', () {
      expect(
        shouldExposeHatchedAvatarBytes(
          profile: null,
          showingQuestionnaire: idle.showingQuestionnaire,
          genesisHatchRevealPending: idle.genesisHatchRevealPending,
          genesisHatchMeetPrompt: idle.genesisHatchMeetPrompt,
          v3CurrentStep: idle.v3CurrentStep,
          hatchingInProgress: idle.hatchingInProgress,
        ),
        isFalse,
      );
    });

    test('returning named onboarded hatched exposes bytes', () {
      const profile = UserProfileDetail(
        isUserOnboarded: true,
        isGenesisCompleted: true,
        genesisState: 'hatched',
        genesisOnboardingStep: GenesisV3Steps.nameStep,
        avatarName: 'Lumen',
        avatarImages: AvatarImages(
          avatarId: 'a',
          avatarVersion: 1,
          avatars: AvatarSizeUrls(medium: 'https://cdn.example/a.png'),
        ),
      );
      expect(
        shouldExposeHatchedAvatarBytes(
          profile: profile,
          showingQuestionnaire: idle.showingQuestionnaire,
          genesisHatchRevealPending: idle.genesisHatchRevealPending,
          genesisHatchMeetPrompt: idle.genesisHatchMeetPrompt,
          v3CurrentStep: idle.v3CurrentStep,
          hatchingInProgress: idle.hatchingInProgress,
        ),
        isTrue,
      );
    });

    test('questionnaire keeps embryo even if named portrait exists', () {
      const profile = UserProfileDetail(
        isUserOnboarded: true,
        isGenesisCompleted: true,
        genesisState: 'hatched',
        avatarName: 'Lumen',
        avatarImages: AvatarImages(
          avatarId: 'a',
          avatarVersion: 1,
          avatars: AvatarSizeUrls(medium: 'https://cdn.example/a.png'),
        ),
      );
      expect(
        shouldExposeHatchedAvatarBytes(
          profile: profile,
          showingQuestionnaire: true,
          genesisHatchRevealPending: false,
          genesisHatchMeetPrompt: null,
          v3CurrentStep: 1,
          hatchingInProgress: false,
        ),
        isFalse,
      );
    });

    test('chat hatched before naming keeps embryo', () {
      const profile = UserProfileDetail(
        isUserOnboarded: true,
        isGenesisCompleted: false,
        genesisState: 'hatched',
        avatarImages: AvatarImages(
          avatarId: 'a',
          avatarVersion: 1,
          avatars: AvatarSizeUrls(medium: 'https://cdn.example/a.png'),
        ),
      );
      expect(
        shouldExposeHatchedAvatarBytes(
          profile: profile,
          showingQuestionnaire: idle.showingQuestionnaire,
          genesisHatchRevealPending: idle.genesisHatchRevealPending,
          genesisHatchMeetPrompt: idle.genesisHatchMeetPrompt,
          v3CurrentStep: idle.v3CurrentStep,
          hatchingInProgress: idle.hatchingInProgress,
          chatGenesisState: GenesisV3State.hatched,
        ),
        isFalse,
      );
    });

    test('hatch reveal pending without blast keeps embryo', () {
      const profile = UserProfileDetail(
        isUserOnboarded: true,
        isGenesisCompleted: false,
        genesisState: 'hatched',
        avatarImages: AvatarImages(
          avatarId: 'a',
          avatarVersion: 1,
          avatars: AvatarSizeUrls(medium: 'https://cdn.example/a.png'),
        ),
      );
      expect(
        shouldExposeHatchedAvatarBytes(
          profile: profile,
          showingQuestionnaire: false,
          genesisHatchRevealPending: true,
          genesisHatchMeetPrompt: null,
          v3CurrentStep: GenesisV3Steps.lastStoryStep,
          hatchingInProgress: false,
          chatGenesisState: GenesisV3State.hatched,
        ),
        isFalse,
      );
      expect(
        shouldExposeHatchedAvatarBytes(
          profile: profile,
          showingQuestionnaire: false,
          genesisHatchRevealPending: true,
          genesisHatchMeetPrompt: null,
          v3CurrentStep: GenesisV3Steps.lastStoryStep,
          hatchingInProgress: true,
          chatGenesisState: GenesisV3State.hatched,
        ),
        isTrue,
      );
    });

    test('genesis completed without a name keeps embryo', () {
      const profile = UserProfileDetail(
        isUserOnboarded: true,
        isGenesisCompleted: true,
        genesisState: 'hatched',
        avatarImages: AvatarImages(
          avatarId: 'a',
          avatarVersion: 1,
          avatars: AvatarSizeUrls(medium: 'https://cdn.example/a.png'),
        ),
      );
      expect(profileGenesisNamingComplete(profile), isFalse);
      expect(
        shouldExposeHatchedAvatarBytes(
          profile: profile,
          showingQuestionnaire: idle.showingQuestionnaire,
          genesisHatchRevealPending: idle.genesisHatchRevealPending,
          genesisHatchMeetPrompt: idle.genesisHatchMeetPrompt,
          v3CurrentStep: idle.v3CurrentStep,
          hatchingInProgress: idle.hatchingInProgress,
        ),
        isFalse,
      );
    });

    test('name step with ready scenario exposes portrait', () {
      const profile = UserProfileDetail(
        isUserOnboarded: true,
        isGenesisCompleted: false,
        genesisState: 'hatched',
        avatarImages: AvatarImages(
          avatarId: 'a',
          avatarVersion: 1,
          avatars: AvatarSizeUrls(medium: 'https://cdn.example/a.png'),
        ),
      );
      expect(
        shouldExposeHatchedAvatarBytes(
          profile: profile,
          showingQuestionnaire: true,
          genesisHatchRevealPending: false,
          genesisHatchMeetPrompt: null,
          v3CurrentStep: GenesisV3Steps.nameStep,
          hatchingInProgress: false,
          namePromptReady: true,
          namePromptLoadFailed: false,
        ),
        isTrue,
      );
    });

    test('name step load failed keeps embryo', () {
      const profile = UserProfileDetail(
        isUserOnboarded: true,
        isGenesisCompleted: false,
        genesisState: 'hatched',
        avatarImages: AvatarImages(
          avatarId: 'a',
          avatarVersion: 1,
          avatars: AvatarSizeUrls(medium: 'https://cdn.example/a.png'),
        ),
      );
      expect(
        shouldExposeHatchedAvatarBytes(
          profile: profile,
          showingQuestionnaire: true,
          genesisHatchRevealPending: false,
          genesisHatchMeetPrompt: null,
          v3CurrentStep: GenesisV3Steps.nameStep,
          hatchingInProgress: false,
          namePromptReady: false,
          namePromptLoadFailed: true,
        ),
        isFalse,
      );
    });

    test('name step waiting for scenario keeps embryo', () {
      const profile = UserProfileDetail(
        isUserOnboarded: true,
        isGenesisCompleted: false,
        genesisState: 'hatched',
        avatarImages: AvatarImages(
          avatarId: 'a',
          avatarVersion: 1,
          avatars: AvatarSizeUrls(medium: 'https://cdn.example/a.png'),
        ),
      );
      expect(
        shouldExposeHatchedAvatarBytes(
          profile: profile,
          showingQuestionnaire: true,
          genesisHatchRevealPending: false,
          genesisHatchMeetPrompt: null,
          v3CurrentStep: GenesisV3Steps.nameStep,
          hatchingInProgress: false,
          namePromptReady: false,
          namePromptLoadFailed: false,
        ),
        isFalse,
      );
    });

    group('after the hatch reveal played this session', () {
      const hatchedNotNamed = UserProfileDetail(
        isUserOnboarded: true,
        genesisState: 'hatched',
        genesisOnboardingStep: GenesisV3Steps.nameStep - 1,
      );

      test('name prompt not ready keeps the avatar, not the embryo', () {
        expect(
          shouldExposeHatchedAvatarBytes(
            profile: hatchedNotNamed,
            showingQuestionnaire: true,
            genesisHatchRevealPending: false,
            genesisHatchMeetPrompt: null,
            v3CurrentStep: GenesisV3Steps.nameStep,
            hatchingInProgress: false,
            namePromptReady: false,
            hatchRevealedThisSession: true,
          ),
          isTrue,
        );
      });

      test('meet prompt keeps the avatar', () {
        expect(
          shouldExposeHatchedAvatarBytes(
            profile: hatchedNotNamed,
            showingQuestionnaire: false,
            genesisHatchRevealPending: false,
            genesisHatchMeetPrompt: 'Meet your avatar',
            v3CurrentStep: GenesisV3Steps.nameStep,
            hatchingInProgress: false,
            hatchRevealedThisSession: true,
          ),
          isTrue,
        );
      });

      test('profile not yet reloaded as named keeps the avatar', () {
        expect(
          shouldExposeHatchedAvatarBytes(
            profile: hatchedNotNamed,
            showingQuestionnaire: false,
            genesisHatchRevealPending: false,
            genesisHatchMeetPrompt: null,
            v3CurrentStep: 0,
            hatchingInProgress: false,
            hatchRevealedThisSession: true,
          ),
          isTrue,
        );
      });

      test('still waiting to hatch keeps the embryo', () {
        const readyToHatch = UserProfileDetail(
          isUserOnboarded: true,
          genesisState: 'ready_to_hatch',
        );
        expect(
          shouldExposeHatchedAvatarBytes(
            profile: readyToHatch,
            showingQuestionnaire: false,
            genesisHatchRevealPending: false,
            genesisHatchMeetPrompt: null,
            v3CurrentStep: 0,
            hatchingInProgress: false,
            hatchRevealedThisSession: true,
          ),
          isFalse,
        );
      });
    });
  });

  group('genesisInteractAllowsOmittedUserResponse', () {
    test('story steps may omit user_response', () {
      expect(genesisInteractAllowsOmittedUserResponse(0), isTrue);
      expect(genesisInteractAllowsOmittedUserResponse(1), isTrue);
      expect(
        genesisInteractAllowsOmittedUserResponse(GenesisV3Steps.lastStoryStep),
        isTrue,
      );
    });

    test('name step must not POST without user_response', () {
      expect(
        genesisInteractAllowsOmittedUserResponse(GenesisV3Steps.nameStep),
        isFalse,
      );
      expect(genesisInteractAllowsOmittedUserResponse(6), isFalse);
    });
  });

  group('firstNonEmptyGenesisNameScenario', () {
    test('prefers staged FCM over inbox and profile', () {
      expect(
        firstNonEmptyGenesisNameScenario(
          stagedFcm: '  from fcm  ',
          inbox: 'from inbox',
          profile: 'from profile',
        ),
        'from fcm',
      );
    });

    test('falls back to inbox then profile', () {
      expect(
        firstNonEmptyGenesisNameScenario(
          stagedFcm: '  ',
          inbox: 'from inbox',
          profile: 'from profile',
        ),
        'from inbox',
      );
      expect(
        firstNonEmptyGenesisNameScenario(
          stagedFcm: null,
          inbox: '',
          profile: 'from profile',
        ),
        'from profile',
      );
    });

    test('null when every source is blank', () {
      expect(
        firstNonEmptyGenesisNameScenario(
          stagedFcm: ' ',
          inbox: null,
          profile: '',
        ),
        isNull,
      );
    });
  });

  group('chatShowsGenesisNameFarewell', () {
    test('true on name step with system copy and no scenario', () {
      expect(
        chatShowsGenesisNameFarewell(
          v3CurrentStep: GenesisV3Steps.nameStep,
          v3Scenario: null,
          v3SystemResponse: 'Nice to meet you, tarantu.',
        ),
        isTrue,
      );
    });

    test('false while the name prompt is showing', () {
      expect(
        chatShowsGenesisNameFarewell(
          v3CurrentStep: GenesisV3Steps.nameStep,
          v3Scenario: 'What will you call me?',
          v3SystemResponse: null,
        ),
        isFalse,
      );
    });

    test('false during story steps', () {
      expect(
        chatShowsGenesisNameFarewell(
          v3CurrentStep: GenesisV3Steps.lastStoryStep,
          v3Scenario: null,
          v3SystemResponse: 'The forge glows.',
        ),
        isFalse,
      );
    });
  });

  group('genesisAllowsStoryInteract', () {
    test('true while answering Q1–Q4', () {
      expect(
        genesisAllowsStoryInteract(
          chatState: GenesisV3State.answering,
          profileStateString: 'answering',
          awaitingNaming: false,
          namingComplete: false,
        ),
        isTrue,
      );
    });

    test('false after hatch even if cached chat still looks notStarted', () {
      expect(
        genesisAllowsStoryInteract(
          chatState: GenesisV3State.notStarted,
          profileStateString: 'hatched',
          awaitingNaming: false,
          namingComplete: false,
        ),
        isFalse,
      );
    });

    test('true for leftover hatch FCM while story questions remain', () {
      expect(
        genesisAllowsStoryInteract(
          chatState: GenesisV3State.notStarted,
          profileStateString: 'answering',
          awaitingNaming: false,
          namingComplete: false,
        ),
        isTrue,
      );
    });

    test('false after local naming success', () {
      expect(
        genesisAllowsStoryInteract(
          chatState: GenesisV3State.hatched,
          profileStateString: 'hatched',
          awaitingNaming: true,
          namingComplete: true,
        ),
        isFalse,
      );
    });

    test('false at ready_to_hatch', () {
      expect(
        genesisAllowsStoryInteract(
          chatState: GenesisV3State.answering,
          profileStateString: 'ready_to_hatch',
          awaitingNaming: false,
          namingComplete: false,
        ),
        isFalse,
      );
    });
  });
}
