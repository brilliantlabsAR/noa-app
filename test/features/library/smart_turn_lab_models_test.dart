import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/library/widgets/smart_turn_lab_models.dart';

void main() {
  group('SmartTurnLabClip.ranges', () {
    test('empty audio has no ranges', () {
      expect(
        SmartTurnLabClip.ranges(totalSamples: 0, splitAtSamples: [100]),
        isEmpty,
      );
    });

    test('no pauses is one range', () {
      final ranges = SmartTurnLabClip.ranges(
        totalSamples: 16000,
        splitAtSamples: const [],
      );
      expect(ranges, hasLength(1));
      expect(ranges.first.startSample, 0);
      expect(ranges.first.endSample, 16000);
    });

    test('one mid pause splits into two clips', () {
      final ranges = SmartTurnLabClip.ranges(
        totalSamples: 1000,
        splitAtSamples: const [400],
      );
      expect(ranges, hasLength(2));
      expect(ranges[0].length, 400);
      expect(ranges[1].startSample, 400);
      expect(ranges[1].endSample, 1000);
    });

    test('drops marks at 0, total, and duplicates', () {
      final ranges = SmartTurnLabClip.ranges(
        totalSamples: 1000,
        splitAtSamples: const [0, 400, 400, 1000, 2500],
      );
      expect(ranges, hasLength(2));
      expect(ranges[0].endSample, 400);
    });
  });

  group('SmartTurnLabClip.transcriptsDiverge', () {
    test('single part is not a rewrite', () {
      expect(
        SmartTurnLabClip.transcriptsDiverge('Remind me to call Mom at 6.', [
          'Remind me to call Mom at 6.',
        ]),
        isFalse,
      );
    });

    test('and-join keeps both thoughts — not a rewrite', () {
      expect(
        SmartTurnLabClip.transcriptsDiverge(
          'Remind me to call Mom at 6 and also add milk to the list.',
          ['Remind me to call Mom at 6.', 'Also add milk to the list.'],
        ),
        isFalse,
      );
    });

    test('correction overwrite is a rewrite', () {
      expect(
        SmartTurnLabClip.transcriptsDiverge('Set a timer for 10 minutes.', [
          'Set a timer for 20 minutes.',
          'Wait, make that 10.',
        ]),
        isTrue,
      );
    });
  });

  test('trial shareText includes both columns', () {
    const trial = SmartTurnLabTrial(
      reason: 'smart-turn',
      combinedTranscript: 'Set a timer for 10 minutes.',
      segmentTranscripts: [
        'Set a timer for 20 minutes.',
        'Wait, make that 10.',
      ],
      pauseMsList: [1400],
      durationMs: 4000,
      policyHybrid: false,
      wouldProductionSplit: true,
    );
    expect(trial.diverged, isTrue);
    expect(trial.isMismatch, isTrue);
    expect(trial.shareText, contains('Clip A (Noah would answer this)'));
    expect(trial.shareText, contains('How I expected'));
    expect(trial.shareText, contains('20 minutes'));
    expect(trial.hasAudio, isFalse);
  });

  group('smartTurnLabWouldJumpIn', () {
    test('kept talking after COMMIT is jumpy', () {
      expect(
        smartTurnLabWouldJumpIn(
          commitSilenceMs: 1500,
          keptTalkingAfterCommit: true,
        ),
        isTrue,
      );
    });

    test('COMMIT under hitch floor is jumpy', () {
      expect(
        smartTurnLabWouldJumpIn(
          commitSilenceMs: 256,
          keptTalkingAfterCommit: false,
        ),
        isTrue,
      );
    });

    test('high-done 450ms COMMIT without continuation is not jumpy', () {
      expect(
        smartTurnLabWouldJumpIn(
          commitSilenceMs: 450,
          keptTalkingAfterCommit: false,
        ),
        isFalse,
      );
    });

    test('COMMIT after 900ms without continuation is not jumpy', () {
      expect(
        smartTurnLabWouldJumpIn(
          commitSilenceMs: 1100,
          keptTalkingAfterCommit: false,
        ),
        isFalse,
      );
    });
  });
}
