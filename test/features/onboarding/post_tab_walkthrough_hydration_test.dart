import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/onboarding/persistence/onboarding_progress_record.dart';
import 'package:noa/features/onboarding/providers/post_tab_walkthrough_provider.dart';

void main() {
  group('normalizeHydratedPostTabFlow', () {
    PostTabWalkthroughPersistSlice sliceWithFlow(PostTabInviteFlow flow) {
      return PostTabWalkthroughPersistSlice(
        worldCoachDone: true,
        miniCoachDone: true,
        flowIndex: flow.index,
      );
    }

    // Includes the retired swipe steps: they hydrate through attributesExit.
    test('rewinds mid-HUD attributes flows to attributesAwaitHome', () {
      for (final flow in [
        PostTabInviteFlow.attributesIntro,
        PostTabInviteFlow.attributesScroll,
        PostTabInviteFlow.attributesSwipeLeaderboard,
        PostTabInviteFlow.attributesSwipeWorldwide,
        PostTabInviteFlow.attributesExit,
      ]) {
        expect(
          normalizeHydratedPostTabFlow(sliceWithFlow(flow)),
          PostTabInviteFlow.attributesAwaitHome,
          reason: '$flow should rewind to tap-avatar entry',
        );
      }
    });

    test('tap intro steps resume on the same step after an app kill', () {
      for (final flow in kTourIntroFlows) {
        expect(
          normalizeHydratedPostTabFlow(
            PostTabWalkthroughPersistSlice(flowIndex: flow.index),
          ),
          flow,
          reason: '$flow should resume as-is',
        );
      }
    });

    test('retired tour steps resume on the step that now follows them', () {
      expect(
        normalizeHydratedPostTabFlow(
          PostTabWalkthroughPersistSlice(
            flowIndex: PostTabInviteFlow.postGenesisEmbryo.index,
          ),
        ),
        PostTabInviteFlow.postGenesisSettings,
      );
      expect(
        normalizeHydratedPostTabFlow(
          PostTabWalkthroughPersistSlice(
            flowIndex: PostTabInviteFlow.postGenesisLocalMap.index,
          ),
        ),
        PostTabInviteFlow.postGenesisSettings,
      );
      // Building-blocks sheet only shows on MiniApps; cold start → swipe back.
      expect(
        normalizeHydratedPostTabFlow(
          PostTabWalkthroughPersistSlice(
            worldCoachDone: true,
            flowIndex: PostTabInviteFlow.miniNodesIntro.index,
          ),
        ),
        PostTabInviteFlow.postGenesisReturnHomeAwait,
      );
      expect(kTourIntroFlows, [
        PostTabInviteFlow.postGenesisWelcome,
        PostTabInviteFlow.postGenesisSettings,
      ]);
      expect(
        normalizeHydratedPostTabFlow(
          PostTabWalkthroughPersistSlice(
            flowIndex: PostTabInviteFlow.postGenesisCharacters.index,
          ),
        ),
        PostTabInviteFlow.postGenesisPinchGlobal,
      );
      expect(
        kTourIntroFlows,
        isNot(contains(PostTabInviteFlow.postGenesisEmbryo)),
      );
    });

    test('Global search resumes at pinch-to-Global (map reopens on Local)', () {
      expect(
        normalizeHydratedPostTabFlow(
          PostTabWalkthroughPersistSlice(
            flowIndex: PostTabInviteFlow.postGenesisGlobalSearch.index,
          ),
        ),
        PostTabInviteFlow.postGenesisPinchGlobal,
      );
    });

    test('old post-pinch embryo step resumes at the MiniApps swipe', () {
      expect(
        normalizeHydratedPostTabFlow(
          PostTabWalkthroughPersistSlice(
            flowIndex: PostTabInviteFlow.postGenesisAttributes.index,
          ),
        ),
        PostTabInviteFlow.miniSwipeDialog,
      );
    });

    test('intro steps are blocking coaches in the world-map tour', () {
      for (final flow in kTourIntroFlows) {
        final state = PostTabWalkthroughState(hydrated: true, flow: flow);
        expect(state.isTabCoachActive, isTrue, reason: '$flow');
        expect(state.isWorldMapTourActive, isTrue, reason: '$flow');
      }
    });

    test('clears stale attributes flow when attributesCoachDone is true', () {
      expect(
        normalizeHydratedPostTabFlow(
          PostTabWalkthroughPersistSlice(
            worldCoachDone: true,
            miniCoachDone: true,
            attributesCoachDone: true,
            flowIndex: PostTabInviteFlow.attributesSwipeLeaderboard.index,
          ),
        ),
        PostTabInviteFlow.idle,
      );
    });

    test('keeps attributesAwaitHome when tour not finished', () {
      expect(
        normalizeHydratedPostTabFlow(
          sliceWithFlow(PostTabInviteFlow.attributesAwaitHome),
        ),
        PostTabInviteFlow.attributesAwaitHome,
      );
    });

    test('forces idle when all tour flags are done', () {
      expect(
        normalizeHydratedPostTabFlow(
          PostTabWalkthroughPersistSlice(
            worldCoachDone: true,
            miniCoachDone: true,
            attributesCoachDone: true,
            flowIndex: PostTabInviteFlow.attributesScroll.index,
          ),
        ),
        PostTabInviteFlow.idle,
      );
    });
  });

  group('PostTabWalkthroughState.isPostTabWalkthroughComplete', () {
    test('true only when hydrated, tours done, and idle', () {
      const complete = PostTabWalkthroughState(
        hydrated: true,
        worldCoachDone: true,
        miniCoachDone: true,
        attributesCoachDone: true,
      );
      expect(complete.isPostTabWalkthroughComplete, isTrue);

      expect(
        complete
            .copyWith(flow: PostTabInviteFlow.attributesAwaitHome)
            .isPostTabWalkthroughComplete,
        isFalse,
      );
      expect(
        complete
            .copyWith(attributesCoachDone: false)
            .isPostTabWalkthroughComplete,
        isFalse,
      );
    });
  });

  group('isAttributesHudTourFlow', () {
    test('includes HUD substeps but not awaitHome', () {
      expect(
        isAttributesHudTourFlow(PostTabInviteFlow.attributesIntro),
        isTrue,
      );
      expect(isAttributesHudTourFlow(PostTabInviteFlow.attributesExit), isTrue);
      expect(
        isAttributesHudTourFlow(PostTabInviteFlow.attributesSwipeLeaderboard),
        isFalse,
      );
      expect(
        isAttributesHudTourFlow(PostTabInviteFlow.attributesAwaitHome),
        isFalse,
      );
      expect(isAttributesHudTourFlow(PostTabInviteFlow.idle), isFalse);
    });
  });

  group('isOnboardedNamedAccount', () {
    test('true when Halo onboarded and genesis named', () {
      expect(
        isOnboardedNamedAccount(
          isUserOnboarded: true,
          isGenesisCompleted: true,
        ),
        isTrue,
      );
    });

    test('false before naming so new users still get tours', () {
      expect(
        isOnboardedNamedAccount(
          isUserOnboarded: true,
          isGenesisCompleted: false,
        ),
        isFalse,
      );
    });
  });

  group('shouldSkipPostTabToursForReturningUser', () {
    test('true for already-onboarded reinstall with empty local slice', () {
      expect(
        shouldSkipPostTabToursForReturningUser(
          isUserOnboarded: true,
          isAvatarNamed: true,
          neverStarted: true,
          onboardedFlippedThisSession: false,
        ),
        isTrue,
      );
    });

    test('false when Halo onboarding completed this session', () {
      expect(
        shouldSkipPostTabToursForReturningUser(
          isUserOnboarded: true,
          isAvatarNamed: true,
          neverStarted: true,
          onboardedFlippedThisSession: true,
        ),
        isFalse,
      );
    });

    test('false when local tour already started', () {
      expect(
        shouldSkipPostTabToursForReturningUser(
          isUserOnboarded: true,
          isAvatarNamed: true,
          neverStarted: false,
          onboardedFlippedThisSession: false,
        ),
        isFalse,
      );
    });

    test('false while setup is done but the avatar is not named yet', () {
      // Tour runs after naming — a restart mid first run must keep it.
      expect(
        shouldSkipPostTabToursForReturningUser(
          isUserOnboarded: true,
          isAvatarNamed: false,
          neverStarted: true,
          onboardedFlippedThisSession: false,
        ),
        isFalse,
      );
    });

    test('false when onboarding is not complete', () {
      expect(
        shouldSkipPostTabToursForReturningUser(
          isUserOnboarded: false,
          isAvatarNamed: true,
          neverStarted: true,
          onboardedFlippedThisSession: false,
        ),
        isFalse,
      );
    });
  });

  group('isPostTabWalkthroughNeverStarted', () {
    test('true for fresh slice', () {
      expect(
        isPostTabWalkthroughNeverStarted(
          worldCoachDone: false,
          miniCoachDone: false,
          attributesCoachDone: false,
          worldInviteCleared: false,
          miniInviteCleared: false,
          flowIndex: null,
        ),
        isTrue,
      );
    });

    test('false once any tour flag is set', () {
      expect(
        isPostTabWalkthroughNeverStarted(
          worldCoachDone: true,
          miniCoachDone: false,
          attributesCoachDone: false,
          worldInviteCleared: false,
          miniInviteCleared: false,
          flowIndex: null,
        ),
        isFalse,
      );
    });
  });
}
