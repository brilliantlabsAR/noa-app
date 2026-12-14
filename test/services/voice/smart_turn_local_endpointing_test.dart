import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/smart_turn_local_endpointing.dart';

void main() {
  _bargeGraceAndEvidenceTests();
  group('shouldResetDeferredCommitOnBargeGraceFinish', () {
    test('true for every local seal reason during grace', () {
      for (final reason in const [
        'smart-turn',
        'silence-ceiling',
        'held-clip-no-followup',
        'held-clip-quiet-again',
        'vad-silence',
      ]) {
        expect(
          SmartTurnLocalEndpointing.shouldResetDeferredCommitOnBargeGraceFinish(
            continueListening: false,
            inBargeListenGrace: true,
            reason: reason,
          ),
          isTrue,
          reason: reason,
        );
      }
    });

    test('false when pause-resume continueListening or grace inactive', () {
      expect(
        SmartTurnLocalEndpointing.shouldResetDeferredCommitOnBargeGraceFinish(
          continueListening: true,
          inBargeListenGrace: true,
          reason: 'smart-turn',
        ),
        isFalse,
      );
      expect(
        SmartTurnLocalEndpointing.shouldResetDeferredCommitOnBargeGraceFinish(
          continueListening: false,
          inBargeListenGrace: false,
          reason: 'smart-turn',
        ),
        isFalse,
      );
      expect(
        SmartTurnLocalEndpointing.shouldResetDeferredCommitOnBargeGraceFinish(
          continueListening: false,
          inBargeListenGrace: true,
          reason: 'other',
        ),
        isFalse,
      );
    });
  });

  test('barge grace releases only after real speech follows the barge', () {
    bool release(int ms, {bool open = true}) =>
        SmartTurnLocalEndpointing.shouldReleaseBargeGrace(
          graceOpen: open,
          voicedMsSinceBarge: ms,
          releaseMs: 400,
        );
    expect(release(0), isFalse, reason: 'false trigger keeps the full grace');
    expect(release(384), isFalse);
    expect(release(400), isTrue);
    expect(release(4000, open: false), isFalse, reason: 'nothing to release');
  });
}

