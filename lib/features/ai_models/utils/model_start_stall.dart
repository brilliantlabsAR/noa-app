import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/play_ai_pack_settings.dart';

/// Stall window for [QlipSdk.startModel] with no progress ticks.
///
/// Android Play-pack hangs stay at 90s so Hugging Face fallback can run.
/// iOS Background Assets can sit silent for 30s before emitting `retrying`;
/// small-model iOS stalls are 90s so that window cannot race. Whisper / TTS /
/// VLM stay at 5 minutes (CoreML compile often has no ticks).
///
/// Offline Apple BA `waiting_for_network` is **not** a stall — the registry
/// skips this timeout while parked (see [baNetworkParkPoll]).
const Duration baNetworkParkPoll = Duration(seconds: 30);

Duration modelStartStallTimeout({
  required ModelId id,
  required bool isIos,
  required bool aiPackParked,
  required bool likelyNativeStart,
  int parkGraceMs = PlayAiPackSettings.parkGraceMs,
}) {
  if (aiPackParked) {
    return Duration(milliseconds: parkGraceMs + 15000);
  }
  if (likelyNativeStart) {
    return const Duration(minutes: 5);
  }
  switch (id) {
    case ModelId.whisper:
    case ModelId.tts:
    case ModelId.vlm:
      if (isIos) {
        return const Duration(minutes: 5);
      }
      return const Duration(seconds: 90);
    default:
      if (isIos) {
        return const Duration(seconds: 90);
      }
      return const Duration(seconds: 45);
  }
}
