import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/utils/qlip_infer_audio_input.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_capability.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/features/ai_models/ai_models.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/speaker_id/providers/speaker_id_provider.dart';
import 'package:noa/services/image_scene_gate_service.dart';
import 'package:noa/services/voice/notes/captured_speech_nlp.dart';
import 'package:noa/services/voice/notes/glinerel_v1.dart';
import 'package:noa/services/voice/voice_session_mode.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

final _log = Logger('ModelSmokeTest');

enum _SmokeStatus { idle, running, pass, fail }

/// Per-model smoke tests gated by voice mode and vision kill switch.
class ModelSmokeTestPanel extends ConsumerStatefulWidget {
  const ModelSmokeTestPanel({super.key});

  @override
  ConsumerState<ModelSmokeTestPanel> createState() =>
      _ModelSmokeTestPanelState();
}

class _ModelSmokeTestPanelState extends ConsumerState<ModelSmokeTestPanel> {
  final Map<ModelId, _SmokeStatus> _status = {
    for (final id in ModelId.values) id: _SmokeStatus.idle,
  };
  final Map<ModelId, String> _messages = {};

  /// Null on a platform with no on-device voice pipeline.
  VoiceSessionMode? get _mode {
    if (!VasCapability.isSupported()) {
      return null;
    }
    return VoiceSessionMode.resolve();
  }

  bool get _visionOn =>
      UserPrefs().vlmPipelineTier != VlmPipelineTier.rawOnly &&
      VlmCapability.isPlatformVlmCapable;

  bool _isAllowed(ModelId id) {
    final mode = _mode;
    switch (id) {
      case ModelId.vad:
      case ModelId.wakeWord:
      case ModelId.smartTurn:
      case ModelId.speakerId:
        return mode == VoiceSessionMode.hybridListening ||
            mode == VoiceSessionMode.fullOnDevice;
      case ModelId.nemotronDiarization:
      case ModelId.glinerel:
        return mode == VoiceSessionMode.fullOnDevice;
      case ModelId.whisper:
      case ModelId.tts:
        return mode == VoiceSessionMode.fullOnDevice;
      case ModelId.vlm:
      case ModelId.imageEmbedding:
      case ModelId.textEmbedding:
        return mode == VoiceSessionMode.fullOnDevice && _visionOn;
    }
  }

  String _disabledReason(ModelId id) {
    final mode = _mode;
    if (mode == null) {
      return 'Platform not supported — local models off';
    }
    if (mode == VoiceSessionMode.hybridListening &&
        id != ModelId.vad &&
        id != ModelId.wakeWord &&
        id != ModelId.smartTurn &&
        id != ModelId.speakerId) {
      return 'Hybrid — speech/vision not loaded';
    }
    if (!_visionOn &&
        (id == ModelId.vlm ||
            id == ModelId.imageEmbedding ||
            id == ModelId.textEmbedding)) {
      return 'Vision models off';
    }
    return 'Not available in this mode';
  }

  String _label(ModelId id) {
    switch (id) {
      case ModelId.vad:
        return 'VAD';
      case ModelId.wakeWord:
        return 'Wake Word';
      case ModelId.smartTurn:
        return 'Smart Turn';
      case ModelId.whisper:
        return 'Whisper';
      case ModelId.speakerId:
        return 'Speaker ID';
      case ModelId.nemotronDiarization:
        return 'Nemotron';
      case ModelId.tts:
        return 'TTS';
      case ModelId.vlm:
        return 'VLM';
      case ModelId.imageEmbedding:
        return 'CLIP';
      case ModelId.textEmbedding:
        return 'Gemma';
      case ModelId.glinerel:
        return 'GLiNEREL';
    }
  }

  Future<void> _run(ModelId id) async {
    if (!_isAllowed(id) || _status[id] == _SmokeStatus.running) {
      return;
    }
    setState(() {
      _status[id] = _SmokeStatus.running;
      _messages[id] = 'Loading…';
    });
    try {
      final msg = await _smoke(id);
      if (!mounted) {
        return;
      }
      setState(() {
        _status[id] = _SmokeStatus.pass;
        _messages[id] = msg;
      });
    } catch (e, st) {
      _log.warning('Smoke $id failed: $e\n$st');
      if (!mounted) {
        return;
      }
      setState(() {
        _status[id] = _SmokeStatus.fail;
        _messages[id] = e.toString();
      });
    }
  }

