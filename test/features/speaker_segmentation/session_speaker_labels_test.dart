import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/speaker_segmentation/models/labeled_speaker_turn.dart';
import 'package:noa/features/speaker_segmentation/models/speaker_interval.dart';
import 'package:noa/features/speaker_segmentation/services/session_speaker_labels.dart';
import 'package:noa/services/voice/user_captured_speech_payload.dart';

LabeledSpeakerTurn _turn({
  required SpeakerTurnLabel label,
  required int globalSpeakerId,
}) {
  return LabeledSpeakerTurn(
    interval: const SpeakerInterval(startSec: 0, endSec: 1, speakerIndex: 0),
    label: label,
    score: 0.9,
    accepted: label == SpeakerTurnLabel.user,
    globalSpeakerId: globalSpeakerId,
  );
}

void main() {
  test('maps user / other / unknown and keeps session-stable spk_N', () {
    final labels = SessionSpeakerLabels();
    expect(
      labels.wireSpeaker(
        _turn(label: SpeakerTurnLabel.user, globalSpeakerId: 0),
      ),
      UserCapturedSpeechPayload.speakerUser,
    );
    expect(
      labels.wireSpeaker(
        _turn(label: SpeakerTurnLabel.unknown, globalSpeakerId: 9),
      ),
      isNull,
    );
    expect(
      labels.wireSpeaker(
        _turn(label: SpeakerTurnLabel.other, globalSpeakerId: 4),
      ),
      'spk_1',
    );
    expect(
      labels.wireSpeaker(
        _turn(label: SpeakerTurnLabel.other, globalSpeakerId: 7),
      ),
      'spk_2',
    );
    expect(
      labels.wireSpeaker(
        _turn(label: SpeakerTurnLabel.other, globalSpeakerId: 4),
      ),
      'spk_1',
    );
    labels.reset();
    expect(
      labels.wireSpeaker(
        _turn(label: SpeakerTurnLabel.other, globalSpeakerId: 4),
      ),
      'spk_1',
    );
  });
}
