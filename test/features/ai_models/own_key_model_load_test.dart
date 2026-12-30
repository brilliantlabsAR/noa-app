import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_capability.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/model_status.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/services/vas_model_load_sequence.dart';
import 'package:noa/features/ai_models/services/vas_session_model_coordinator.dart';
import 'package:noa/services/voice/session_connect_model_gate.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

/// Records what the load sequence starts, without the native SDK.
class _RecordingRegistry extends ModelRegistry {
  final started = <ModelId>[];
  final stopped = <ModelId>[];
  int vlmParks = 0;

  @override
  ModelRegistryState build() => {
    for (final id in ModelId.values) id: const ModelStatus(),
  };

  @override
  Future<void> ensureReady(ModelId id) async {
    started.add(id);
    state = {...state, id: const ModelStatus(phase: ModelPhase.ready)};
  }

  @override
  Future<void> parkVlmEngines() async {
    vlmParks++;
  }

  @override
  Future<void> stopAndResetModel(
    ModelId id, {
    bool allowDuringSessionLoad = false,
  }) async {
    stopped.add(id);
    state = {...state, id: const ModelStatus()};
  }
}

/// The models an own OpenAI / Gemini key session really loads.
void main() {
  late ProviderContainer container;
  late _RecordingRegistry registry;

  setUp(() {
    VisionPipelineConfig.debugTier = VlmPipelineTier.captionClipGemma;
    VlmCapability.debugPlatformVlmCapable = true;
    VasCapability.setRealtimeAgentSession(true);
    container = ProviderContainer(
      overrides: [modelRegistryProvider.overrideWith(_RecordingRegistry.new)],
    );
    registry =
        container.read(modelRegistryProvider.notifier) as _RecordingRegistry;
  });

  tearDown(() {
    container.dispose();
    VasModelLoadSequence.resetVlmNpuWarmTouchForProcess();
    VisionPipelineConfig.debugTier = null;
    VlmCapability.debugPlatformVlmCapable = null;
    VasCapability.setRealtimeAgentSession(false);
  });

  Future<void> connectLoad({bool phone = false, bool Function()? abort}) =>
      VasModelLoadSequence.run(
        registry: registry,
        mode: VasModelLoadMode.connect,
        logTag: 'TEST',
        includeVlmWarmCache: !phone,
        skipVlmEncoder: phone,
        speechOnDevice: false,
        shouldAbort: abort,
      );

  const listening = [ModelId.vad, ModelId.wakeWord, ModelId.speakerId];

  test('own key loads listening, then vision, and nothing else', () async {
    await connectLoad();

    expect(registry.started, [...listening, ModelId.vlm]);
    expect(registry.vlmParks, 1);
    expect(registry.stopped, isEmpty);
  });

  test('own key in Phone mode loads no vision', () async {
    await connectLoad(phone: true);
    expect(registry.started, listening);
  });

  test('own key on a phone that cannot caption loads no vision', () async {
    VlmCapability.debugPlatformVlmCapable = false;
    await connectLoad();
    expect(registry.started, listening);
  });

  test('an aborted load does not start vision', () async {
    await connectLoad(
      abort: () => registry.started.contains(ModelId.speakerId),
    );
    expect(registry.started, listening);
  });

  test('plain hybrid still loads Smart Turn, and no vision', () async {
    VasCapability.setRealtimeAgentSession(false);
    await connectLoad();
    expect(registry.started, [
      ModelId.vad,
      ModelId.wakeWord,
      ModelId.smartTurn,
      ModelId.speakerId,
    ]);
  });

  bool pipelineReady() => SessionConnectModelGate.isVoicePipelineReady(
    container.read(modelRegistryProvider),
    VoiceSessionMode.hybridListening,
    includeVision: false,
  );

  test('voice is ready without Smart Turn until the key is removed', () async {
    await connectLoad();
    expect(pipelineReady(), isTrue);
    expect(areVasListeningModelsReady(registry.state), isTrue);

    VasCapability.setRealtimeAgentSession(false);
    expect(pipelineReady(), isFalse);

    // The next connect loads only what is missing.
    registry.started.clear();
    await connectLoad();
    expect(registry.started, [ModelId.smartTurn]);
    expect(pipelineReady(), isTrue);
  });

  test('a saved key skips Smart Turn before a session is bound', () {
    VasCapability.setRealtimeAgentSession(false);
    VasCapability.setOwnRealtimeKeySaved(true);

    for (final speech in [false, true]) {
      expect(
        vasRequiredSessionModelIds(speechOnDevice: speech),
        isNot(contains(ModelId.smartTurn)),
      );
      expect(
        VisionPipelineConfig.prefetchOrder(speechOnDevice: speech),
        isNot(contains(ModelId.smartTurn)),
      );
    }
    // Only Smart Turn changes: the speech models still load at Home.
    expect(
      vasRequiredSessionModelIds(speechOnDevice: true),
      containsAll([ModelId.whisper, ModelId.tts]),
    );
  });
}
