import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/pause_resume_turn_split.dart';

void main() {
  group('PauseResumeTurnSplit', () {
    test('splits after a long pause when there is already an utterance', () {
      expect(
        PauseResumeTurnSplit.shouldSplitOnResume(
          pauseMs: 1500,
          splitPauseMs: 1500,
          wakeHoldOpen: false,
          hasUtterance: true,
        ),
        isTrue,
      );
    });

    test('does not split a short mid-clause hitch', () {
      expect(
        PauseResumeTurnSplit.shouldSplitOnResume(
          pauseMs: 400,
          splitPauseMs: 1500,
          wakeHoldOpen: false,
          hasUtterance: true,
        ),
        isFalse,
      );
    });

    test('does not split during wake hold', () {
      expect(
        PauseResumeTurnSplit.shouldSplitOnResume(
          pauseMs: 2000,
          splitPauseMs: 1200,
          wakeHoldOpen: true,
          hasUtterance: true,
        ),
        isFalse,
      );
    });

    test('does not split when there is no transcript/audio yet', () {
      expect(
        PauseResumeTurnSplit.shouldSplitOnResume(
          pauseMs: 2000,
          splitPauseMs: 1200,
          wakeHoldOpen: false,
          hasUtterance: false,
        ),
        isFalse,
      );
    });

    test('window-full hybrid pause splits sooner than the normal floor', () {
      expect(
        PauseResumeTurnSplit.shouldSplitOnResume(
          pauseMs: 800,
          splitPauseMs: 1500,
          wakeHoldOpen: false,
          hasUtterance: true,
          windowSaturated: true,
          windowFullSplitMs: 800,
        ),
        isTrue,
      );
    });

    test('window-full does not split a short mid-clause hitch', () {
      expect(
        PauseResumeTurnSplit.shouldSplitOnResume(
          pauseMs: 400,
          splitPauseMs: 1500,
          wakeHoldOpen: false,
          hasUtterance: true,
          windowSaturated: true,
          windowFullSplitMs: 800,
        ),
        isFalse,
      );
    });

    test('hybrid manual EOT owner never pause-resume splits', () {
      expect(
        PauseResumeTurnSplit.shouldSplitOnResume(
          pauseMs: 2000,
          splitPauseMs: 1500,
          wakeHoldOpen: false,
          hasUtterance: true,
          windowSaturated: true,
          windowFullSplitMs: 800,
          clientOwnsHybridManualEot: true,
        ),
        isFalse,
        reason: 'pause-resume would reset Smart Turn and block commit_turn',
      );
    });

    test('full on-device never re-splits while clip A text is held', () {
      expect(
        PauseResumeTurnSplit.shouldSplitOnResume(
          pauseMs: 2000,
          splitPauseMs: 1200,
          wakeHoldOpen: false,
          hasUtterance: true,
          alreadyHoldingClipA: true,
        ),
        isFalse,
        reason: 'empty clip-B splits reset Smart Turn until 30s coord fallback',
      );
    });

    test('without a full window, 800ms is still below the hybrid floor', () {
      expect(
        PauseResumeTurnSplit.shouldSplitOnResume(
          pauseMs: 800,
          splitPauseMs: 1500,
          wakeHoldOpen: false,
          hasUtterance: true,
          windowSaturated: false,
          windowFullSplitMs: 800,
        ),
        isFalse,
      );
    });
  });

  group('pauseAnchor', () {
    final strong = DateTime(2026, 1, 1, 12, 0, 0);
    final pauseStart = strong.add(const Duration(milliseconds: 3600));

    test('anchors on the last strong frame once speech is proven', () {
      expect(
        PauseResumeTurnSplit.pauseAnchor(
          pauseStartedAt: pauseStart,
          lastStrongSpeechAt: strong,
          voicedMs: 320,
        ),
        strong,
        reason: 'a 3.6 s sub-0.5 tail must not delay the split',
      );
    });

    test('falls back to the silence-run start before any strong speech', () {
      expect(
        PauseResumeTurnSplit.pauseAnchor(
          pauseStartedAt: pauseStart,
          lastStrongSpeechAt: strong,
          voicedMs: 0,
        ),
        pauseStart,
        reason:
            'after a split the mark is carried but voicedMs is 0 — '
            'anchoring on it would re-split immediately',
      );
    });

    test('falls back when there is no strong mark at all', () {
      expect(
        PauseResumeTurnSplit.pauseAnchor(
          pauseStartedAt: pauseStart,
          lastStrongSpeechAt: null,
          voicedMs: 320,
        ),
        pauseStart,
      );
    });

    test('never anchors on a strong mark later than the silence run', () {
      expect(
        PauseResumeTurnSplit.pauseAnchor(
          pauseStartedAt: strong,
          lastStrongSpeechAt: pauseStart,
          voicedMs: 320,
        ),
        strong,
      );
    });
  });

  group('shouldCommitHeldClipEarly', () {
    test('commits at once when clip B is untouched by any voice', () {
      expect(
        PauseResumeTurnSplit.shouldCommitHeldClipEarly(
          holdingClipA: true,
          voicedMs: 0,
          sawAnyVoiceSinceReset: false,
          silenceFrames: 0,
          quietFrames: 19,
        ),
        isTrue,
      );
    });

    test('sub-strong voice in clip B must go quiet again first', () {
      expect(
        PauseResumeTurnSplit.shouldCommitHeldClipEarly(
          holdingClipA: true,
          voicedMs: 0,
          sawAnyVoiceSinceReset: true,
          silenceFrames: 18,
          quietFrames: 19,
        ),
        isFalse,
      );
      expect(
        PauseResumeTurnSplit.shouldCommitHeldClipEarly(
          holdingClipA: true,
          voicedMs: 0,
          sawAnyVoiceSinceReset: true,
          silenceFrames: 19,
          quietFrames: 19,
        ),
        isTrue,
      );
    });

    test('never fires once clip B has strong speech', () {
      expect(
        PauseResumeTurnSplit.shouldCommitHeldClipEarly(
          holdingClipA: true,
          voicedMs: 32,
          sawAnyVoiceSinceReset: true,
          silenceFrames: 100,
          quietFrames: 19,
        ),
        isFalse,
        reason: 'Smart Turn owns the turn again',
      );
    });

    test('never fires without held clip A text', () {
      expect(
        PauseResumeTurnSplit.shouldCommitHeldClipEarly(
          holdingClipA: false,
          voicedMs: 0,
          sawAnyVoiceSinceReset: false,
          silenceFrames: 100,
          quietFrames: 19,
        ),
        isFalse,
      );
    });

    test('a zero quiet window disables the noise escape', () {
      expect(
        PauseResumeTurnSplit.shouldCommitHeldClipEarly(
          holdingClipA: true,
          voicedMs: 0,
          sawAnyVoiceSinceReset: true,
          silenceFrames: 100,
          quietFrames: 0,
        ),
        isFalse,
      );
    });
  });

  group('joinHeldUtterance', () {
    test('joins clip A and clip B', () {
      expect(
        PauseResumeTurnSplit.joinHeldUtterance('what is the', 'weather'),
        'what is the weather',
      );
    });

    test('empty held returns next', () {
      expect(PauseResumeTurnSplit.joinHeldUtterance('', 'hello'), 'hello');
    });

    test('does not duplicate when B already contains A', () {
      expect(
        PauseResumeTurnSplit.joinHeldUtterance(
          'what is the weather',
          'what is the weather in London',
        ),
        'what is the weather in London',
      );
    });

    test("drops Whisper's closing dot on the held half", () {
      expect(
        PauseResumeTurnSplit.joinHeldUtterance("I'm talking about.", 'From.'),
        "I'm talking about From.",
      );
    });

    test('keeps the speaker ellipsis and question mark', () {
      expect(
        PauseResumeTurnSplit.joinHeldUtterance('so...', 'anyway'),
        'so... anyway',
      );
      expect(
        PauseResumeTurnSplit.joinHeldUtterance('Can you please?', 'tell me'),
        'Can you please? tell me',
      );
    });

    test('held dot alone does not break the duplicate check', () {
      expect(
        PauseResumeTurnSplit.joinHeldUtterance(
          'What is the.',
          'What is the weather?',
        ),
        'What is the weather?',
      );
    });
  });
}
