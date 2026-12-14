import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/speaker_id_constants.dart';
import 'package:noa/features/speaker_id/services/speaker_enrollment_recorder.dart';

void main() {
  group('Android enrollment phone mic-live gate', () {
    test('all-zero cold-start buffer is not live', () {
      expect(
        SpeakerEnrollmentRecorder.recentWindowIsLive(
          List<double>.filled(1280, 0.0),
        ),
        isFalse,
      );
    });

    test('quiet-room ambient below speech minRms is still live', () {
      // Field log: first window RMS ≈ 0.0018 while user has not spoken yet.
      final samples = List<double>.filled(1280, 0.0018);
      expect(SpeakerEnrollmentRecorder.recentWindowIsLive(samples), isTrue);
      expect(0.0018 < SpeakerIdConstants.minRms, isTrue);
    });

    test('speech-level energy is live', () {
      final samples = List<double>.filled(2560, 0.0);
      for (var i = 1280; i < samples.length; i++) {
        samples[i] = 0.05;
      }
      expect(SpeakerEnrollmentRecorder.recentWindowIsLive(samples), isTrue);
    });

    test('short buffer is not yet live', () {
      expect(
        SpeakerEnrollmentRecorder.recentWindowIsLive(
          List<double>.filled(640, 0.05),
        ),
        isFalse,
      );
    });

    test('mic-live floor is far below speech minRms', () {
      expect(
        SpeakerIdConstants.enrollmentMicLiveMinRms < SpeakerIdConstants.minRms,
        isTrue,
      );
    });
  });
}