void _bargeGraceAndEvidenceTests() {
  group('shouldReleaseBargeGraceOnSilence', () {
    test('releases once a captured utterance has gone quiet', () {
      // Field: "Okay." barge, 324 ms, all inside the SID seed — no strong
      // frame after the barge, so the voiced release never fired and the
      // turn waited the full 5 s grace.
      expect(
        SmartTurnLocalEndpointing.shouldReleaseBargeGraceOnSilence(
          graceOpen: true,
          hasUtterance: true,
          silenceMsSinceSpeech: 640,
          releaseSilenceMs: 640,
        ),
        isTrue,
      );
    });

    test('holds while the user is still pausing briefly', () {
      expect(
        SmartTurnLocalEndpointing.shouldReleaseBargeGraceOnSilence(
          graceOpen: true,
          hasUtterance: true,
          silenceMsSinceSpeech: 608,
          releaseSilenceMs: 640,
        ),
        isFalse,
      );
    });

    test('never releases a barge that captured nothing', () {
      expect(
        SmartTurnLocalEndpointing.shouldReleaseBargeGraceOnSilence(
          graceOpen: true,
          hasUtterance: false,
          silenceMsSinceSpeech: 5000,
          releaseSilenceMs: 640,
        ),
        isFalse,
      );
      expect(
        SmartTurnLocalEndpointing.shouldReleaseBargeGraceOnSilence(
          graceOpen: false,
          hasUtterance: true,
          silenceMsSinceSpeech: 5000,
          releaseSilenceMs: 640,
        ),
        isFalse,
      );
    });
  });

  group('policyVoicedMs', () {
    test('barge seed lifts a short interrupt to the minimum', () {
      expect(
        SmartTurnLocalEndpointing.policyVoicedMs(
          voicedMs: 128,
          bargeSeeded: true,
          minSpeechMs: 250,
        ),
        250,
      );
    });

    test('unseeded turn keeps its own count', () {
      expect(
        SmartTurnLocalEndpointing.policyVoicedMs(
          voicedMs: 128,
          bargeSeeded: false,
          minSpeechMs: 250,
        ),
        128,
      );
    });

    test('seeded turn above the minimum keeps its own count', () {
      expect(
        SmartTurnLocalEndpointing.policyVoicedMs(
          voicedMs: 900,
          bargeSeeded: true,
          minSpeechMs: 250,
        ),
        900,
      );
    });
  });

  group('hasSpeechEvidenceForWhisper', () {
    test('a barge seed is speech by construction', () {
      expect(
        SmartTurnLocalEndpointing.hasSpeechEvidenceForWhisper(
          bargeSeeded: true,
          strongVoicedMs: 0,
          softVoicedFrames: 0,
          minStrongMs: 64,
          minSoftFrames: 8,
        ),
        isTrue,
      );
    });

    test('"Hey Noa, thanks" passes on strong frames alone', () {
      expect(
        SmartTurnLocalEndpointing.hasSpeechEvidenceForWhisper(
          bargeSeeded: false,
          strongVoicedMs: 96,
          softVoicedFrames: 3,
          minStrongMs: 64,
          minSoftFrames: 8,
        ),
        isTrue,
      );
    });

    test('a quiet talker passes on a run of soft frames', () {
      expect(
        SmartTurnLocalEndpointing.hasSpeechEvidenceForWhisper(
          bargeSeeded: false,
          strongVoicedMs: 0,
          softVoicedFrames: 10,
          minStrongMs: 64,
          minSoftFrames: 8,
        ),
        isTrue,
      );
    });

    test('"Hey Noa" then nothing has no evidence', () {
      expect(
        SmartTurnLocalEndpointing.hasSpeechEvidenceForWhisper(
          bargeSeeded: false,
          strongVoicedMs: 32,
          softVoicedFrames: 2,
          minStrongMs: 64,
          minSoftFrames: 8,
        ),
        isFalse,
      );
    });
  });

  group('shouldAbandonTurnWithoutSpeechEvidence', () {
    bool abandon({
      bool continueListening = false,
      bool speechEvidence = false,
      bool hasHeldText = false,
      bool hasWakeTurnLiveText = false,
    }) {
      return SmartTurnLocalEndpointing.shouldAbandonTurnWithoutSpeechEvidence(
        continueListening: continueListening,
        speechEvidence: speechEvidence,
        hasHeldText: hasHeldText,
        hasWakeTurnLiveText: hasWakeTurnLiveText,
      );
    }

    test('"Hey Noa" then nothing is dropped', () {
      expect(abandon(), isTrue);
    });

    test('one-breath wake with painted text is sent', () {
      expect(abandon(hasWakeTurnLiveText: true), isFalse);
    });

    test('VAD evidence, held text or a pause-resume split never drop', () {
      expect(abandon(speechEvidence: true), isFalse);
      expect(abandon(hasHeldText: true), isFalse);
      expect(abandon(continueListening: true), isFalse);
    });
  });

  group('shouldSendHeldTextWithoutClip', () {
    bool heldOnly({
      bool continueListening = false,
      int voicedMsSinceReopen = 0,
      bool bargeSeeded = false,
      bool hasHeldText = true,
      bool lexicalReopenWithoutCarry = true,
    }) {
      return SmartTurnLocalEndpointing.shouldSendHeldTextWithoutClip(
        continueListening: continueListening,
        voicedMsSinceReopen: voicedMsSinceReopen,
        minResumeSpeechMs: 250,
        bargeSeeded: bargeSeeded,
        hasHeldText: hasHeldText,
        lexicalReopenWithoutCarry: lexicalReopenWithoutCarry,
      );
    }

    test('silent reopened clip sends the held text alone', () {
      expect(heldOnly(), isTrue);
    });

    test('a little voice under the bar is room tone, not a resumed turn', () {
      expect(heldOnly(voicedMsSinceReopen: 224), isTrue);
    });

    test('speech after the reopen still goes through Whisper', () {
      expect(heldOnly(voicedMsSinceReopen: 256), isFalse);
      expect(heldOnly(bargeSeeded: true), isFalse);
    });

    test('voice carried from the decode window still goes through Whisper', () {
      expect(heldOnly(lexicalReopenWithoutCarry: false), isFalse);
    });

    test('no held text or a pause-resume split never skips Whisper', () {
      expect(heldOnly(hasHeldText: false), isFalse);
      expect(heldOnly(continueListening: true), isFalse);
    });
  });

  group('clipHasUtteranceForSplit', () {
    test('silence-only clip B never splits again', () {
      expect(
        SmartTurnLocalEndpointing.clipHasUtteranceForSplit(
          enoughSamples: true,
          sawVoiceSinceReset: false,
          bargeSeeded: false,
        ),
        isFalse,
      );
    });

    test('barge seed splits without a voiced frame after the barge', () {
      expect(
        SmartTurnLocalEndpointing.clipHasUtteranceForSplit(
          enoughSamples: true,
          sawVoiceSinceReset: false,
          bargeSeeded: true,
        ),
        isTrue,
      );
    });

    test('voice since reset splits once the clip is long enough', () {
      expect(
        SmartTurnLocalEndpointing.clipHasUtteranceForSplit(
          enoughSamples: false,
          sawVoiceSinceReset: true,
          bargeSeeded: false,
        ),
        isFalse,
      );
      expect(
        SmartTurnLocalEndpointing.clipHasUtteranceForSplit(
          enoughSamples: true,
          sawVoiceSinceReset: true,
          bargeSeeded: false,
        ),
        isTrue,
      );
    });
  });

  test('empty-split is a local seal reason guarded by barge grace', () {
    expect(
      SmartTurnLocalEndpointing.shouldResetDeferredCommitOnBargeGraceFinish(
        continueListening: false,
        inBargeListenGrace: true,
        reason: 'empty-split',
      ),
      isTrue,
    );
  });
}
