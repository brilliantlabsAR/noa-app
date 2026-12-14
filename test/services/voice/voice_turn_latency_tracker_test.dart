import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/voice_session_mode.dart';
import 'package:noa/services/voice/voice_turn_latency_tracker.dart';

void main() {
  group('formatVoiceLatencyDuration', () {
    test('keeps milliseconds under 1 second', () {
      expect(formatVoiceLatencyDuration(0), '0 ms');
      expect(formatVoiceLatencyDuration(75), '75 ms');
      expect(formatVoiceLatencyDuration(999), '999 ms');
    });

    test('uses seconds at 1 second and above', () {
      expect(formatVoiceLatencyDuration(1000), '1 s');
      expect(formatVoiceLatencyDuration(1400), '1.4 s');
      expect(formatVoiceLatencyDuration(1080), '1.1 s');
      expect(formatVoiceLatencyDuration(2451), '2.5 s');
      expect(formatVoiceLatencyDuration(34840), '34.8 s');
    });
  });

  group('VoiceTurnLatencyTracker', () {
    test('computes milestone deltas and turnaround latency correctly', () {
      final t0 = DateTime(2026, 9, 5, 12, 0, 0, 0); // Speech onset
      final t1 = t0.add(const Duration(milliseconds: 1400)); // EOT
      final t2 = t1.add(
        const Duration(milliseconds: 320),
      ); // STT start (VAD silence)
      final t3 = t2.add(const Duration(milliseconds: 280)); // STT complete
      final t3Plus = t3.add(
        const Duration(milliseconds: 15),
      ); // lk.chat dispatched
      final t4 = t3Plus.add(
        const Duration(milliseconds: 210),
      ); // LLM first token
      final t5 = t4.add(const Duration(milliseconds: 50)); // TTS infer start
      final t5Plus = t5.add(const Duration(milliseconds: 180)); // TTS 1st chunk
      final t6 = t5Plus.add(const Duration(milliseconds: 25)); // Playout start
      final t7 = t6.add(
        const Duration(milliseconds: 1200),
      ); // Playback complete

      final record = VoiceTurnLatencyRecord(
        turnIndex: 1,
        startedAt: t0,
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Halo',
        route: 'halo_speaker',
        userSpeechStartAt: t0,
        userSpeechEndEotAt: t1,
        eotReason: 'vad_silence',
        sttInferStartAt: t2,
        sttInferEndAt: t3,
        sttPromptText: 'What is the weather today?',
        sttAudioSamples: 22400,
        chatDispatchedAt: t3Plus,
        agentFirstTokenAt: t4,
        agentFirstTokenText: 'The',
        ttsInferStartAt: t5,
        ttsFirstChunkAt: t5Plus,
        ttsFirstChunkSamples: 400,
        hardwarePlayoutStartAt: t6,
        playbackCompleteAt: t7,
        playbackTotalSamples: 19200,
        playbackTokSec: 18.5,
      );

      // Verify individual deltas
      expect(record.userSpeechDurationMs, equals(1400));
      expect(record.eotToSttDispatchMs, equals(320));
      expect(record.sttDurationMs, equals(280));
      expect(record.webRtcDispatchMs, equals(15));
      expect(record.cloudLlmTtftMs, equals(210));
      expect(record.ttsFirstChunkMs, equals(180));
      expect(record.hardwarePlayoutDelayMs, equals(25));
      expect(record.agentPlaybackDurationMs, equals(1200));

      // Gold standard turnaround latency = T6 - T1 = 2500 - 1400 = 1100ms
      expect(
        record.turnaroundLatencyMs,
        equals(t6.difference(t1).inMilliseconds),
      );
      expect(
        record.turnaroundLatencyMs,
        equals(1080),
      ); // 320 + 280 + 15 + 210 + 50 + 180 + 25 = 1080ms

      // Formatted ASCII summary box verification
      final ascii = record.formatAsciiBox();
      expect(ascii, contains('[VOICE TURN LATENCY]'));
      expect(ascii, contains('Turn #1'));
      expect(ascii, contains('Mode: fullOnDevice'));
      expect(ascii, contains('Device: Halo'));
      expect(ascii, contains('Route: halo_speaker'));
      expect(ascii, contains('1. User Utterance Duration   :    1.4 s'));
      expect(
        ascii,
        contains(
          '= EOT ladder (word→COMMIT)   :        —         '
          '(reason: vad_silence)',
        ),
        reason: 'no last-voiced mark on this fixture — ladder is unknown',
      );
      expect(ascii, contains('13. COMMIT → STT finish      :   320 ms'));
      expect(
        ascii,
        contains('14. Whisper STT (total run)  :   280 ms  (after COMMIT)'),
      );
      expect(ascii, contains('15. Dispatch to lk.chat Send :    15 ms'));
      expect(
        ascii,
        contains(
          '17. Cloud send → 1st token   :   210 ms  (first token: "The")',
        ),
      );
      expect(ascii, contains('19. On-Device voice first    :   180 ms'));
      expect(
        ascii,
        contains('20. Hardware Playout Start   :    25 ms  (BLE LC3 queue)'),
      );
      expect(ascii, contains('  TURNAROUND (COMMIT to Heard)      : 1.1 s'));
      expect(ascii, contains('1.2 s @ 18.5 tok/s'));
    });

    test('splits the EOT ladder on the smart-turn path', () {
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      DateTime at(int ms) => t0.add(Duration(milliseconds: ms));
      // Field turn: last word → silence 116, first verdict +396, four probes
      // over 705, floor met → classified +17, hold 211 → EOT.
      final record = VoiceTurnLatencyRecord(
        turnIndex: 1,
        startedAt: t0,
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Phone',
        route: 'bluetooth',
        lastVoicedAt: t0,
        silenceStartedAt: at(116),
        vadSilenceConfirmedAt: at(250),
        smartTurnLaunchAts: [at(454), at(628), at(1074), at(1159)],
        smartTurnInferMs: const [58, 58, 58, 58],
        whisperSnapshotStartAt: at(436),
        whisperSnapshotEndAt: at(736),
        smartTurnVerdictAts: [at(512), at(686), at(1132), at(1217)],
        smartTurnVerdicts: const [0.613, 0.495, 0.891, 0.916],
        smartTurnSealedOnVerdict: true,
        eotClassifiedAt: at(1234),
        eotCommitSilenceMs: 1118,
        eotPolicyReason: 'verdict',
        userSpeechEndEotAt: at(1445),
        eotReason: 'smart-turn',
      );
      expect(record.lastWordToSilenceMs, 116);
      expect(record.vadSilenceToConfirmedMs, 134, reason: '128 nominal + lag');
      expect(record.vadToSmartTurnLaunchMs, 338, reason: '256 nominal + lag');
      expect(record.smartTurnFirstInferMs, 58);
      expect(record.smartTurnAvgInferMs, 58);
      expect(record.silenceToFirstVerdictMs, 396);
      expect(record.whisperSnapshotOffsetMs, 320);
      expect(record.whisperSnapshotMs, 300);
      expect(record.smartTurnDeliberationMs, 705);
      expect(record.verdictToClassifiedMs, 17);
      expect(record.classifiedToEotMs, 211);
      expect(record.smartTurnSealProb, 0.916);
      expect(
        record.lastWordToSilenceMs! +
            record.silenceToFirstVerdictMs! +
            record.smartTurnDeliberationMs! +
            record.verdictToClassifiedMs! +
            record.classifiedToEotMs!,
        record.eotLadderMs,
        reason: 'the split must reconcile to the ladder',
      );
      final box = record.formatAsciiBox();
      expect(box, contains('4× 0.61 0.49 0.89 0.92 ✓ ~58ms'));
      expect(box, contains('(verdict streak at 1118 ms)'));
      expect(box, contains('(dispatch; no hold)'));
      expect(record.silenceToSplitMs, isNull);
    });

    test('first launch is the first one inside the final silence run', () {
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      DateTime at(int ms) => t0.add(Duration(milliseconds: ms));
      // A probe from an earlier hitch at −900 ms must not count.
      final record = VoiceTurnLatencyRecord(
        turnIndex: 1,
        startedAt: t0,
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Phone',
        route: 'bluetooth',
        silenceStartedAt: at(100),
        smartTurnLaunchAts: [at(-900), at(356)],
      );
      expect(record.smartTurnFirstLaunchAt, at(356));
      expect(record.vadToSmartTurnLaunchMs, 256);
    });

    test('rows 5/6 ignore probes from an earlier hitch in the utterance', () {
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      DateTime at(int ms) => t0.add(Duration(milliseconds: ms));
      // A mid-utterance hitch at −900 launched a probe that came back
      // "keep going" (0.31, 60 ms). The final silence run starts at 100,
      // launches at 356 and seals on the second probe.
      final record = VoiceTurnLatencyRecord(
        turnIndex: 1,
        startedAt: t0,
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Phone',
        route: 'bluetooth',
        silenceStartedAt: at(100),
        smartTurnLaunchAts: [at(-900), at(356), at(530)],
        smartTurnVerdictAts: [at(-840), at(414), at(590)],
        smartTurnVerdicts: const [0.31, 0.62, 0.93],
        smartTurnInferMs: const [60, 58, 60],
        smartTurnSealedOnVerdict: true,
        eotClassifiedAt: at(600),
        userSpeechEndEotAt: at(700),
        eotReason: 'smart-turn',
      );
      expect(record.smartTurnFirstVerdictAt, at(414));
      expect(record.smartTurnLastVerdictAt, at(590));
      expect(record.smartTurnFirstInferMs, 58, reason: 'row 5 must not be —');
      expect(record.smartTurnDeliberationMs, 176);
      expect(record.smartTurnFinalRunVerdicts, const [0.62, 0.93]);
      expect(record.smartTurnAvgInferMs, 59);
      expect(record.smartTurnSealProb, 0.93);
      expect(record.formatAsciiBox(), contains('2× 0.62 0.93 ✓ ~59ms'));
    });

    test('verdicts before any final-run launch leave rows 5/6 empty', () {
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      DateTime at(int ms) => t0.add(Duration(milliseconds: ms));
      final record = VoiceTurnLatencyRecord(
        turnIndex: 1,
        startedAt: t0,
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Phone',
        route: 'bluetooth',
        silenceStartedAt: at(100),
        smartTurnLaunchAts: [at(-900)],
        smartTurnVerdictAts: [at(-840)],
        smartTurnVerdicts: const [0.31],
        smartTurnInferMs: const [60],
      );
      expect(record.smartTurnFirstVerdictAt, isNull);
      expect(record.smartTurnDeliberationMs, isNull);
      expect(record.smartTurnFinalRunVerdicts, isEmpty);
      expect(record.smartTurnAvgInferMs, isNull);
      expect(record.formatAsciiBox(), contains('(no probes)'));
    });

    test(
      'split turn: clip A finish before COMMIT does not pair with row 13',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final tracker = container.read(
          voiceTurnLatencyTrackerProvider.notifier,
        );
        tracker.startTurn(
          mode: VoiceSessionMode.fullOnDevice,
          device: 'Phone',
          route: 'speaker',
        );
        tracker.recordUserSpeechStart();
        // Pause-resume split: clip A finishes while the turn is still open.
        tracker.recordSttFinishCalled();
        tracker.recordSttInferStart();
        tracker.recordSttInferEnd(text: 'clip a', samples: 8000);
        final clipAFinish = container
            .read(voiceTurnLatencyTrackerProvider)
            .currentTurn
            ?.sttFinishCalledAt;
        expect(clipAFinish, isNotNull);

        tracker.recordUserSpeechEndEot(reason: 'held-clip-no-followup');
        tracker.recordSttFinishCalled();
        final afterEot = container
            .read(voiceTurnLatencyTrackerProvider)
            .currentTurn;
        expect(afterEot?.sttFinishCalledAt, isNot(equals(clipAFinish)));
        expect(
          afterEot?.sttFinishCalledAt!.isBefore(afterEot.userSpeechEndEotAt!),
          isFalse,
        );
        expect(afterEot?.eotToSttDispatchMs, isNotNull, reason: 'row 13 not —');

        // A stray later call must not move the post-COMMIT stamp.
        final finalFinish = afterEot?.sttFinishCalledAt;
        tracker.recordSttFinishCalled();
        expect(
          container
              .read(voiceTurnLatencyTrackerProvider)
              .currentTurn
              ?.sttFinishCalledAt,
          finalFinish,
        );
      },
    );

    test('rows 10–12 ignore a split the user talked through', () {
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      DateTime at(int ms) => t0.add(Duration(milliseconds: ms));
      // Field turn #19: split at −19 s of a 20 s utterance, clip A held,
      // user resumed; the final silence run sealed on Smart Turn.
      final record = VoiceTurnLatencyRecord(
        turnIndex: 1,
        startedAt: t0,
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Halo',
        route: 'bluetooth',
        lastVoicedAt: t0,
        silenceStartedAt: at(72),
        splitAt: at(-19400),
        splitPauseMs: 906,
        splitSoftTailMs: 72,
        heldTextReadyAt: at(-17900),
        userSpeechEndEotAt: at(1285),
        eotReason: 'smart-turn',
      );
      expect(record.silenceToSplitMs, isNull);
      expect(record.splitToHeldTextMs, isNull, reason: 'was 1.5 s');
      expect(record.heldTextToCommitMs, isNull, reason: 'was 19.4 s');
    });

    test('row 9 ignores a pause snapshot from an earlier hitch', () {
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      DateTime at(int ms) => t0.add(Duration(milliseconds: ms));
      final stale = VoiceTurnLatencyRecord(
        turnIndex: 1,
        startedAt: t0,
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Phone',
        route: 'bluetooth',
        silenceStartedAt: at(100),
        whisperSnapshotStartAt: at(-3000),
        whisperSnapshotEndAt: at(-2513),
        whisperSnapshotSkipReason: 'periodic tick still running',
        eotClassifiedAt: at(600),
        userSpeechEndEotAt: at(700),
      );
      expect(stale.whisperSnapshotMs, isNull, reason: 'was 487 ms');
      expect(
        stale.formatAsciiBox(),
        contains('—         (not run: periodic tick'),
      );

      // The same stale start still counts when finish served its text.
      final served = VoiceTurnLatencyRecord(
        turnIndex: 1,
        startedAt: t0,
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Phone',
        route: 'bluetooth',
        silenceStartedAt: at(100),
        whisperSnapshotStartAt: at(-3000),
        whisperSnapshotEndAt: at(-2513),
        sttServedFromSnapshot: true,
      );
      expect(served.whisperSnapshotMs, 487);
      expect(served.whisperSnapshotOffsetMs, isNull);
      expect(served.formatAsciiBox(), contains('487 ms  (bg)'));
    });

    test('classified after EOT, stray playout and stray drain are ignored', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final tracker = container.read(voiceTurnLatencyTrackerProvider.notifier);
      tracker.startTurn(
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Halo',
        route: 'bluetooth',
      );
      tracker.recordUserSpeechStart();
      // Previous reply still streaming over this fresh turn.
      tracker.recordPlayoutStart();
      tracker.recordPlaybackComplete(totalSamples: 8000);
      var cur = container.read(voiceTurnLatencyTrackerProvider).currentTurn;
      expect(cur, isNotNull, reason: 'a stray drain must not close the turn');
      expect(cur?.hardwarePlayoutStartAt, isNull);

      // Wall-clock commit first, policy classify arriving later.
      tracker.recordUserSpeechEndEot(reason: 'wall-clock-silence');
      tracker.recordEotClassified(commitSilenceMs: 300);
      cur = container.read(voiceTurnLatencyTrackerProvider).currentTurn;
      expect(cur?.eotClassifiedAt, isNull, reason: 'row 7 was 7.6 s > ladder');

      tracker.recordTtsFirstChunk(samples: 320);
      tracker.recordPlayoutStart();
      tracker.recordPlaybackComplete(totalSamples: 8000);
      final st = container.read(voiceTurnLatencyTrackerProvider);
      expect(st.currentTurn, isNull);
      expect(st.history.length, 1);
    });

    test('splits the EOT ladder on the held-clip path', () {
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      DateTime at(int ms) => t0.add(Duration(milliseconds: ms));
      // Field turn: tail 116, split at 1179 (from last word), clip A held
      // 5 ms later via the pause snapshot, COMMIT 28 ms after that.
      final record = VoiceTurnLatencyRecord(
        turnIndex: 1,
        startedAt: t0,
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Phone',
        route: 'bluetooth',
        lastVoicedAt: t0,
        silenceStartedAt: at(116),
        splitAt: at(1179),
        splitPauseMs: 1179,
        splitSoftTailMs: 116,
        heldTextReadyAt: at(1184),
        userSpeechEndEotAt: at(1212),
        eotReason: 'held-clip-no-followup',
      );
      expect(record.lastWordToSilenceMs, 116);
      expect(record.silenceToSplitMs, 1063);
      expect(record.splitToHeldTextMs, 5);
      expect(record.heldTextToCommitMs, 28);
      expect(
        record.lastWordToSilenceMs! +
            record.silenceToSplitMs! +
            record.splitToHeldTextMs! +
            record.heldTextToCommitMs!,
        record.eotLadderMs,
      );
      expect(record.smartTurnDeliberationMs, isNull);
      expect(record.formatAsciiBox(), contains('(no probes)'));
    });

    test('typed turn: chat box → cloud → reply, no mic rows', () {
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      DateTime at(int ms) => t0.add(Duration(milliseconds: ms));
      final record = VoiceTurnLatencyRecord(
        turnIndex: 3,
        startedAt: t0,
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Phone',
        route: 'speaker',
        inputKind: VoiceTurnInput.text,
        userInputAt: t0,
        chatDispatchedAt: at(310),
        agentAckAt: at(340),
        agentFirstTokenAt: at(1200),
        agentReplyDoneAt: at(1450),
        serverLlmTtftMs: 500,
        serverReplyTtfbMs: 820,
      );
      expect(record.isTextTurn, isTrue);
      expect(record.typedToDispatchMs, 310);
      expect(record.typedToFirstTokenMs, 1200);
      expect(record.typedToReplyDoneMs, 1450);
      expect(record.cloudLlmTtftMs, 890);
      expect(record.replyTransitMs, 890 - 30 - 820);
      final box = record.formatAsciiBox();
      expect(box, contains('TYPED'));
      expect(box, contains('1. Typed → lk.chat sent'));
      expect(box, contains('★ TYPED → 1st token'));
      expect(box, isNot(contains('Smart Turn')), reason: 'no mic rows');
    });

    test('typed turn completes on reply-done and rolls into history', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final tracker = container.read(voiceTurnLatencyTrackerProvider.notifier);
      tracker.startTextTurn(
        mode: VoiceSessionMode.hybridListening,
        device: 'Halo',
        route: 'bluetooth',
        submittedAt: DateTime.now(),
      );
      tracker.recordChatDispatched();
      tracker.recordAgentFirstToken(text: 'Hi');
      expect(
        container.read(voiceTurnLatencyTrackerProvider).currentTurn,
        isNotNull,
      );
      tracker.recordAgentReplyDone();
      final st = container.read(voiceTurnLatencyTrackerProvider);
      expect(st.currentTurn, isNull, reason: 'no TTS will ever close it');
      expect(st.lastCompletedTurn?.isTextTurn, isTrue);
      expect(st.history.length, 1);
    });

    test('voice turn stays open on reply-done (TTS still to come)', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final tracker = container.read(voiceTurnLatencyTrackerProvider.notifier);
      tracker.startTurn(
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Phone',
        route: 'speaker',
      );
      tracker.recordChatDispatched();
      tracker.recordAgentReplyDone();
      expect(
        container.read(voiceTurnLatencyTrackerProvider).currentTurn,
        isNotNull,
      );
    });

    test('floor-sealed turn shows the gate row and no probe rows', () {
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      DateTime at(int ms) => t0.add(Duration(milliseconds: ms));
      final record = VoiceTurnLatencyRecord(
        turnIndex: 1,
        startedAt: t0,
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Phone',
        route: 'speaker',
        lastVoicedAt: t0,
        silenceStartedAt: at(90),
        vadSilenceConfirmedAt: at(575),
        eotClassifiedAt: at(1090),
        eotCommitSilenceMs: 992,
        eotPolicyReason: 'floor',
        userSpeechEndEotAt: at(1095),
        eotReason: 'vad-silence',
      );
      expect(record.silenceToCommitMs, 1000);
      expect(record.smartTurnDeliberationMs, isNull);
      final box = record.formatAsciiBox();
      // The label is padded to the column width, so match it without the colon.
      expect(box, contains('3b. Silence → COMMIT'));
      expect(box, contains('(silence floor at 992 ms)'));
      expect(box, contains('(no probes)'));
    });

    test('hybrid commit_turn round trip', () {
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      final record = VoiceTurnLatencyRecord(
        turnIndex: 1,
        startedAt: t0,
        mode: VoiceSessionMode.hybridListening,
        device: 'Halo',
        route: 'bluetooth',
        hybridCommitSentAt: t0,
        hybridCommitAckAt: t0.add(const Duration(milliseconds: 240)),
      );
      expect(record.hybridCommitTurnMs, 240);
    });

    test('splits the cloud round-trip into ack, server, and transit', () {
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      final record = VoiceTurnLatencyRecord(
        turnIndex: 1,
        startedAt: t0,
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Phone',
        route: 'bluetooth',
        chatDispatchedAt: t0,
        agentAckAt: t0.add(const Duration(milliseconds: 375)),
        agentFirstTokenAt: t0.add(const Duration(milliseconds: 1905)),
        agentReplyDoneAt: t0.add(const Duration(milliseconds: 2055)),
        serverLlmTtftMs: 557,
        serverLlmTtltMs: 750,
        serverReplyTtfbMs: 1510,
        serverReplyTtlbMs: 1689,
        ttsInferStartAt: t0.add(const Duration(milliseconds: 1972)),
        ttsFirstChunkAt: t0.add(const Duration(milliseconds: 2741)),
      );
      // Field turn #1: 1905 = 375 (ack) + 1510 (server ttfb) + 20 (transit).
      expect(record.cloudLlmTtftMs, 1905);
      expect(record.dispatchToAgentAckMs, 375);
      expect(record.serverPostLlmMs, 953, reason: 'reply_ttfb − llm_ttft');
      expect(record.replyTransitMs, 20);
      expect(record.firstTokenToTtsStartMs, 67);
      expect(record.replyStreamMs, 150);
      expect(record.ttsFirstChunkMs, 769);
      expect(
        record.dispatchToAgentAckMs! +
            record.serverReplyTtfbMs! +
            record.replyTransitMs!,
        record.cloudLlmTtftMs,
        reason: 'the split must reconcile to the umbrella number',
      );
      final box = record.formatAsciiBox();
      expect(box, contains('17a lk.chat → agent ack'));
      expect(box, contains('17c agent post-LLM → reply'));
      expect(box, contains('18. 1st token → voice start'));
    });

    test('server split degrades to null, never to a made-up number', () {
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      final record = VoiceTurnLatencyRecord(
        turnIndex: 1,
        startedAt: t0,
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Phone',
        route: 'bluetooth',
        chatDispatchedAt: t0,
        agentFirstTokenAt: t0.add(const Duration(milliseconds: 1905)),
      );
      expect(record.cloudLlmTtftMs, 1905);
      expect(record.dispatchToAgentAckMs, isNull);
      expect(record.serverPostLlmMs, isNull);
      expect(record.replyTransitMs, isNull);
      expect(record.firstTokenToTtsStartMs, isNull);
    });

    test('transit clamps at zero when the thinking attribute lags', () {
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      final record = VoiceTurnLatencyRecord(
        turnIndex: 1,
        startedAt: t0,
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Phone',
        route: 'bluetooth',
        chatDispatchedAt: t0,
        agentAckAt: t0.add(const Duration(milliseconds: 376)),
        agentFirstTokenAt: t0.add(const Duration(milliseconds: 1609)),
        serverLlmTtftMs: 478,
        serverReplyTtfbMs: 1248,
      );
      // Field turn #4: 1609 − 376 − 1248 = −15 → 0, not a negative row.
      expect(record.replyTransitMs, 0);
      expect(record.serverPostLlmMs, 770);
    });

    test('uses Whisper PCM when wall-clock utterance is stale', () {
      final capturingOnset = DateTime(2026, 9, 6, 11, 57, 0);
      final eot = capturingOnset.add(const Duration(milliseconds: 256400));
      const samples = 84800; // 5.3 s @ 16 kHz — the screenshot clip
      final record = VoiceTurnLatencyRecord(
        turnIndex: 1,
        startedAt: capturingOnset,
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Halo',
        route: 'bluetooth',
        userSpeechStartAt: capturingOnset,
        userSpeechEndEotAt: eot,
        eotReason: 'smart-turn',
        sttAudioSamples: samples,
        chatDispatchedAt: eot.add(const Duration(seconds: 2)),
        agentFirstTokenAt: eot.subtract(const Duration(milliseconds: 31900)),
        agentFirstTokenText: 'I',
      );

      expect(record.userSpeechDurationFromPcmMs, equals(5300));
      expect(record.userSpeechDurationMs, equals(5300));
      expect(record.cloudLlmTtftMs, isNull);
      expect(record.formatAsciiBox(), contains('5.3 s'));
      expect(record.formatAsciiBox(), isNot(contains('256.4 s')));
    });

    test(
      'ensureOpenUtteranceTurn rolls a follow-up without playback complete',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final tracker = container.read(
          voiceTurnLatencyTrackerProvider.notifier,
        );

        tracker.startTurn(
          mode: VoiceSessionMode.fullOnDevice,
          device: 'Halo',
          route: 'bluetooth',
        );
        tracker.recordUserSpeechStart();
        tracker.recordUserSpeechEndEot(reason: 'smart-turn');
        tracker.recordChatDispatched();
        tracker.recordAgentFirstToken(text: 'I');

        tracker.ensureOpenUtteranceTurn(
          mode: VoiceSessionMode.fullOnDevice,
          device: 'Halo',
          route: 'bluetooth',
        );
        tracker.recordUserSpeechStart();

        final state = container.read(voiceTurnLatencyTrackerProvider);
        expect(state.currentTurn?.turnIndex, equals(2));
        expect(state.currentTurn?.userSpeechStartAt, isNotNull);
        expect(state.currentTurn?.agentFirstTokenAt, isNull);
        expect(state.lastCompletedTurn?.turnIndex, equals(1));
        expect(state.history.length, equals(1));
      },
    );

    test('ensureOpenUtteranceTurn keeps the same turn before chat is sent', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final tracker = container.read(voiceTurnLatencyTrackerProvider.notifier);

      tracker.startTurn(
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Halo',
        route: 'bluetooth',
      );
      tracker.recordUserSpeechStart();
      final startedAt = container
          .read(voiceTurnLatencyTrackerProvider)
          .currentTurn
          ?.userSpeechStartAt;

      tracker.ensureOpenUtteranceTurn(
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Halo',
        route: 'bluetooth',
      );

      final state = container.read(voiceTurnLatencyTrackerProvider);
      expect(state.currentTurn?.turnIndex, equals(1));
      expect(state.currentTurn?.userSpeechStartAt, equals(startedAt));
      expect(state.history, isEmpty);
    });

    test(
      'Notifier manages turn sequence, history rolling, and clearHistory',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final tracker = container.read(
          voiceTurnLatencyTrackerProvider.notifier,
        );

        // Initial state
        expect(
          container.read(voiceTurnLatencyTrackerProvider).currentTurn,
          isNull,
        );
        expect(
          container.read(voiceTurnLatencyTrackerProvider).history,
          isEmpty,
        );

        // Turn 1
        tracker.startTurn(
          mode: VoiceSessionMode.fullOnDevice,
          device: 'Phone',
          route: 'phone_speaker',
        );
        expect(
          container
              .read(voiceTurnLatencyTrackerProvider)
              .currentTurn
              ?.turnIndex,
          equals(1),
        );

        tracker.recordUserSpeechStart();
        expect(
          container
              .read(voiceTurnLatencyTrackerProvider)
              .currentTurn
              ?.userSpeechStartAt,
          isNotNull,
        );

        tracker.recordUserSpeechEndEot(reason: 'smart_turn_eot');
        expect(
          container
              .read(voiceTurnLatencyTrackerProvider)
              .currentTurn
              ?.userSpeechEndEotAt,
          isNotNull,
        );

        tracker.recordSttInferStart();
        tracker.recordSttInferEnd(text: 'Hello Noa', samples: 16000);
        tracker.recordChatDispatched();
        tracker.recordAgentFirstToken(text: 'Hi');
        tracker.recordTtsInferStart();
        tracker.recordTtsFirstChunk(samples: 320);
        tracker.recordPlayoutStart();
        tracker.recordPlaybackComplete(totalSamples: 16000, tokSec: 15.0);

        // Once completed, currentTurn is cleared, and lastCompletedTurn + history are populated
        final state = container.read(voiceTurnLatencyTrackerProvider);
        expect(state.currentTurn, isNull);
        expect(state.lastCompletedTurn?.turnIndex, equals(1));
        expect(state.history.length, equals(1));
        expect(state.history.first.sttPromptText, equals('Hello Noa'));

        // Complete 11 more turns to test rolling 10-item cap
        for (int i = 2; i <= 12; i++) {
          tracker.startTurn(
            mode: VoiceSessionMode.fullOnDevice,
            device: 'Phone',
            route: 'phone_speaker',
          );
          tracker.recordUserSpeechStart();
          tracker.recordUserSpeechEndEot(reason: 'vad');
          tracker.recordTtsFirstChunk(samples: 320);
          tracker.recordPlayoutStart();
          tracker.recordPlaybackComplete(totalSamples: 8000);
        }

        final finalState = container.read(voiceTurnLatencyTrackerProvider);
        expect(finalState.history.length, equals(10));
        expect(finalState.history.first.turnIndex, equals(12));
        expect(finalState.lastCompletedTurn?.turnIndex, equals(12));

        // Test clearHistory
        tracker.clearHistory();
        expect(
          container.read(voiceTurnLatencyTrackerProvider).history,
          isEmpty,
        );
        expect(
          container.read(voiceTurnLatencyTrackerProvider).lastCompletedTurn,
          isNull,
        );
      },
    );
  });

  group('voiceRows', () {
    VoiceLatencyRow row(VoiceTurnLatencyRecord r, String prefix) =>
        r.voiceRows().firstWhere((x) => x.label.startsWith(prefix));

    test('a commit veto reopens the turn and carries its audio', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final tracker = container.read(voiceTurnLatencyTrackerProvider.notifier);
      tracker.startTurn(
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Phone',
        route: 'speaker',
      );
      tracker.recordUserSpeechStart();
      tracker.recordUserSpeechEndEot(reason: 'smart-turn');
      tracker.recordSttInferEnd(samples: 16000, source: 'stream');
      tracker.recordEotReopened(vetoKind: 'lexical');

      var cur = container.read(voiceTurnLatencyTrackerProvider).currentTurn!;
      expect(cur.userSpeechEndEotAt, isNull);
      expect(cur.sttInferEndAt, isNull);
      expect(cur.userSpeechStartAt, isNotNull, reason: 'speech is kept');
      expect(cur.commitVetoes, 1);
      expect(cur.vetoCarriedSamples, 16000);

      tracker.recordUserSpeechEndEot(reason: 'smart-turn');
      tracker.recordSttInferEnd(samples: 8000, source: 'stream');
      cur = container.read(voiceTurnLatencyTrackerProvider).currentTurn!;
      expect(cur.sttAudioSamples, 24000);
      expect(row(cur, '= EOT ladder').note, contains('1 veto: lexical'));
    });

    test('a reopen without a veto kind does not count a veto', () {
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      final record = VoiceTurnLatencyRecord(
        turnIndex: 1,
        startedAt: t0,
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Phone',
        route: 'speaker',
        userSpeechEndEotAt: t0,
        sttAudioSamples: 4000,
      ).reopened();
      expect(record.userSpeechEndEotAt, isNull);
      expect(record.commitVetoes, 0);
      expect(record.vetoCarriedSamples, 0);
    });

    test('streaming Whisper turn: rows 9, 10 and 14', () {
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      final record = VoiceTurnLatencyRecord(
        turnIndex: 1,
        startedAt: t0,
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Phone',
        route: 'speaker',
        sttPath: 'stream',
        sttSource: 'stream',
        sttStreamedSamples: 32000,
      );
      expect(row(record, '9.').label, '9. Whisper stream (live)');
      expect(row(record, '9.').note, '(2 s of audio streamed live)');
      expect(row(record, '10.').note, '(off while streaming)');
      expect(row(record, '14.').note, contains('(stream flush after COMMIT)'));
    });

    test('hybrid: row 16 measures COMMIT → commit_turn', () {
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      final record = VoiceTurnLatencyRecord(
        turnIndex: 1,
        startedAt: t0,
        mode: VoiceSessionMode.hybridListening,
        device: 'Halo',
        route: 'bluetooth',
        userSpeechEndEotAt: t0,
        hybridCommitSentAt: t0.add(const Duration(milliseconds: 180)),
      );
      expect(record.hybridCommitDispatchMs, 180);
      final r16 = row(record, '16.');
      expect(r16.ms, 180);
      expect(r16.note, '(manual-turn sync + uplink flush)');
      expect(row(record, '9.').note, '(cloud STT)');
    });

    test('probe timeouts show on row 6', () {
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      final record = VoiceTurnLatencyRecord(
        turnIndex: 1,
        startedAt: t0,
        mode: VoiceSessionMode.fullOnDevice,
        device: 'Phone',
        route: 'speaker',
        smartTurnProbeTimeouts: 2,
      );
      expect(row(record, '6.').note, '(no verdicts; 2 timed out)');
    });
  });
}
