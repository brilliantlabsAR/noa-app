import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/on_device_model_issue.dart';

void main() {
  test('classifies Play pack stall vs unknown-model vs timeout', () {
    final pack = classifyOnDeviceModelIssue(
      id: ModelId.tts,
      label: 'AI Voice',
      raw: 'TimeoutException: startModel stalled for tts aipack waiting_for',
    );
    expect(pack.kind, OnDeviceModelIssueKind.timeout);
    expect(pack.userMessage, contains('AI Voice'));
    expect(pack.rawMessage, contains('aipack'));

    final unknown = classifyOnDeviceModelIssue(
      id: ModelId.whisper,
      label: 'Speech-to-Text',
      raw: 'Unknown model whisper',
    );
    expect(unknown.kind, OnDeviceModelIssueKind.notLoaded);
    expect(unknown.userMessage, contains('not in memory'));

    final start = classifyOnDeviceModelIssue(
      id: ModelId.vad,
      label: 'Voice Listener',
      raw: 'PlatformException(qlip_sdk_error, startModel failed, null, null)',
    );
    expect(start.kind, OnDeviceModelIssueKind.startFailed);
  });

  test('copy text includes raw SDK error', () {
    final issue = classifyOnDeviceModelIssue(
      id: ModelId.whisper,
      label: 'Speech-to-Text',
      raw: 'PlatformException(qlip_sdk_error, boom)',
    );
    final copied = onDeviceModelIssuesCopyText([issue]);
    expect(copied, contains('Speech-to-Text'));
    expect(copied, contains('Raw: PlatformException'));
    expect(copied, isNot(contains('On-device AI failed to start. Stay on Wi')));
  });
}
