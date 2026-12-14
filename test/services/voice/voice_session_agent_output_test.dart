import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/livekit_token.dart';
import 'package:noa/services/agent_rpc_client.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

void main() {
  test('there is no cloud-only mode — every session listens on-device', () {
    expect(VoiceSessionMode.values, [
      VoiceSessionMode.hybridListening,
      VoiceSessionMode.fullOnDevice,
    ]);
  });

  test('full on-device requires text agent output (vision-independent)', () {
    expect(VoiceSessionMode.fullOnDevice.requiresTextAgentOutputMode, isTrue);
    expect(VoiceSessionMode.fullOnDevice.usesCloudAgentSpeech, isFalse);
  });

  test('hybrid keeps cloud speech / webrtc — not text', () {
    expect(
      VoiceSessionMode.hybridListening.requiresTextAgentOutputMode,
      isFalse,
    );
    expect(VoiceSessionMode.hybridListening.usesCloudAgentSpeech, isTrue);
  });

  test('AgentOutputMode wire values match LiveKit agent protocol', () {
    expect(AgentOutputMode.text.value, 'text');
    expect(AgentOutputMode.audioWebRtc.value, 'audio');
  });

  test('only full on-device seeds token text/text I/O', () {
    expect(
      liveKitTokenIoModesForSession(
        isFullOnDevice:
            VoiceSessionMode.fullOnDevice.requiresTextAgentOutputMode,
      )?.inputMode,
      'text',
    );
    expect(
      liveKitTokenIoModesForSession(
        isFullOnDevice:
            VoiceSessionMode.hybridListening.requiresTextAgentOutputMode,
      ),
      isNull,
    );
  });
}
