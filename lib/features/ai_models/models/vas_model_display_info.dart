import 'package:material_ui/material_ui.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/services/model_prefetch_checkpoint.dart';

/// Display metadata for a VAS prefetch model row (login + BLE loading).
class VasModelDisplayInfo {
  const VasModelDisplayInfo({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.icon,
  });

  final ModelId id;
  final String label;
  final String subtitle;
  final IconData icon;

  static final Map<ModelId, VasModelDisplayInfo> _byId = {
    for (final info in kVasModelDisplayInfos) info.id: info,
  };

  static VasModelDisplayInfo? of(ModelId id) => _byId[id];

  static String labelOf(ModelId id) => of(id)?.label ?? id.name;

  static String loadPhase(ModelId id, {String? step}) {
    final base = labelOf(id);
    if (step == null || step.isEmpty) {
      return 'Loading $base…';
    }
    return 'Loading $base ($step)…';
  }

  static String haloPhase(ModelId id) => 'Loading ${labelOf(id)}…';
}

/// Prefetch order aligned with [kVasPrefetchModelOrder].
const List<VasModelDisplayInfo> kVasModelDisplayInfos = [
  VasModelDisplayInfo(
    id: ModelId.vad,
    label: 'Voice Listener',
    subtitle: 'Speech activity detection',
    icon: Icons.graphic_eq_rounded,
  ),
  VasModelDisplayInfo(
    id: ModelId.wakeWord,
    label: 'Hey Noa',
    subtitle: 'Wake word recognition',
    icon: Icons.mic_rounded,
  ),
  VasModelDisplayInfo(
    id: ModelId.smartTurn,
    label: 'Turn Detector',
    subtitle: 'End-of-turn (smart-turn)',
    icon: Icons.swap_horiz_rounded,
  ),
  VasModelDisplayInfo(
    id: ModelId.whisper,
    label: 'Speech-to-Text',
    subtitle: 'On-device transcription',
    icon: Icons.record_voice_over_rounded,
  ),
  VasModelDisplayInfo(
    id: ModelId.speakerId,
    label: 'Voice Profile',
    subtitle: 'Speaker verification model',
    icon: Icons.fingerprint_rounded,
  ),
  VasModelDisplayInfo(
    id: ModelId.tts,
    label: 'AI Voice',
    subtitle: 'Text-to-speech synthesis',
    icon: Icons.volume_up_rounded,
  ),
  // Full on-device only: loads after the voice model (one native start at a time);
  // the session load keeps it resident.
  VasModelDisplayInfo(
    id: ModelId.nemotronDiarization,
    label: 'Speaker Split',
    subtitle: 'Who said what in notes (Nemotron)',
    icon: Icons.groups_rounded,
  ),
  // Builds that carry it ([GlinerelVoiceModel.inBuild]: every build by
  // default): loads after Speaker Split and stays resident.
  VasModelDisplayInfo(
    id: ModelId.glinerel,
    label: 'Memory Tags',
    subtitle: 'People, places and links in notes (GLiNEREL)',
    icon: Icons.sell_rounded,
  ),
  VasModelDisplayInfo(
    id: ModelId.vlm,
    label: 'Vision Model',
    subtitle: 'On-device image captioning',
    icon: Icons.photo_camera_rounded,
  ),
  VasModelDisplayInfo(
    id: ModelId.imageEmbedding,
    label: 'Scene Gate',
    subtitle: 'MobileCLIP image matching',
    icon: Icons.image_search_rounded,
  ),
  VasModelDisplayInfo(
    id: ModelId.textEmbedding,
    label: 'Caption Embedding',
    subtitle: 'Embedding Gemma text matching',
    icon: Icons.text_fields_rounded,
  ),
];

/// Display rows for the active VAS tier (hybrid hides speech + VLM), in
/// load order — [VisionPipelineConfig.prefetchOrder] is the single source of
/// truth, so the rows can never disagree with the sequence that loads them.
List<VasModelDisplayInfo> vasModelDisplayInfosForTier({
  bool? speechOnDevice,
  bool includeVlm = true,
}) {
  final speech = speechOnDevice ?? VasCapability.isOnDeviceSpeechSupported();
  final rows = <VasModelDisplayInfo>[];
  for (final id in VisionPipelineConfig.prefetchOrder(speechOnDevice: speech)) {
    if (!includeVlm && id == ModelId.vlm) {
      continue;
    }
    final info = VasModelDisplayInfo.of(id);
    if (info != null) {
      rows.add(info);
    }
  }
  return rows;
}
