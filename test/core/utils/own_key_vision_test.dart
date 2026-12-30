import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_capability.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/services/voice/image_captioning_rpc_policy.dart';
import 'package:noa/services/voice/session_connect_model_gate.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

/// Own OpenAI / Gemini key: the agent hears and speaks, captions stay on the
/// phone. Plain hybrid sessions keep vision off.
void main() {
  setUp(() {
    VisionPipelineConfig.debugTier = VlmPipelineTier.captionClipGemma;
    VlmCapability.debugPlatformVlmCapable = true;
    VasCapability.setRealtimeAgentSession(true);
  });

  tearDown(() {
    VisionPipelineConfig.debugTier = null;
    VlmCapability.debugPlatformVlmCapable = null;
    VasCapability.setRealtimeAgentSession(false);
  });

  bool visionOnConnect({bool phone = false}) =>
      SessionConnectModelGate.shouldIncludeVisionOnConnect(
        glasslessPhone: phone,
        mode: VoiceSessionMode.hybridListening,
      );

  List<ModelId> connectOrder() => SessionConnectModelGate.connectUiModelOrder(
    VoiceSessionMode.hybridListening,
  );

  test('own key on a capable phone loads vision but no speech models', () {
    expect(VlmCapability.runsWithOwnKey, isTrue);
    expect(visionOnConnect(), isTrue);
    expect(connectOrder(), contains(ModelId.vlm));
    for (final id in [
      ModelId.whisper,
      ModelId.tts,
      ModelId.nemotronDiarization,
      ModelId.glinerel,
    ]) {
      expect(connectOrder(), isNot(contains(id)));
    }
    expect(VasCapability.isOnDeviceSpeechSupported(), isFalse);
  });

  test('Phone mode never loads vision', () {
    expect(visionOnConnect(phone: true), isFalse);
    expect(
      VisionPipelineConfig.prefetchOrder(
        speechOnDevice: false,
        includeVision: false,
      ),
      isNot(contains(ModelId.vlm)),
    );
  });

  test('plain hybrid keeps vision off', () {
    VasCapability.setRealtimeAgentSession(false);
    expect(VlmCapability.runsWithOwnKey, isFalse);
    expect(visionOnConnect(), isFalse);
    expect(connectOrder(), isNot(contains(ModelId.vlm)));
  });

  test('own key on a phone that cannot caption keeps vision off', () {
    VlmCapability.debugPlatformVlmCapable = false;
    expect(visionOnConnect(), isFalse);
    expect(connectOrder(), isNot(contains(ModelId.vlm)));
  });

  test('the agent is told about captions only with captions on', () {
    bool enabled({required bool captions}) => ImageCaptioningRpcPolicy.enabled(
      mode: VoiceSessionMode.hybridListening,
      phoneCanCaption: VlmCapability.isPlatformVlmCapable,
      captionEnabled: captions,
      ownKeyVision: true,
    );
    expect(enabled(captions: true), isTrue);
    expect(enabled(captions: false), isFalse);
  });
}
