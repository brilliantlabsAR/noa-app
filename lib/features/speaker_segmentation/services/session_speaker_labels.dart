import 'package:noa/features/speaker_segmentation/models/labeled_speaker_turn.dart';
import 'package:noa/services/voice/user_captured_speech_payload.dart';

/// Maps clip-local [LabeledSpeakerTurn.globalSpeakerId] to session-stable
/// `spk_N` labels for `user_captured_speech`.
class SessionSpeakerLabels {
  final Map<int, int> _otherToSession = <int, int>{};
  int _nextOther = 1;

  void reset() {
    _otherToSession.clear();
    _nextOther = 1;
  }

  /// Next free `spk_N`. Shared so every capture path in a session numbers
  /// other people from one counter (no two people get the same N).
  String nextOther() {
    final assigned = _nextOther;
    _nextOther += 1;
    return UserCapturedSpeechPayload.speakerUnknownIndex(assigned);
  }

  /// Wire speaker field: `user`, `spk_N`, or null when unknown.
  String? wireSpeaker(LabeledSpeakerTurn turn) {
    switch (turn.label) {
      case SpeakerTurnLabel.user:
        return UserCapturedSpeechPayload.speakerUser;
      case SpeakerTurnLabel.unknown:
        return null;
      case SpeakerTurnLabel.other:
        final existing = _otherToSession[turn.globalSpeakerId];
        if (existing != null) {
          return UserCapturedSpeechPayload.speakerUnknownIndex(existing);
        }
        final assigned = _nextOther;
        _nextOther += 1;
        _otherToSession[turn.globalSpeakerId] = assigned;
        return UserCapturedSpeechPayload.speakerUnknownIndex(assigned);
    }
  }
}
