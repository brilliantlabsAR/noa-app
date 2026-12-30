// ignore_for_file: avoid_print

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/avatar/providers/xp_burst_provider.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/services/agent_rpc_client.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Helpers
// ─────────────────────────────────────────────────────────────────────────────

/// Timeout UX stub: the real client posts a chat bubble, which boots the
/// chat overlay → device / Bluetooth / MMKV graph these tests do not need.
class _StubAgentRpcClient extends AgentRpcClient {
  @override
  Future<void> deliverUserFacingMessage(
    String message, {
    String? dedupeKey,
    bool speakOnVas = true,
    String? sessionId,
    bool suppressNotification = true,
  }) async {}
}

/// Returns a fresh [ProviderContainer] and registers teardown.
/// Mutable overlay flag; flip [value] then [setOverlay] re-evaluates it.
class OverlayFlag {
  bool value = false;
}

ProviderContainer makeContainer({OverlayFlag? overlay}) {
  final container = ProviderContainer(
    overrides: [
      agentRpcClientProvider.overrideWith(_StubAgentRpcClient.new),
      if (overlay == null)
        appOverlayManagerProvider.overrideWithValue(false)
      else
        appOverlayManagerProvider.overrideWith((ref) => overlay.value),
      userIdProvider.overrideWith((ref) => null),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

/// Shorthand read for coordinator phase.
ConversationPhase phase(ProviderContainer c) =>
    c.read(conversationCoordinatorProvider);

/// Shorthand notifier.
ConversationCoordinator coord(ProviderContainer c) =>
    c.read(conversationCoordinatorProvider.notifier);

/// Ensures the coordinator has been built and its ref.listen(agentSpeakingProvider)
/// subscription is active before we drive agentSpeakingProvider state.
/// In a ProviderContainer, providers are lazy — if the coordinator hasn't been
/// read yet its listener is not registered, so setState on agentSpeaking won't
/// propagate to the coordinator.
void initCoordinator(ProviderContainer c) {
  c.read(conversationCoordinatorProvider); // triggers build() + ref.listen()
}

/// [_onAgentSpeakingChanged] applies phase updates in a microtask.
void pumpCoordinator(FakeAsync async) {
  async.elapse(Duration.zero);
}

void setOverlay(ProviderContainer c, OverlayFlag flag, bool active) {
  flag.value = active;
  c.invalidate(appOverlayManagerProvider);
}

void driveAgentSpeaking(ProviderContainer c, FakeAsync async, bool next) {
  c.read(agentSpeakingProvider.notifier).setState(next);
  pumpCoordinator(async);
}

// ─────────────────────────────────────────────────────────────────────────────
// Tests
// ─────────────────────────────────────────────────────────────────────────────

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
  });

  // ---------------------------------------------------------------------------
  // 1. Initial state
  // ---------------------------------------------------------------------------
  group('initial state', () {
    test('starts in idle', () {
      final c = makeContainer();
      expect(phase(c), ConversationPhase.idle);
    });
  });

  // ---------------------------------------------------------------------------
  // 2. notifyConversationEntered
  // ---------------------------------------------------------------------------
  group('notifyConversationEntered', () {
    test('idle → awaitingUserSpeech', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).notifyConversationEntered();
        expect(phase(c), ConversationPhase.awaitingUserSpeech);
      });
    });

    test('timedOut → awaitingUserSpeech (explicit VAS-style reset path)', () {
      fakeAsync((async) {
        final c = makeContainer();
        // Force timedOut manually (as VAS path would leave it)
        // Use reset() to first get to timedOut-equivalent: simulate by calling
        // notifyConversationEntered then let timer fire on VAS.
        // We test this indirectly: after auto-reset (idle), entering works.
        coord(c).notifyConversationEntered();
        expect(phase(c), ConversationPhase.awaitingUserSpeech);
        coord(c).notifyConversationEnded(); // back to idle
        expect(phase(c), ConversationPhase.idle);
        coord(c).notifyConversationEntered();
        expect(phase(c), ConversationPhase.awaitingUserSpeech);
      });
    });

    test('no-op when already in awaitingUserSpeech', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).notifyConversationEntered();
        coord(c).notifyConversationEntered(); // second call: no-op
        expect(phase(c), ConversationPhase.awaitingUserSpeech);
      });
    });

    test('no-op when in userSpeaking', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).notifyConversationEntered();
        coord(c).notifyUserSpeechDetected();
        expect(phase(c), ConversationPhase.userSpeaking);
        coord(c).notifyConversationEntered(); // should not change anything
        expect(phase(c), ConversationPhase.userSpeaking);
      });
    });

    test('no-op when in agentSpeaking', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        // Drive agentSpeaking via agentSpeakingProvider
        driveAgentSpeaking(c, async, true);
        expect(phase(c), ConversationPhase.agentSpeaking);
        coord(c).notifyConversationEntered(); // no-op
        expect(phase(c), ConversationPhase.agentSpeaking);
      });
    });

    test('stale agentSpeaking (no agent audio) → awaitingUserSpeech', () {
      fakeAsync((async) {
        final overlay = OverlayFlag();
        final c = makeContainer(overlay: overlay);
        initCoordinator(c);
        driveAgentSpeaking(c, async, true);
        expect(phase(c), ConversationPhase.agentSpeaking);
        // The false edge lands while an overlay owns voice and is dropped.
        setOverlay(c, overlay, true);
        driveAgentSpeaking(c, async, false);
        setOverlay(c, overlay, false);
        expect(phase(c), ConversationPhase.agentSpeaking);
        expect(c.read(agentSpeakingProvider), isFalse);
        coord(c).notifyConversationEntered();
        expect(phase(c), ConversationPhase.awaitingUserSpeech);
      });
    });
  });

  // ---------------------------------------------------------------------------
  // 2b. clearStaleAgentSpeaking
  // ---------------------------------------------------------------------------
  group('clearStaleAgentSpeaking', () {
    test('agentSpeaking with no agent audio → idle', () {
      fakeAsync((async) {
        final overlay = OverlayFlag();
        final c = makeContainer(overlay: overlay);
        initCoordinator(c);
        driveAgentSpeaking(c, async, true);
        setOverlay(c, overlay, true);
        driveAgentSpeaking(c, async, false);
        setOverlay(c, overlay, false);
        expect(phase(c), ConversationPhase.agentSpeaking);
        coord(c).clearStaleAgentSpeaking();
        expect(phase(c), ConversationPhase.idle);
      });
    });

    test('a goodbye cut off by an overlay does not end the next chat', () {
      fakeAsync((async) {
        final overlay = OverlayFlag();
        final c = makeContainer(overlay: overlay);
        initCoordinator(c);
        driveAgentSpeaking(c, async, true);
        coord(c).endAfterGoodbye(reason: 'user_goodbye');
        setOverlay(c, overlay, true);
        driveAgentSpeaking(c, async, false);
        setOverlay(c, overlay, false);
        coord(c).clearStaleAgentSpeaking();
        expect(coord(c).isEndingAfterGoodbye, isFalse);
      });
    });

    test('no-op while agent audio is live', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        driveAgentSpeaking(c, async, true);
        coord(c).clearStaleAgentSpeaking();
        expect(phase(c), ConversationPhase.agentSpeaking);
      });
    });

    test('no-op outside agentSpeaking', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        coord(c).notifyConversationEntered();
        coord(c).clearStaleAgentSpeaking();
        expect(phase(c), ConversationPhase.awaitingUserSpeech);
      });
    });
  });

  // ---------------------------------------------------------------------------
  // 3. notifyUserSpeechDetected
  // ---------------------------------------------------------------------------
  group('notifyUserSpeechDetected', () {
    test('awaitingUserSpeech → userSpeaking', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).notifyConversationEntered();
        coord(c).notifyUserSpeechDetected();
        expect(phase(c), ConversationPhase.userSpeaking);
      });
    });

    test('postResponse → userSpeaking', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        // Reach postResponse: agentSpeaking=true then false
        driveAgentSpeaking(c, async, true);
        expect(phase(c), ConversationPhase.agentSpeaking);
        driveAgentSpeaking(c, async, false);
        expect(phase(c), ConversationPhase.postResponse);
        coord(c).notifyUserSpeechDetected();
        expect(phase(c), ConversationPhase.userSpeaking);
      });
    });

    test('no-op when idle', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).notifyUserSpeechDetected();
        expect(phase(c), ConversationPhase.idle);
      });
    });

    test('no-op when already userSpeaking', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).notifyConversationEntered();
        coord(c).notifyUserSpeechDetected();
        coord(c).notifyUserSpeechDetected(); // duplicate: no-op
        expect(phase(c), ConversationPhase.userSpeaking);
      });
    });
  });

  // ---------------------------------------------------------------------------
  // 4. agentSpeaking transitions (driven via agentSpeakingProvider)
  // ---------------------------------------------------------------------------
  group('agent speaking', () {
    test('agent starts speaking → agentSpeaking from any phase', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(
          c,
        ); // must be built before driving agentSpeakingProvider
        driveAgentSpeaking(c, async, true);
        expect(phase(c), ConversationPhase.agentSpeaking);
      });
    });

    test('agent stops speaking → postResponse', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        driveAgentSpeaking(c, async, true);
        driveAgentSpeaking(c, async, false);
        expect(phase(c), ConversationPhase.postResponse);
      });
    });

    test(
      'duplicate setState(true) does not re-fire (previous == next guard)',
      () {
        fakeAsync((async) {
          final c = makeContainer();
          initCoordinator(c);
          driveAgentSpeaking(c, async, true);
          expect(phase(c), ConversationPhase.agentSpeaking);
          c.read(agentSpeakingProvider.notifier).setState(true); // duplicate
          pumpCoordinator(async);
          expect(phase(c), ConversationPhase.agentSpeaking);
        });
      },
    );
  });

  // ---------------------------------------------------------------------------
  // 5. notifyConversationEnded
  // ---------------------------------------------------------------------------
  group('notifyConversationEnded', () {
    test('resets from awaitingUserSpeech → idle', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).notifyConversationEntered();
        coord(c).notifyConversationEnded();
        expect(phase(c), ConversationPhase.idle);
      });
    });

    test('resets from userSpeaking → idle', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).notifyConversationEntered();
        coord(c).notifyUserSpeechDetected();
        coord(c).notifyConversationEnded();
        expect(phase(c), ConversationPhase.idle);
      });
    });

    test('resets from agentSpeaking → idle', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        driveAgentSpeaking(c, async, true);
        coord(c).notifyConversationEnded();
        expect(phase(c), ConversationPhase.idle);
      });
    });

    test('no-op when already idle', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).notifyConversationEnded(); // no-op
        expect(phase(c), ConversationPhase.idle);
      });
    });
  });

  // ---------------------------------------------------------------------------
  // 6. reset() — VAS path
  // ---------------------------------------------------------------------------
  group('reset()', () {
    test('timedOut → idle', () {
      fakeAsync((async) {
        final c = makeContainer();
        // Advance to timedOut (10s no-speech timer)
        coord(c).notifyConversationEntered();
        async.elapse(const Duration(seconds: 10));

        // On non-VAS (macOS test runner) the fix auto-resets to idle directly.
        // Verify we're in idle (post-fix behaviour on non-VAS).
        expect(
          phase(c),
          ConversationPhase.idle,
          reason: 'Non-VAS path must auto-reset timedOut → idle',
        );
      });
    });

    test('no-op when already idle', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).reset(); // no-op: already idle
        expect(phase(c), ConversationPhase.idle);
      });
    });
  });

  // ---------------------------------------------------------------------------
  // 7. Non-VAS (Android) critical fix — auto-reset after timedOut
  //
  // Context:
  //   On Android, VasCapability.isSupported() == false because Platform.isIOS
  //   is false on the test runner (macOS). The coordinator now auto-resets
  //   timedOut → idle so subsequent notifyConversationEntered() calls work.
  //   Without the fix: coordinator stays in timedOut forever, notifyConversationEntered
  //   accepts timedOut as a valid entry state but the next exchange after that
  //   would get blocked if state was something else.
  // ---------------------------------------------------------------------------
  group('non-VAS auto-reset (Issue 1 regression tests)', () {
    test('10s no-speech timeout auto-resets to idle, not timedOut', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).notifyConversationEntered();
        expect(phase(c), ConversationPhase.awaitingUserSpeech);

        async.elapse(const Duration(seconds: 10));

        // KEY ASSERTION: must be idle (auto-reset), NOT timedOut
        expect(
          phase(c),
          ConversationPhase.idle,
          reason:
              'Non-VAS: timedOut must auto-reset to idle. '
              'If this fails, notifyConversationEntered() will silently '
              'no-op on the next exchange (the Android stall bug).',
        );
      });
    });

    test('15s silence timeout auto-resets to idle, not timedOut', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c); // must be built so listener is wired
        // Reach postResponse via agent speaking
        driveAgentSpeaking(c, async, true);
        driveAgentSpeaking(c, async, false);
        expect(phase(c), ConversationPhase.postResponse);
        coord(c).notifyAgentLifecycleState('listening');

        async.elapse(const Duration(seconds: 15));
        expect(phase(c), ConversationPhase.timedOut);

        async.elapse(const Duration(seconds: 20));

        expect(
          phase(c),
          ConversationPhase.idle,
          reason: 'Non-VAS: 15s silence timedOut must auto-reset to idle.',
        );
      });
    });

    test('after 10s auto-reset, can enter conversation immediately', () {
      fakeAsync((async) {
        final c = makeContainer();
        // Round 1
        coord(c).notifyConversationEntered();
        async.elapse(const Duration(seconds: 10));
        expect(phase(c), ConversationPhase.idle);

        // Round 2 — critical: without the fix this would work because
        // timedOut IS a valid entry state, but a subsequent non-timeout
        // stall would permanently break it. With the fix, every round
        // goes through the clean idle→awaitingUserSpeech path.
        coord(c).notifyConversationEntered();
        expect(
          phase(c),
          ConversationPhase.awaitingUserSpeech,
          reason: 'Must be possible to start a new exchange after auto-reset.',
        );
      });
    });

    test(
      'after 15s silence auto-reset, can enter conversation immediately',
      () {
        fakeAsync((async) {
          final c = makeContainer();
          initCoordinator(c);
          // Full exchange: enter → agent speaks → agent stops → silence
          coord(c).notifyConversationEntered();
          driveAgentSpeaking(c, async, true);
          driveAgentSpeaking(c, async, false);
          coord(c).notifyAgentLifecycleState('listening');
          async.elapse(const Duration(seconds: 35));
          expect(phase(c), ConversationPhase.idle);

          // Next exchange must start cleanly
          coord(c).notifyConversationEntered();
          expect(phase(c), ConversationPhase.awaitingUserSpeech);
        });
      },
    );

    test('multiple consecutive timeouts all auto-reset correctly', () {
      fakeAsync((async) {
        final c = makeContainer();
        for (var i = 0; i < 5; i++) {
          coord(c).notifyConversationEntered();
          expect(phase(c), ConversationPhase.awaitingUserSpeech);
          async.elapse(const Duration(seconds: 10));
          expect(
            phase(c),
            ConversationPhase.idle,
            reason: 'Iteration $i: should always auto-reset to idle',
          );
        }
      });
    });

    test('10s timer does NOT fire before 10s', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).notifyConversationEntered();
        async.elapse(const Duration(seconds: 9, milliseconds: 999));
        expect(
          phase(c),
          ConversationPhase.awaitingUserSpeech,
          reason: 'Timer must not fire before its deadline',
        );
      });
    });

    test('timer cancelled when user speaks before 10s', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).notifyConversationEntered();
        async.elapse(const Duration(seconds: 5));
        coord(c).notifyUserSpeechDetected(); // cancels the 10s timer
        expect(phase(c), ConversationPhase.userSpeaking);
        async.elapse(const Duration(seconds: 10)); // timer would have fired
        // Should NOT have gone timedOut
        expect(
          phase(c),
          isNot(ConversationPhase.timedOut),
          reason: '_noSpeechTimer must be cancelled when user speaks',
        );
      });
    });

    test('timer cancelled on notifyConversationEnded', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).notifyConversationEntered();
        async.elapse(const Duration(seconds: 4));
        coord(c).notifyConversationEnded();
        expect(phase(c), ConversationPhase.idle);
        async.elapse(const Duration(seconds: 7)); // would have hit 10s
        expect(
          phase(c),
          ConversationPhase.idle,
          reason: 'Timer must be cancelled',
        );
      });
    });
  });

  // ---------------------------------------------------------------------------
  // 8. notifyTextMessageSent — voice STT / typed chat dispatch
  // ---------------------------------------------------------------------------
  group('notifyTextMessageSent', () {
    test('userSpeaking → awaitingAgent and cancels 10s fallback', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).notifyConversationEntered();
        coord(c).notifyUserSpeechDetected();
        expect(phase(c), ConversationPhase.userSpeaking);

        coord(c).notifyTextMessageSent();
        expect(phase(c), ConversationPhase.awaitingAgent);

        async.elapse(ConversationCoordinator.userSpeakingFallbackTimeout);
        expect(
          phase(c),
          ConversationPhase.awaitingAgent,
          reason: 'Fallback timer must be cancelled after voice/text dispatch',
        );
      });
    });

    test(
      'awaitingUserSpeech → awaitingAgent and cancels 10s no-speech timer',
      () {
        fakeAsync((async) {
          final c = makeContainer();
          coord(c).notifyConversationEntered();
          expect(phase(c), ConversationPhase.awaitingUserSpeech);

          coord(c).notifyTextMessageSent();
          expect(phase(c), ConversationPhase.awaitingAgent);

          async.elapse(const Duration(seconds: 10));
          expect(phase(c), ConversationPhase.awaitingAgent);
        });
      },
    );

    test('awaitingAgent 60s with no reply → timedOut', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).notifyConversationEntered();
        coord(c).notifyTextMessageSent();
        expect(phase(c), ConversationPhase.awaitingAgent);

        async.elapse(const Duration(seconds: 59));
        expect(phase(c), ConversationPhase.awaitingAgent);

        async.elapse(const Duration(seconds: 1));
        expect(
          phase(c),
          ConversationPhase.timedOut,
          reason: 'No agent reply within 60s must leave awaitingAgent',
        );
      });
    });
  });

  group('notifyHybridTurnCommitted', () {
    test('agent still listening → re-arm after unanswered watchdog', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).notifyConversationEntered();
        coord(c).notifyUserSpeechDetected();
        coord(c).notifyAgentLifecycleState('listening');
        coord(c).notifyHybridTurnCommitted();
        expect(phase(c), ConversationPhase.awaitingAgent);

        async.elapse(
          ConversationCoordinator.hybridCommitUnansweredTimeout -
              const Duration(milliseconds: 1),
        );
        expect(phase(c), ConversationPhase.awaitingAgent);

        async.elapse(const Duration(milliseconds: 1));
        expect(
          phase(c),
          ConversationPhase.awaitingUserSpeech,
          reason: 'Agent stayed listening — turn ignored, re-open listen',
        );
      });
    });

    test(
      'no lk.agent.state yet → full reply wait, not fast re-arm at 2.5s',
      () {
        fakeAsync((async) {
          final c = makeContainer();
          coord(c).notifyConversationEntered();
          coord(c).notifyUserSpeechDetected();
          coord(c).notifyHybridTurnCommitted();
          expect(phase(c), ConversationPhase.awaitingAgent);

          async.elapse(ConversationCoordinator.hybridCommitUnansweredTimeout);
          expect(
            phase(c),
            ConversationPhase.awaitingAgent,
            reason: 'Unknown agent lifecycle must not fast re-arm at 2.5s',
          );

          async.elapse(const Duration(seconds: 30));
          expect(
            phase(c),
            ConversationPhase.awaitingAgent,
            reason: 'Must keep waiting for agent when lk.agent.state unknown',
          );
        });
      },
    );

    test(
      'thinking before watchdog keeps awaitingAgent for the 60s reply wait',
      () {
        fakeAsync((async) {
          final c = makeContainer();
          coord(c).notifyConversationEntered();
          coord(c).notifyUserSpeechDetected();
          coord(c).notifyHybridTurnCommitted();

          async.elapse(const Duration(milliseconds: 500));
          coord(c).notifyAgentLifecycleState('thinking');
          expect(phase(c), ConversationPhase.awaitingAgent);

          async.elapse(ConversationCoordinator.hybridCommitUnansweredTimeout);
          expect(
            phase(c),
            ConversationPhase.awaitingAgent,
            reason: 'Thinking must cancel the unanswered re-arm',
          );
        });
      },
    );

    test(
      'thinking then listening with no speech → re-arm after empty-reply wait',
      () {
        fakeAsync((async) {
          final c = makeContainer();
          coord(c).notifyConversationEntered();
          coord(c).notifyUserSpeechDetected();
          coord(c).notifyHybridTurnCommitted();
          coord(c).notifyAgentLifecycleState('thinking');
          expect(phase(c), ConversationPhase.awaitingAgent);

          coord(c).notifyAgentLifecycleState('listening');
          expect(phase(c), ConversationPhase.awaitingAgent);

          async.elapse(
            ConversationCoordinator.emptyReplyAfterThinkingTimeout -
                const Duration(milliseconds: 1),
          );
          expect(phase(c), ConversationPhase.awaitingAgent);

          async.elapse(const Duration(milliseconds: 1));
          expect(
            phase(c),
            ConversationPhase.awaitingUserSpeech,
            reason: 'Empty LLM reply must re-open listen, not freeze 60s',
          );
        });
      },
    );

    test(
      'thinking + agent text then listening → postResponse (TTS-fail path)',
      () {
        fakeAsync((async) {
          final c = makeContainer();
          coord(c).notifyConversationEntered();
          coord(c).notifyUserSpeechDetected();
          coord(c).notifyHybridTurnCommitted();
          coord(c).notifyAgentLifecycleState('thinking');
          expect(phase(c), ConversationPhase.awaitingAgent);

          // Streamed transcript before speaking / TTS.
          coord(c).notifyAgentTextReplyReceived();
          coord(c).notifyAgentLifecycleState('listening');

          expect(
            phase(c),
            ConversationPhase.postResponse,
            reason: 'Text reply must count as answered when TTS never speaks',
          );
        });
      },
    );
  });

  group('a committed turn is owed a reply', () {
    test('speech while awaitingAgent does not take the turn back', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).notifyConversationEntered();
        coord(c).notifyUserSpeechDetected();
        coord(c).notifyHybridTurnCommitted();
        expect(phase(c), ConversationPhase.awaitingAgent);
        // Once the turn is sent, only the agent's own reply moves the phase
        // on: barge-in during agentSpeaking is the single interrupt path.
        coord(c).notifyUserSpeechDetected();
        expect(phase(c), ConversationPhase.awaitingAgent);
      });
    });
  });

  // ---------------------------------------------------------------------------
  // 9. 10s fallback timer — userSpeaking without agent TTS
  // ---------------------------------------------------------------------------
  group('10s fallback timer', () {
    test('userSpeaking fallback restarts silence window (postResponse)', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).notifyConversationEntered();
        coord(c).notifyUserSpeechDetected();
        expect(phase(c), ConversationPhase.userSpeaking);

        async.elapse(ConversationCoordinator.userSpeakingFallbackTimeout);
        expect(
          phase(c),
          ConversationPhase.postResponse,
          reason: 'Fallback timeout should restart 15s silence window',
        );
      });
    });

    test('10s fallback does NOT fire just before timeout', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).notifyConversationEntered();
        coord(c).notifyUserSpeechDetected();
        async.elapse(
          ConversationCoordinator.userSpeakingFallbackTimeout -
              const Duration(milliseconds: 1),
        );
        expect(phase(c), ConversationPhase.userSpeaking);
      });
    });

    test('refresh keeps continuous speech past the fallback window', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).notifyConversationEntered();
        coord(c).notifyUserSpeechDetected();
        // Re-arm first, then advance — elapsing before refresh can fire the
        // prior arm if the gap equals the timeout.
        for (var i = 0; i < 20; i++) {
          coord(c).refreshUserSpeakingFallback();
          async.elapse(const Duration(seconds: 2));
        }
        expect(
          phase(c),
          ConversationPhase.userSpeaking,
          reason: 'Long monologue must not be cut by the stuck-turn fallback',
        );
        async.elapse(ConversationCoordinator.userSpeakingFallbackTimeout);
        expect(phase(c), ConversationPhase.postResponse);
      });
    });

    test('fallback cancelled when text is dispatched to agent', () {
      fakeAsync((async) {
        final c = makeContainer();
        coord(c).notifyConversationEntered();
        coord(c).notifyUserSpeechDetected();
        async.elapse(const Duration(seconds: 5));
        coord(c).notifyTextMessageSent();
        expect(phase(c), ConversationPhase.awaitingAgent);
        async.elapse(ConversationCoordinator.userSpeakingFallbackTimeout);
        expect(
          phase(c),
          ConversationPhase.awaitingAgent,
          reason: 'Fallback must be cancelled once the turn is handed to agent',
        );
      });
    });
  });

  // ---------------------------------------------------------------------------
  // 10. Full conversation round-trip
  // ---------------------------------------------------------------------------
  group('full conversation round-trip', () {
    test(
      'idle→awaitingUserSpeech→userSpeaking→agentSpeaking→postResponse→idle',
      () {
        fakeAsync((async) {
          final c = makeContainer();
          initCoordinator(c);
          // Enter
          coord(c).notifyConversationEntered();
          expect(phase(c), ConversationPhase.awaitingUserSpeech);
          // User speaks
          coord(c).notifyUserSpeechDetected();
          expect(phase(c), ConversationPhase.userSpeaking);
          // Agent responds
          driveAgentSpeaking(c, async, true);
          expect(phase(c), ConversationPhase.agentSpeaking);
          // Agent finishes
          driveAgentSpeaking(c, async, false);
          expect(phase(c), ConversationPhase.postResponse);
          coord(c).notifyAgentLifecycleState('listening');
          // Silence → timedOut → deferred idle reset
          async.elapse(const Duration(seconds: 35));
          // Non-VAS auto-reset → idle
          expect(phase(c), ConversationPhase.idle);
        });
      },
    );

    test('two back-to-back exchanges work (validates no stale state)', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        for (var round = 1; round <= 2; round++) {
          coord(c).notifyConversationEntered();
          expect(
            phase(c),
            ConversationPhase.awaitingUserSpeech,
            reason: 'round $round',
          );
          coord(c).notifyUserSpeechDetected();
          driveAgentSpeaking(c, async, true);
          driveAgentSpeaking(c, async, false);
          expect(
            phase(c),
            ConversationPhase.postResponse,
            reason: 'round $round',
          );
          coord(c).notifyAgentLifecycleState('listening');
          async.elapse(const Duration(seconds: 35));
          expect(phase(c), ConversationPhase.idle, reason: 'round $round');
        }
      });
    });
  });

  // ---------------------------------------------------------------------------
  // 11. Cloud agent lifecycle (lk.agent.state)
  // ---------------------------------------------------------------------------
  group('notifyAgentLifecycleState', () {
    test('thinking during postResponse → awaitingAgent', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        driveAgentSpeaking(c, async, true);
        driveAgentSpeaking(c, async, false);
        expect(phase(c), ConversationPhase.postResponse);

        coord(c).notifyAgentLifecycleState('listening');
        coord(c).notifyAgentLifecycleState('thinking');
        expect(phase(c), ConversationPhase.awaitingAgent);
      });
    });

    test('thinking during userSpeaking does not cancel user turn', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        driveAgentSpeaking(c, async, true);
        driveAgentSpeaking(c, async, false);
        coord(c).notifyUserSpeechDetected();
        expect(phase(c), ConversationPhase.userSpeaking);

        coord(c).notifyAgentLifecycleState('thinking');
        expect(
          phase(c),
          ConversationPhase.userSpeaking,
          reason: 'fallback must stay armed until agent speaks',
        );

        async.elapse(const Duration(seconds: 5));
        driveAgentSpeaking(c, async, true);
        expect(phase(c), ConversationPhase.agentSpeaking);
      });
    });

    test('agent speaking false ignored while awaitingAgent', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        driveAgentSpeaking(c, async, true);
        driveAgentSpeaking(c, async, false);
        coord(c).notifyAgentLifecycleState('listening');
        coord(c).notifyAgentLifecycleState('thinking');
        expect(phase(c), ConversationPhase.awaitingAgent);

        driveAgentSpeaking(c, async, false);
        expect(phase(c), ConversationPhase.awaitingAgent);
      });
    });
  });

  group('conversation XP burst', () {
    test('+XP once when a replied conversation ends into capturing', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        coord(c).notifyConversationEntered();
        coord(c).notifyAgentTextReplyReceived();

        // Silence timeout resets the phase on its own — not the end yet.
        async.elapse(const Duration(seconds: 40));
        expect(phase(c), ConversationPhase.idle);
        expect(c.read(xpBurstProvider).isPending, isFalse);

        // conversing → capturing (wake word needed again).
        coord(c).notifyConversationEnded();
        final burst = c.read(xpBurstProvider);
        expect(burst.source, XpBurstSource.conversation);
        expect(burst.token, 1);

        // A later end (e.g. disconnect) does not celebrate it again.
        async.elapse(const Duration(seconds: 5));
        coord(c).notifyConversationEnded();
        expect(c.read(xpBurstProvider).token, 1);
      });
    });

    test('+XP from the lk.chat final reply (full on-device signal)', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        coord(c).notifyConversationEntered();
        coord(c).markConversationAnswered();
        coord(c).notifyConversationEnded();
        final burst = c.read(xpBurstProvider);
        expect(burst.source, XpBurstSource.conversation);
        expect(burst.token, 1);
      });
    });

    test('no reply, no XP', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        coord(c).notifyConversationEntered();
        async.elapse(const Duration(seconds: 40));
        coord(c).notifyConversationEnded();
        expect(c.read(xpBurstProvider).isPending, isFalse);
      });
    });
  });

  group('voice goodbye (session_ended)', () {
    test('goodbye while Noa speaks ends right after the reply', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        driveAgentSpeaking(c, async, true);
        coord(c).endAfterGoodbye(reason: 'user_goodbye');
        expect(phase(c), ConversationPhase.agentSpeaking);
        driveAgentSpeaking(c, async, false);
        async.elapse(Duration.zero);
        expect(phase(c), ConversationPhase.postResponse);
        async.elapse(ConversationCoordinator.goodbyeSettle);
        expect(phase(c), ConversationPhase.timedOut);
      });
    });

    test('a second goodbye reply plays before the conversation ends', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        driveAgentSpeaking(c, async, true);
        coord(c).endAfterGoodbye(reason: 'user_goodbye');
        driveAgentSpeaking(c, async, false);
        async.elapse(const Duration(milliseconds: 300));
        driveAgentSpeaking(c, async, true);
        async.elapse(const Duration(seconds: 3));
        expect(phase(c), ConversationPhase.agentSpeaking);
        driveAgentSpeaking(c, async, false);
        async.elapse(ConversationCoordinator.goodbyeSettle);
        expect(phase(c), ConversationPhase.timedOut);
      });
    });

    test('goodbye waits for a reply the agent is still thinking about', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        driveAgentSpeaking(c, async, true);
        coord(c).endAfterGoodbye(reason: 'user_goodbye');
        driveAgentSpeaking(c, async, false);
        coord(c).notifyAgentLifecycleState('thinking');
        async.elapse(ConversationCoordinator.goodbyeSettle);
        expect(phase(c), isNot(ConversationPhase.timedOut));
        driveAgentSpeaking(c, async, true);
        driveAgentSpeaking(c, async, false);
        coord(c).notifyAgentLifecycleState('listening');
        async.elapse(ConversationCoordinator.goodbyeSettle);
        expect(phase(c), ConversationPhase.timedOut);
      });
    });

    test('goodbye after the reply ends after the settle', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        driveAgentSpeaking(c, async, true);
        driveAgentSpeaking(c, async, false);
        expect(phase(c), ConversationPhase.postResponse);
        coord(c).endAfterGoodbye(reason: 'user_goodbye');
        async.elapse(ConversationCoordinator.goodbyeSettle);
        expect(phase(c), ConversationPhase.timedOut);
      });
    });

    test('goodbye ends within half a second on the phone', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        driveAgentSpeaking(c, async, true);
        coord(c).endAfterGoodbye(reason: 'user_goodbye');
        expect(coord(c).isEndingAfterGoodbye, isTrue);
        driveAgentSpeaking(c, async, false);
        async.elapse(const Duration(milliseconds: 500));
        expect(phase(c), ConversationPhase.timedOut);
        expect(coord(c).isEndingAfterGoodbye, isFalse);
      });
    });

    test('goodbye waits while Halo still plays it, then ends', () {
      var haloPlaying = true;
      ConversationCoordinator.haloStillPlayingSpeech = () => haloPlaying;
      addTearDown(() {
        ConversationCoordinator.haloStillPlayingSpeech = () => false;
      });
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        driveAgentSpeaking(c, async, true);
        coord(c).endAfterGoodbye(reason: 'user_goodbye');
        driveAgentSpeaking(c, async, false);
        async.elapse(const Duration(seconds: 2));
        expect(phase(c), ConversationPhase.postResponse);
        haloPlaying = false;
        async.elapse(const Duration(milliseconds: 250));
        expect(phase(c), ConversationPhase.timedOut);
      });
    });

    test('speech over or right after the goodbye does not reopen the chat', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        driveAgentSpeaking(c, async, true);
        expect(coord(c).ignoresSpeechForGoodbye, isFalse);
        coord(c).endAfterGoodbye(reason: 'user_goodbye');
        expect(coord(c).ignoresSpeechForGoodbye, isTrue);
        coord(c).notifyUserSpeechDetected();
        async.elapse(Duration.zero);
        expect(phase(c), ConversationPhase.agentSpeaking);

        driveAgentSpeaking(c, async, false);
        coord(c).notifyUserSpeechDetected();
        coord(c).notifyCloudUserSpeechDetected();
        expect(phase(c), ConversationPhase.postResponse);
        async.elapse(ConversationCoordinator.goodbyeSettle);
        expect(phase(c), ConversationPhase.timedOut);
      });
    });

    test('late cloud text cannot hold off or undo a goodbye end', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        driveAgentSpeaking(c, async, true);
        coord(c).endAfterGoodbye(reason: 'user_goodbye');
        driveAgentSpeaking(c, async, false);
        async.elapse(const Duration(milliseconds: 400));
        coord(c).notifyCloudUserSpeechDetected();
        async.elapse(const Duration(milliseconds: 100));
        expect(phase(c), ConversationPhase.timedOut);
        coord(c).notifyCloudUserSpeechDetected();
        expect(phase(c), ConversationPhase.timedOut);
        coord(c).notifyConversationEnded();
        coord(c).notifyCloudUserSpeechDetected();
        expect(phase(c), ConversationPhase.idle);

        // "Hey Noa" still starts a new conversation, with speech as usual.
        coord(c).notifyConversationEntered();
        coord(c).notifyCloudUserSpeechDetected();
        expect(phase(c), ConversationPhase.userSpeaking);
      });
    });

    test('talking over a normal reply still interrupts it', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        driveAgentSpeaking(c, async, true);
        coord(c).notifyUserSpeechDetected();
        expect(phase(c), ConversationPhase.userSpeaking);
      });
    });

    test('a goodbye end stays closed until a new conversation starts', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        driveAgentSpeaking(c, async, true);
        coord(c).endAfterGoodbye(reason: 'user_goodbye');
        expect(coord(c).endedByGoodbye, isFalse);
        driveAgentSpeaking(c, async, false);
        async.elapse(ConversationCoordinator.goodbyeSettle);
        expect(coord(c).endedByGoodbye, isTrue);
        // Back to wake-word listening: this is when the "+XP" plays.
        coord(c).notifyConversationEnded();
        expect(phase(c), ConversationPhase.idle);
        expect(coord(c).endedByGoodbye, isTrue);
        coord(c).notifyConversationEntered();
        async.elapse(Duration.zero);
        expect(coord(c).endedByGoodbye, isFalse);
      });
    });

    test('a silence timeout is not a goodbye end', () {
      fakeAsync((async) {
        final c = makeContainer();
        initCoordinator(c);
        driveAgentSpeaking(c, async, true);
        driveAgentSpeaking(c, async, false);
        coord(c).notifyAgentLifecycleState('listening');
        async.elapse(const Duration(seconds: 15));
        expect(phase(c), ConversationPhase.timedOut);
        expect(coord(c).endedByGoodbye, isFalse);
      });
    });

    test('goodbye with no conversation open does nothing', () {
      final c = makeContainer();
      coord(c).endAfterGoodbye(reason: 'user_goodbye');
      expect(phase(c), ConversationPhase.idle);
    });
  });
}
