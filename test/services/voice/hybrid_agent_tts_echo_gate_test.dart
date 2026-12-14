import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/hybrid_agent_tts_echo_gate.dart';

void main() {
  group('shouldMuteHybridCloudInputDuringAgentTts', () {
    test('mutes while agent speaks and barge not accepted', () {
      expect(
        shouldMuteHybridCloudInputDuringAgentTts(
          agentSpeaking: true,
          bargeInAccepted: false,
        ),
        isTrue,
      );
    });

    test(
      'allows uplink after barge accept even if agentSpeaking still true',
      () {
        expect(
          shouldMuteHybridCloudInputDuringAgentTts(
            agentSpeaking: true,
            bargeInAccepted: true,
          ),
          isFalse,
        );
      },
    );

    test('allows uplink when agent is not speaking', () {
      expect(
        shouldMuteHybridCloudInputDuringAgentTts(
          agentSpeaking: false,
          bargeInAccepted: false,
        ),
        isFalse,
      );
    });
  });
}
