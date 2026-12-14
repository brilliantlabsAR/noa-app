import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/voice/glassless_mic_focus_policy.dart';
import 'package:noa/services/voice/pending_reply_audio_primer.dart';
import 'package:noa/services/voice/vas/vas_public_state.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

void main() {
  group('TranscriptAudioArmPolicy', () {
    test('phone path primes without soft-speak', () {
      expect(
        TranscriptAudioArmPolicy.decide(
          fullOnDeviceVas: false,
          bargePcmSuppressed: false,
          lastCloudAgentState: 'thinking',
          alreadyLatched: false,
          haloBleRoute: false,
        ),
        TranscriptAudioArmDecision.armPhonePrimeOnly,
      );
    });

    test('halo path soft-speaks', () {
      expect(
        TranscriptAudioArmPolicy.decide(
          fullOnDeviceVas: false,
          bargePcmSuppressed: false,
          lastCloudAgentState: 'thinking',
          alreadyLatched: false,
          haloBleRoute: true,
        ),
        TranscriptAudioArmDecision.armHaloSoftSpeak,
      );
    });

    test('ignores listening and barge suppress', () {
      expect(
        TranscriptAudioArmPolicy.decide(
          fullOnDeviceVas: false,
          bargePcmSuppressed: false,
          lastCloudAgentState: 'listening',
          alreadyLatched: false,
          haloBleRoute: false,
        ),
        TranscriptAudioArmDecision.ignoreAgentListening,
      );
      expect(
        TranscriptAudioArmPolicy.decide(
          fullOnDeviceVas: false,
          bargePcmSuppressed: true,
          lastCloudAgentState: 'thinking',
          alreadyLatched: false,
          haloBleRoute: false,
        ),
        TranscriptAudioArmDecision.ignoreBargeSuppressed,
      );
    });
  });

  group('GlasslessMicFocusPolicy', () {
    GlasslessMicFocusContext ctx({
      bool streaming = true,
      bool agentSpeaking = false,
      bool expecting = false,
      bool suspendedTts = false,
      ConversationPhase coord = ConversationPhase.userSpeaking,
      VoiceActivityPhase vas = VoiceActivityPhase.conversing,
      bool interruption = true,
      VoiceSessionMode mode = VoiceSessionMode.hybridListening,
      String reason = 'recorder_pause',
    }) {
      return GlasslessMicFocusContext(
        glasslessStreaming: streaming,
        agentSpeaking: agentSpeaking,
        expectingAgentSpeech: expecting,
        inferSuspendedForTts: suspendedTts,
        coordinatorPhase: coord,
        vasPhase: vas,
        realtimeInterruptionEnabled: interruption,
        voiceSessionMode: mode,
        reason: reason,
      );
    }

    test(
      'cloud TTS speaking + interruption → recover and restart mic for barge',
      () {
        expect(
          GlasslessMicFocusPolicy.decide(ctx(agentSpeaking: true)),
          GlasslessMicFocusAction.recoverAndRestartMicForBarge,
        );
      },
    );

    test(
      'expecting speech but not speaking yet + interruption → defer mic',
      () {
        expect(
          GlasslessMicFocusPolicy.decide(ctx(expecting: true)),
          GlasslessMicFocusAction.recoverAndDeferMic,
        );
      },
    );

    test('cloud TTS + interruption off → recover and defer', () {
      expect(
        GlasslessMicFocusPolicy.decide(
          ctx(agentSpeaking: true, interruption: false),
        ),
        GlasslessMicFocusAction.recoverAndDeferMic,
      );
    });

    test('thinking window pause → recover and defer', () {
      expect(
        GlasslessMicFocusPolicy.decide(ctx()),
        GlasslessMicFocusAction.recoverAndDeferMic,
      );
      expect(
        GlasslessMicFocusPolicy.shouldRecoverLiveKit(
          GlasslessMicFocusAction.recoverAndDeferMic,
        ),
        isTrue,
      );
    });

    test('idle listening pause → deferMicOnly (settle-then-restart)', () {
      expect(
        GlasslessMicFocusPolicy.decide(
          ctx(
            coord: ConversationPhase.awaitingUserSpeech,
            vas: VoiceActivityPhase.listening,
          ),
        ),
        GlasslessMicFocusAction.deferMicOnly,
      );
      expect(
        GlasslessMicFocusPolicy.shouldRecoverLiveKit(
          GlasslessMicFocusAction.deferMicOnly,
        ),
        isFalse,
      );
    });

    test('not streaming → ignore', () {
      expect(
        GlasslessMicFocusPolicy.decide(ctx(streaming: false)),
        GlasslessMicFocusAction.ignore,
      );
    });
  });

  group('PendingReplyAudioPrimer', () {
    test('retries then stops when speaking arrives', () {
      fakeAsync((async) {
        final primer = PendingReplyAudioPrimer(
          maxAttempts: 3,
          retryInterval: const Duration(milliseconds: 100),
        );
        var latch = true;
        String? state = 'thinking';
        var primes = 0;

        primer.start(
          isLatchActive: () => latch,
          agentState: () => state,
          heardAudible: () => false,
          primeOnce: () async {
            primes++;
          },
          onShouldClearLatch: (_) {},
          logInfo: (_) {},
          logWarning: (_) {},
        );

        async.elapse(Duration.zero);
        expect(primes, 1);

        async.elapse(const Duration(milliseconds: 100));
        expect(primes, 2);

        state = 'speaking';
        primer.onAgentSpeaking();
        async.elapse(const Duration(milliseconds: 500));
        expect(primes, 2);

        primer.dispose();
      });
    });

    test('cancel invalidates in-flight generation', () {
      fakeAsync((async) {
        final primer = PendingReplyAudioPrimer(
          retryInterval: const Duration(milliseconds: 50),
        );
        var latch = true;
        var primes = 0;
        primer.start(
          isLatchActive: () => latch,
          agentState: () => 'thinking',
          heardAudible: () => false,
          primeOnce: () async {
            primes++;
          },
          onShouldClearLatch: (_) {},
          logInfo: (_) {},
          logWarning: (_) {},
        );
        async.elapse(Duration.zero);
        expect(primes, 1);
        primer.cancel();
        latch = false;
        async.elapse(const Duration(milliseconds: 200));
        expect(primes, 1);
        primer.dispose();
      });
    });
  });

  group('GlasslessMicRestartGate', () {
    test('newer schedule supersedes older', () {
      fakeAsync((async) {
        final gate = GlasslessMicRestartGate(
          settleDelay: const Duration(milliseconds: 100),
        );
        final ran = <String>[];
        unawaited(
          gate.scheduleRestart(
            stillValid: () => true,
            restart: () async => ran.add('a'),
            onError: (_) {},
          ),
        );
        unawaited(
          gate.scheduleRestart(
            stillValid: () => true,
            restart: () async => ran.add('b'),
            onError: (_) {},
          ),
        );
        async.elapse(const Duration(milliseconds: 150));
        expect(ran, ['b']);
        gate.dispose();
      });
    });
  });
}
