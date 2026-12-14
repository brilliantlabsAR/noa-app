import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/services/voice/capturing_audio_uplink_policy.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

void main() {
  group('CapturingAudioUplinkPolicy', () {
    test('hybrid publishes while idle capturing', () {
      for (final mode in [VoiceSessionMode.hybridListening]) {
        expect(
          CapturingAudioUplinkPolicy.shouldPublish(
            mode: mode,
            sessionPhase: SessionPhase.capturing,
            overlayActive: false,
            micMuted: false,
            chargingPaused: false,
          ),
          isTrue,
        );
      }
    });

    test('full on-device never uplinks capturing user_audio', () {
      expect(
        CapturingAudioUplinkPolicy.shouldPublish(
          mode: VoiceSessionMode.fullOnDevice,
          sessionPhase: SessionPhase.capturing,
          overlayActive: false,
          micMuted: false,
          chargingPaused: false,
        ),
        isFalse,
      );
    });

    test('conversing is not capturing uplink', () {
      expect(
        CapturingAudioUplinkPolicy.shouldPublish(
          mode: VoiceSessionMode.hybridListening,
          sessionPhase: SessionPhase.conversing,
          overlayActive: false,
          micMuted: false,
          chargingPaused: false,
        ),
        isFalse,
      );
    });

    test('overlay mute and charging pause block note-taker uplink', () {
      expect(
        CapturingAudioUplinkPolicy.shouldPublish(
          mode: VoiceSessionMode.hybridListening,
          sessionPhase: SessionPhase.capturing,
          overlayActive: true,
          micMuted: false,
          chargingPaused: false,
        ),
        isFalse,
      );
      expect(
        CapturingAudioUplinkPolicy.shouldPublish(
          mode: VoiceSessionMode.hybridListening,
          sessionPhase: SessionPhase.capturing,
          overlayActive: false,
          micMuted: true,
          chargingPaused: false,
        ),
        isFalse,
      );
      expect(
        CapturingAudioUplinkPolicy.shouldPublish(
          mode: VoiceSessionMode.hybridListening,
          sessionPhase: SessionPhase.capturing,
          overlayActive: false,
          micMuted: false,
          chargingPaused: true,
        ),
        isFalse,
      );
    });

    test('noteTakingActive gating when explicitly provided', () {
      expect(
        CapturingAudioUplinkPolicy.shouldPublish(
          mode: VoiceSessionMode.hybridListening,
          sessionPhase: SessionPhase.capturing,
          overlayActive: false,
          micMuted: false,
          chargingPaused: false,
          noteTakingActive: false,
        ),
        isFalse,
      );

      expect(
        CapturingAudioUplinkPolicy.shouldPublish(
          mode: VoiceSessionMode.hybridListening,
          sessionPhase: SessionPhase.capturing,
          overlayActive: false,
          micMuted: false,
          chargingPaused: false,
          noteTakingActive: true,
        ),
        isTrue,
      );
    });
  });
}
