import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/smart_turn_local_endpointing.dart';

/// TheStage AppleSDK eaaa928 C2 wake hold + liveness backstops.
void main() {
  group('wakeHoldOpen (C2)', () {
    test('hold stays while no speech has been heard yet', () {
      expect(
        SmartTurnLocalEndpointing.wakeHoldOpen(
          listenedMs: 1500,
          voicedMs: 0,
          ceilingMs: 3000,
          releaseSpeechMs: 400,
        ),
        isTrue,
      );
    });

    test('hold releases once enough speech has been heard', () {
      expect(
        SmartTurnLocalEndpointing.wakeHoldOpen(
          listenedMs: 900,
          voicedMs: 400,
          ceilingMs: 3000,
          releaseSpeechMs: 400,
        ),
        isFalse,
      );
    });

    test('the wake phrase residual below the release does not release', () {
      expect(
        SmartTurnLocalEndpointing.wakeHoldOpen(
          listenedMs: 300,
          voicedMs: 200,
          ceilingMs: 3000,
          releaseSpeechMs: 400,
        ),
        isTrue,
      );
    });

    test('the ceiling releases regardless of speech', () {
      expect(
        SmartTurnLocalEndpointing.wakeHoldOpen(
          listenedMs: 3000,
          voicedMs: 0,
          ceilingMs: 3000,
          releaseSpeechMs: 400,
        ),
        isFalse,
      );
    });

    test('releaseSpeechMs 0 is the timer-only hold (hybrid)', () {
      expect(
        SmartTurnLocalEndpointing.wakeHoldOpen(
          listenedMs: 2000,
          voicedMs: 1500,
          ceilingMs: 3000,
          releaseSpeechMs: 0,
        ),
        isTrue,
      );
    });
  });

  group('shouldForceHardSilenceCap', () {
    test('fires at the cap once speech was heard', () {
      expect(
        SmartTurnLocalEndpointing.shouldForceHardSilenceCap(
          silenceMs: 4000,
          capMs: 4000,
          heardSpeech: true,
          finishInFlight: false,
        ),
        isTrue,
      );
    });

    test('never below the cap', () {
      expect(
        SmartTurnLocalEndpointing.shouldForceHardSilenceCap(
          silenceMs: 3968,
          capMs: 4000,
          heardSpeech: true,
          finishInFlight: false,
        ),
        isFalse,
      );
    });

    test('not for a turn that never heard speech', () {
      expect(
        SmartTurnLocalEndpointing.shouldForceHardSilenceCap(
          silenceMs: 9000,
          capMs: 4000,
          heardSpeech: false,
          finishInFlight: false,
        ),
        isFalse,
      );
    });

    test('not while a finish is already running', () {
      expect(
        SmartTurnLocalEndpointing.shouldForceHardSilenceCap(
          silenceMs: 9000,
          capMs: 4000,
          heardSpeech: true,
          finishInFlight: true,
        ),
        isFalse,
      );
    });
  });

  group('shouldFireTurnWatchdog', () {
    final committedAt = DateTime(2026, 9, 15, 12);

    test('fires once COMMIT sat unfinished for the watchdog window', () {
      expect(
        SmartTurnLocalEndpointing.shouldFireTurnWatchdog(
          committedAt: committedAt,
          now: committedAt.add(const Duration(milliseconds: 2000)),
          watchdogMs: 2000,
          finishInFlight: false,
        ),
        isTrue,
      );
    });

    test('waits inside the window', () {
      expect(
        SmartTurnLocalEndpointing.shouldFireTurnWatchdog(
          committedAt: committedAt,
          now: committedAt.add(const Duration(milliseconds: 1999)),
          watchdogMs: 2000,
          finishInFlight: false,
        ),
        isFalse,
      );
    });

    test('never while a finish runs or with no COMMIT', () {
      expect(
        SmartTurnLocalEndpointing.shouldFireTurnWatchdog(
          committedAt: committedAt,
          now: committedAt.add(const Duration(seconds: 30)),
          watchdogMs: 2000,
          finishInFlight: true,
        ),
        isFalse,
      );
      expect(
        SmartTurnLocalEndpointing.shouldFireTurnWatchdog(
          committedAt: null,
          now: committedAt,
          watchdogMs: 2000,
          finishInFlight: false,
        ),
        isFalse,
      );
    });
  });

  test('new policy reasons reset a deferred COMMIT during barge grace; the '
      'hard cap does not', () {
    for (final reason in const [
      'adaptive-floor',
      'lexical-floor',
      'turn-watchdog',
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
    expect(
      SmartTurnLocalEndpointing.shouldResetDeferredCommitOnBargeGraceFinish(
        continueListening: false,
        inBargeListenGrace: true,
        reason: 'hard-silence-cap',
      ),
      isFalse,
    );
  });

  group('shouldVetoCommit', () {
    test('vetoes a mid-sentence cloud transcript before commit_turn', () {
      expect(
        SmartTurnLocalEndpointing.shouldVetoCommit(
          enabled: true,
          transcript: 'Remind me to call',
          vetoCount: 0,
        ),
        isTrue,
      );
    });

    test('lets a finished request through', () {
      expect(
        SmartTurnLocalEndpointing.shouldVetoCommit(
          enabled: true,
          transcript: "What's the weather in Berlin tomorrow?",
          vetoCount: 0,
        ),
        isFalse,
      );
    });

    test('at most once per turn', () {
      expect(
        SmartTurnLocalEndpointing.shouldVetoCommit(
          enabled: true,
          transcript: 'Remind me to call',
          vetoCount: 1,
        ),
        isFalse,
      );
    });

    test('no transcript yet, or disabled, never vetoes', () {
      expect(
        SmartTurnLocalEndpointing.shouldVetoCommit(
          enabled: true,
          transcript: '   ',
          vetoCount: 0,
        ),
        isFalse,
      );
      expect(
        SmartTurnLocalEndpointing.shouldVetoCommit(
          enabled: false,
          transcript: 'Remind me to call',
          vetoCount: 0,
        ),
        isFalse,
      );
    });

    test('vetoes a wake-phrase-only transcript', () {
      expect(
        SmartTurnLocalEndpointing.shouldVetoCommit(
          enabled: true,
          transcript: 'Hey Noa.',
          vetoCount: 0,
        ),
        isTrue,
      );
      expect(
        SmartTurnLocalEndpointing.commitVetoKind('Hey Noa.'),
        'wake-phrase',
      );
      expect(
        SmartTurnLocalEndpointing.commitVetoKind('Remind me to call'),
        'lexical',
      );
    });
  });

  group('isWakePhraseOnly', () {
    test('name with optional greeting', () {
      expect(SmartTurnLocalEndpointing.isWakePhraseOnly('Noa'), isTrue);
      expect(SmartTurnLocalEndpointing.isWakePhraseOnly('hey noah'), isTrue);
      expect(SmartTurnLocalEndpointing.isWakePhraseOnly('Okay, Nova!'), isTrue);
    });

    test('greeting alone or a real request is not a wake phrase', () {
      expect(SmartTurnLocalEndpointing.isWakePhraseOnly('hey'), isFalse);
      expect(SmartTurnLocalEndpointing.isWakePhraseOnly(''), isFalse);
      expect(
        SmartTurnLocalEndpointing.isWakePhraseOnly('Hey Noa, what time is it'),
        isFalse,
      );
    });
  });

  group('shouldDropLikelySelfBarge (field 10-07)', () {
    bool drop({bool seeded = true, bool endedShort = true, double? score}) =>
        SmartTurnLocalEndpointing.shouldDropLikelySelfBarge(
          bargeSeeded: seeded,
          graceEndedShort: endedShort,
          acceptedSidScore: score,
          maxSidScore: 0.30,
        );

    test('drops the three logged self-barges', () {
      // 18:15:30 (32 ms), 22:28:30 (288 ms), 22:37:07 (288 ms).
      expect(drop(score: 0.196), isTrue);
      expect(drop(score: 0.205), isTrue);
      expect(drop(score: 0.269), isTrue);
    });

    test('keeps real interrupts that kept talking', () {
      // 22:26:58 scored 0.245 but released on 416 ms of speech.
      expect(drop(score: 0.245, endedShort: false), isFalse);
      expect(drop(score: 0.386, endedShort: false), isFalse);
    });

    test('keeps a confident short interrupt ("stop")', () {
      expect(drop(score: 0.363), isFalse);
    });

    test('off without a verify-then-stop score or barge seed', () {
      expect(drop(score: null), isFalse);
      expect(drop(seeded: false, score: 0.2), isFalse);
    });
  });

  group('transcriptEchoesNoa (field 10-08)', () {
    bool echo(String said, String noa) =>
        SmartTurnLocalEndpointing.transcriptEchoesNoa(
          transcript: said,
          noaText: noa,
        );

    test('Noa\'s own words are an echo', () {
      expect(
        echo('Almost certainly.', 'That is almost certainly the trigger here.'),
        isTrue,
      );
      expect(
        echo(
          'Kind of you to say',
          'That\u2019s really kind of you to say, Alex.',
        ),
        isTrue,
      );
    });

    test('contraction endings Whisper drops still match', () {
      expect(
        echo('you think about it', 'What would you\'d think about it?'),
        isTrue,
      );
      expect(
        echo("You'd like the north trail", 'I think you like the north trail.'),
        isTrue,
      );
    });

    test('a single word the user repeats is never an echo', () {
      expect(echo('Agree.', 'I agree, that makes sense.'), isFalse);
      expect(echo('Stop', 'Then stop and think about it.'), isFalse);
    });

    test('any extra word sends the turn', () {
      expect(
        echo('Yes I agree with that', 'I agree with that completely.'),
        isFalse,
      );
      expect(echo('agree completely now', 'I agree completely.'), isFalse);
    });

    test('the iOS 10-08 interrupts are sent', () {
      const noa =
          'do you mean the confidence in the tech we\'re using, or were you '
          'thinking of something else you\'ve been working on? Let me know, '
          'and we can talk more about it.';
      expect(echo('I think you have something out.', noa), isFalse);
      expect(echo('Yeah, yeah.', noa), isFalse);
    });

    test('empty transcript or empty reference is not an echo', () {
      expect(echo('', 'anything here'), isFalse);
      expect(echo('two words', ''), isFalse);
    });
  });

  group('stripLeadingWakePhrase', () {
    String strip(String s) =>
        SmartTurnLocalEndpointing.stripLeadingWakePhrase(s);

    test('removes greeting + name before the request', () {
      expect(
        strip(
          'Hey Noah, could you please tell me where I was yesterday and what I was doing that time?',
        ),
        'Could you please tell me where I was yesterday and what I was doing that time?',
      );
      expect(strip('okay nova what time is it'), 'What time is it');
      expect(strip('Hey, Noa. Turn it up.'), 'Turn it up.');
    });

    test('removes a bare name only when punctuation follows', () {
      expect(strip('Noah, are you there?'), 'Are you there?');
      expect(strip('Nora is my sister'), 'Nora is my sister');
    });

    test('keeps wake-only text and text without a leading wake phrase', () {
      expect(strip('Hey Noa'), 'Hey Noa');
      expect(strip('What time is it, Noa?'), 'What time is it, Noa?');
      expect(strip('Hey there'), 'Hey there');
      expect(strip('Novak won today'), 'Novak won today');
    });
  });
}
