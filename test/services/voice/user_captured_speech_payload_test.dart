import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/user_captured_speech_payload.dart';

void main() {
  test('record includes optional speaker and epoch timestamps', () {
    final captured = DateTime.utc(2026, 9, 4, 10);
    final uploaded = DateTime.utc(2026, 9, 4, 10, 0, 1);
    final payload = UserCapturedSpeechPayload.record(
      text: 'hello',
      captureTimestamp: captured,
      uploadTimestamp: uploaded,
      device: 'halo',
      speaker: UserCapturedSpeechPayload.speakerUser,
    );
    expect(payload['text'], 'hello');
    expect(payload['device'], 'halo');
    expect(payload['speaker'], 'user');
    expect(payload['capture_timestamp_ms'], captured.millisecondsSinceEpoch);
    expect(payload['upload_timestamp_ms'], uploaded.millisecondsSinceEpoch);
  });

  test('omits speaker when unknown', () {
    final payload = UserCapturedSpeechPayload.record(
      text: 'noise',
      captureTimestamp: DateTime.utc(2026, 1, 1),
      uploadTimestamp: DateTime.utc(2026, 1, 1),
      device: 'phone',
    );
    expect(payload.containsKey('speaker'), isFalse);
    expect(UserCapturedSpeechPayload.speakerUnknownIndex(2), 'spk_2');
  });

  test('nlp block only when given', () {
    final without = UserCapturedSpeechPayload.record(
      text: 'hi',
      captureTimestamp: DateTime.utc(2026, 1, 1),
      uploadTimestamp: DateTime.utc(2026, 1, 1),
      device: 'halo',
    );
    expect(without.containsKey('nlp'), isFalse);
    final block = <String, dynamic>{'labels_version': 'glinerel-v1'};
    final withBlock = UserCapturedSpeechPayload.record(
      text: 'hi',
      captureTimestamp: DateTime.utc(2026, 1, 1),
      uploadTimestamp: DateTime.utc(2026, 1, 1),
      device: 'halo',
      nlp: block,
    );
    expect(withBlock['nlp'], same(block));
  });

  group('speakerDisplayName', () {
    test('maps wire speakers to UI names', () {
      expect(UserCapturedSpeechPayload.speakerDisplayName('user'), 'You');
      expect(UserCapturedSpeechPayload.speakerDisplayName('spk_1'), 'Person 1');
      expect(
        UserCapturedSpeechPayload.speakerDisplayName('spk_12'),
        'Person 12',
      );
      expect(UserCapturedSpeechPayload.speakerDisplayName(null), 'Unknown');
      expect(UserCapturedSpeechPayload.speakerDisplayName('spk_x'), 'Unknown');
    });
  });

  test('batch path: ID and nlp_expected only when an ID is given', () {
    final plain = UserCapturedSpeechPayload.record(
      text: 'hi',
      captureTimestamp: DateTime.utc(2026, 1, 1),
      uploadTimestamp: DateTime.utc(2026, 1, 1),
      device: 'halo',
    );
    expect(plain.containsKey('client_message_id'), isFalse);
    expect(plain.containsKey('nlp_expected'), isFalse);
    final batched = UserCapturedSpeechPayload.record(
      text: 'hi',
      captureTimestamp: DateTime.utc(2026, 1, 1),
      uploadTimestamp: DateTime.utc(2026, 1, 1),
      device: 'halo',
      clientMessageId: 'p:abc',
    );
    expect(batched['client_message_id'], 'p:abc');
    expect(batched['nlp_expected'], isTrue);
    expect(batched.containsKey('nlp'), isFalse);
  });
}