  Future<String> _smoke(ModelId id) async {
    final registry = ref.read(modelRegistryProvider.notifier);
    await registry.ensureReady(id);

    switch (id) {
      case ModelId.vad:
        final silence = List<double>.filled(512, 0);
        await QlipSdk.infer(
          modelName: ModelConstants.vadModelName,
          inputJson: {'audio': qlipInferAudioInput(silence)},
        );
        return 'infer OK (silence chunk)';
      case ModelId.wakeWord:
        final chunk = List<double>.filled(1280, 0);
        await QlipSdk.infer(
          modelName: ModelConstants.wakeWordModelName,
          inputJson: {'audio': qlipInferAudioInput(chunk)},
        );
        return 'infer OK (WW chunk)';
      case ModelId.smartTurn:
        return 'loaded';
      case ModelId.whisper:
        final ready = await registry.ensureWhisperReadyForInference();
        if (!ready) {
          throw StateError('Whisper encoder not ready');
        }
        return 'encoder ready';
      case ModelId.speakerId:
        final enrolled = ref
            .read(speakerIdNotifierProvider.notifier)
            .isEnrolled;
        if (!enrolled) {
          return 'loaded (not enrolled — enroll on Halo connect)';
        }
        return 'loaded + enrolled';
      case ModelId.nemotronDiarization:
        // Needs speaker_id + whisper wired as a pipeline; a load is the smoke.
        return 'loaded';
      case ModelId.tts:
        return 'loaded';
      case ModelId.vlm:
        final ready = await registry.ensureVlmReadyForInference();
        if (!ready) {
          throw StateError('VLM not ready');
        }
        await registry.parkVlmIfIdle(captionQueueEmpty: true);
        return 'VLM load OK';
      case ModelId.imageEmbedding:
        await ref
            .read(imageSceneGateServiceProvider.notifier)
            .ensureModelsLoaded();
        if (!ref.read(imageSceneGateServiceProvider).clipLoaded) {
          throw StateError('CLIP failed to load');
        }
        return 'CLIP ready';
      case ModelId.textEmbedding:
        await ref
            .read(imageSceneGateServiceProvider.notifier)
            .ensureModelsLoaded();
        if (!ref.read(imageSceneGateServiceProvider).gemmaLoaded) {
          throw StateError('Gemma failed to load');
        }
        return 'Gemma ready';
      case ModelId.glinerel:
        if (CapturedSpeechNlp.shared.isRunning) {
          throw StateError('GLiNEREL busy with a note line — try again');
        }
        const sample = 'I met Sarah at Google in Berlin';
        final watch = Stopwatch()..start();
        final rows = await QlipSdk.infer(
          modelName: ModelConstants.glinerelModelName,
          inputJson: GlinerelV1.inferInput(
            sample,
            GlinerelV1.relationCalls.first,
          ),
        );
        final row = rows.isEmpty ? const <String, dynamic>{} : rows.first;
        final entities = (row['entities'] as List?)?.length ?? 0;
        final relations = (row['relations'] as List?)?.length ?? 0;
        return 'infer OK in ${watch.elapsedMilliseconds} ms '
            '($entities entities, $relations relations)';
    }
  }

  Color _statusColor(_SmokeStatus s) {
    switch (s) {
      case _SmokeStatus.idle:
        return AppColors.textColorGrey;
      case _SmokeStatus.running:
        return Colors.orange;
      case _SmokeStatus.pass:
        return Colors.green;
      case _SmokeStatus.fail:
        return Colors.red;
    }
  }

  @override
  Widget build(BuildContext context) {
    final mode = _mode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        const Text(
          'MODEL SMOKE TESTS',
          style: TextStyle(
            fontFamily: AppFonts.pixel,
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: Color(0xFF4eaef9),
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Mode: ${mode?.name ?? 'unsupported'} · Vision: ${_visionOn ? "ON" : "OFF"}. '
          'Buttons respect cloud / hybrid / full.',
          style: const TextStyle(fontSize: 10, color: AppColors.textColorGrey),
        ),
        const SizedBox(height: 8),
        for (final id in ModelId.values) ...[
          _row(id),
          const SizedBox(height: 6),
        ],
      ],
    );
  }

  Widget _row(ModelId id) {
    final allowed = _isAllowed(id);
    final status = _status[id]!;
    final msg = _messages[id];
    return Row(
      children: [
        SizedBox(
          width: 96,
          child: Text(
            _label(id),
            style: const TextStyle(
              fontFamily: AppFonts.pixel,
              fontSize: 9,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        FilledButton.tonal(
          onPressed: allowed && status != _SmokeStatus.running
              ? () => unawaited(_run(id))
              : null,
          style: FilledButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          ),
          child: Text(status == _SmokeStatus.running ? '…' : 'Test'),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            allowed ? (msg ?? status.name) : _disabledReason(id),
            style: TextStyle(
              fontSize: 10,
              color: allowed ? _statusColor(status) : AppColors.textColorGrey,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
