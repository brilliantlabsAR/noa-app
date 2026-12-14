import 'dart:async';

import 'package:noa/features/ai_models/models/model_constants.dart';
import 'package:noa/features/ai_models/models/model_id.dart';

/// True when Qlip infer/prepare/start failed because the native slot was freed
/// (Dart [ModelPhase.ready] can still be stale). Cheap string check — call only
/// from existing `catch` paths.
bool isUnknownNativeModelError(Object error) {
  return error.toString().toLowerCase().contains('unknown model');
}

/// Maps `Unknown model: whisper` (and aliases) to a [ModelId]. Null if unmapped.
ModelId? modelIdFromUnknownNativeError(Object error, {ModelId? fallbackId}) {
  if (!isUnknownNativeModelError(error)) {
    return null;
  }
  final match = RegExp(
    r'unknown model:\s*([A-Za-z0-9_.-]+)',
    caseSensitive: false,
  ).firstMatch(error.toString());
  if (match == null) {
    return fallbackId;
  }
  return modelIdFromNativeSlotName(match.group(1)!) ?? fallbackId;
}

/// Native Qlip slot / type string → [ModelId].
ModelId? modelIdFromNativeSlotName(String name) {
  final token = name.trim().toLowerCase().replaceAll('-', '_');
  if (token.isEmpty) {
    return null;
  }
  if (token == ModelConstants.vadModelName ||
      token == 'silero_vad' ||
      token == 'vad') {
    return ModelId.vad;
  }
  if (token == ModelConstants.wakeWordModelName ||
      token == 'wake_word' ||
      token == 'wakeword') {
    return ModelId.wakeWord;
  }
  if (token == ModelConstants.smartTurnModelName ||
      token == 'smart_turn' ||
      token == 'smartturn') {
    return ModelId.smartTurn;
  }
  if (token == ModelConstants.whisperModelName ||
      token == 'thestage_asr' ||
      token.startsWith('whisper')) {
    return ModelId.whisper;
  }
  if (token == ModelConstants.speakerIdModelName || token == 'speaker_id') {
    return ModelId.speakerId;
  }
  if (token == ModelConstants.nemotronDiarizationModelName) {
    return ModelId.nemotronDiarization;
  }
  if (token == ModelConstants.glinerelModelName) {
    return ModelId.glinerel;
  }
  if (token == ModelConstants.vlmModelName ||
      token == 'lfm2_vl' ||
      token == 'lfm_vl' ||
      token == 'thestage_vl' ||
      token.contains('vlm')) {
    return ModelId.vlm;
  }
  if (token == ModelConstants.clipModelName ||
      token == 'mobile_clip_image' ||
      token == 'clip') {
    return ModelId.imageEmbedding;
  }
  if (token == ModelConstants.gemmaEmbedModelName ||
      token == 'embedding_gemma' ||
      token == 'gemma_embed') {
    return ModelId.textEmbedding;
  }
  // `tts_phonon_en`, `tts_pocket_fr`, …: the voice model per language.
  if (token.startsWith('neutts') ||
      token == 'tts' ||
      token.startsWith('tts_')) {
    return ModelId.tts;
  }
  return null;
}

Future<bool> Function(Object error, {ModelId? fallbackId})?
_boundUnknownNativeRecover;

/// Registry binds this once. Infer-only classes call [scheduleUnknownNativeRecover].
void bindUnknownNativeModelRecovery(
  Future<bool> Function(Object error, {ModelId? fallbackId})? recover,
) {
  _boundUnknownNativeRecover = recover;
}

/// Starts slot restore only when [error] is an unknown native model. No-op otherwise.
void scheduleUnknownNativeRecover(Object error, {ModelId? fallbackId}) {
  if (!isUnknownNativeModelError(error)) {
    return;
  }
  final recover = _boundUnknownNativeRecover;
  if (recover == null) {
    return;
  }
  unawaited(recover(error, fallbackId: fallbackId));
}
