/// JSON for the LiveKit `user_captured_speech` Narrative passthrough.
abstract final class UserCapturedSpeechPayload {
  UserCapturedSpeechPayload._();

  static const String speakerUser = 'user';

  static String speakerUnknownIndex(int sessionIndex) => 'spk_$sessionIndex';

  /// UI name for a wire speaker: `user` → You, `spk_N` → Person N, else Unknown.
  static String speakerDisplayName(String? speaker) {
    if (speaker == speakerUser) {
      return 'You';
    }
    if (speaker != null && speaker.startsWith('spk_')) {
      final index = int.tryParse(speaker.substring(4));
      if (index != null) {
        return 'Person $index';
      }
    }
    return 'Unknown';
  }

  static Map<String, dynamic> record({
    required String text,
    required DateTime captureTimestamp,
    required DateTime uploadTimestamp,
    required String device,
    String? speaker,
    Map<String, dynamic>? nlp,
    String? clientMessageId,
  }) {
    return <String, dynamic>{
      'text': text,
      'capture_timestamp_ms': captureTimestamp.millisecondsSinceEpoch,
      'upload_timestamp_ms': uploadTimestamp.millisecondsSinceEpoch,
      'device': device,
      if (speaker != null && speaker.isNotEmpty) 'speaker': speaker,
      // Optional `glinerel-v1` block for [text] as sent (CapturedSpeechNlp).
      'nlp': ?nlp,
      // GLiNEREL batch path: the block comes later in `user_nlp`, naming
      // this ID; the server waits for it (server NLP contract, §9).
      if (clientMessageId != null) ...{
        'client_message_id': clientMessageId,
        'nlp_expected': true,
      },
    };
  }
}
