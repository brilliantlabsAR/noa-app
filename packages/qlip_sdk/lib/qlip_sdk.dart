import 'dart:async';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';

/// Thermal-throttle policy (Android). No-op on iOS.
enum ThermalPolicy { off, throttleOnSevere, throttleOnModerate }

/// Whether a model bundle is available for THIS device, as
/// reported by [QlipSdk.checkModelAvailability] — resolvable
/// before [QlipSdk.initialize], with no token and no download.
enum ModelAvailability {
  /// A published NPU (Qualcomm HTP) bundle exists for this
  /// device's SoC variant.
  npu,

  /// No NPU bundle for this device, but a published CPU bundle
  /// exists (runnable, slower).
  cpu,

  /// The given path is a local bundle present on disk.
  local,

  /// An AI pack is delivered or fetchable, but this device could
  /// not be identified — Play's device targeting decides the
  /// variant at delivery, so npu-vs-cpu is unknowable up front.
  /// Treat as available; the model status after `startModel`
  /// reports the actual device.
  deviceUnknown,

  /// Nothing available — see [ModelAvailabilityResult.reason].
  none,

  /// The native side returned a value this Dart version doesn't
  /// know (forward-compat guard).
  unknown,
}

ModelAvailability _availabilityFromRaw(String? raw) {
  switch (raw) {
    case 'npu':
      return ModelAvailability.npu;
    case 'cpu':
      return ModelAvailability.cpu;
    case 'local':
      return ModelAvailability.local;
    case 'device_unknown':
      return ModelAvailability.deviceUnknown;
    case 'none':
      return ModelAvailability.none;
    default:
      return ModelAvailability.unknown;
  }
}

/// Result of [QlipSdk.checkModelAvailability].
class ModelAvailabilityResult {
  /// The headline answer (npu / cpu / local / none).
  final ModelAvailability availability;

  /// Detail behind [availability]: one of `npu_bundle`,
  /// `cpu_bundle`, `local_bundle`, `local_missing`,
  /// `aipack_pack` (Play AI pack delivered or fetchable),
  /// `not_published`, `network_unreachable`.
  final String reason;

  /// Detected device variant (e.g. `qualcomm_sm8650`, or `cpu`
  /// / `qualcomm_unknown` on devices with no supported NPU) —
  /// meaningful even when [availability] is `none`.
  final String variant;

  /// The matched URL (HF) or path (local), when one was found.
  final String? source;

  const ModelAvailabilityResult({
    required this.availability,
    required this.reason,
    required this.variant,
    this.source,
  });

  /// True when an on-device NPU bundle is available.
  bool get hasNpu => availability == ModelAvailability.npu;

  factory ModelAvailabilityResult.fromMap(Map<String, dynamic> map) {
    return ModelAvailabilityResult(
      availability: _availabilityFromRaw(map['availability'] as String?),
      reason: (map['reason'] as String?) ?? 'unknown',
      variant: (map['variant'] as String?) ?? 'unknown',
      source: map['source'] as String?,
    );
  }
}

String _thermalPolicyName(ThermalPolicy p) {
  switch (p) {
    case ThermalPolicy.off:
      return 'off';
    case ThermalPolicy.throttleOnSevere:
      return 'throttle_on_severe';
    case ThermalPolicy.throttleOnModerate:
      return 'throttle_on_moderate';
  }
}

/// Thrown by [QlipSdk.infer] when the SDK refuses dispatch under thermal pressure (Android).
class ThermalThrottleException implements Exception {
  ThermalThrottleException({required this.status, required this.level});
  final String status;
  final int level;

  @override
  String toString() =>
      'ThermalThrottleException(status: $status, level: $level)';
}

/// Thrown when LLM input exceeds bundle capacity (Android Genie).
class InputTooLongException implements Exception {
  InputTooLongException({required this.message});
  final String message;

  @override
  String toString() => 'InputTooLongException: $message';
}

/// Thrown when one streamed sentence exceeds bundle capacity (Android).
class SentenceTooLongException implements Exception {
  SentenceTooLongException({required this.message});
  final String message;

  @override
  String toString() => 'SentenceTooLongException: $message';
}

/// Thrown by [QlipSdk.startModel] / [QlipSdk.prepareModel] when a bundle-backed
/// model cannot be loaded (missing/incomplete engines, etc.).
class ModelUnavailableException implements Exception {
  ModelUnavailableException({
    required this.message,
    this.modelName,
    this.detail,
  });

  /// User-facing sentence. Safe to show.
  final String message;

  /// Registry name of the model that failed, when known.
  final String? modelName;

  /// Technical cause for logs / crash reports — do not show to users.
  final String? detail;

  @override
  String toString() => detail == null
      ? 'ModelUnavailableException: $message'
      : 'ModelUnavailableException: $message ($detail)';
}

/// A device key registered by [QlipSdk.deviceRegistration]
/// and waiting for confirmation by the app's backend.
class DeviceRegistration {
  DeviceRegistration._({
    required this.clientId,
    required this.deviceId,
    required this.keyId,
    required this.platform,
    required this.development,
  });

  factory DeviceRegistration._fromMap(Map raw) => DeviceRegistration._(
    clientId: raw['client_id'] as String,
    deviceId: raw['device_id'] as String,
    keyId: raw['key_id'] as String,
    platform: raw['platform'] as String,
    development: raw['development'] == true,
  );

  /// The app's public client id.
  final String clientId;

  /// Stable id of this device for this app. Stays the same
  /// across reinstalls; changes when the device is erased.
  final String deviceId;

  /// Id of the new device key.
  final String keyId;

  /// `APPLE` or `ANDROID`; the confirm call needs it.
  final String platform;

  /// Android: a development key (limited per client id, not billed)
  /// rather than a production key. Always `false` on iOS, where the
  /// build's App Attest environment decides.
  final bool development;
}

/// Device-key mode: this install has no device key TheStage
/// accepts (never registered, not confirmed yet, or revoked).
/// Run [QlipSdk.deviceRegistration], have your backend confirm
/// the key and initialize again.
class DeviceNotRegisteredException implements Exception {
  DeviceNotRegisteredException({required this.message});

  final String message;

  @override
  String toString() => 'DeviceNotRegisteredException: $message';
}

/// Thrown by [QlipSdk.deviceRegistration] when TheStage refuses
/// the registration: the client, the app or the SDK version is
/// not enabled, or the limit of development keys is reached.
class DeviceRegistrationRejectedException implements Exception {
  DeviceRegistrationRejectedException({required this.message});

  final String message;

  @override
  String toString() => 'DeviceRegistrationRejectedException: $message';
}

/// Thrown by [QlipSdk.deviceRegistration] on a device that
/// cannot create an attested hardware key. Such a device
/// cannot use device-key mode.
class DeviceNotSupportedException implements Exception {
  DeviceNotSupportedException({required this.message});

  final String message;

  @override
  String toString() => 'DeviceNotSupportedException: $message';
}

Never _rethrowTyped(PlatformException e) {
  if (e.code == 'THERMAL_THROTTLE') {
    final details = e.details;
    var status = 'UNKNOWN';
    var level = 0;
    if (details is Map) {
      status = (details['status'] as String?) ?? status;
      final raw = details['level'];
      if (raw is int) {
        level = raw;
      } else if (raw is num) {
        level = raw.toInt();
      }
    }
    throw ThermalThrottleException(status: status, level: level);
  }
  if (e.code == 'INPUT_TOO_LONG') {
    throw InputTooLongException(message: e.message ?? 'Input too long');
  }
  if (e.code == 'SENTENCE_TOO_LONG') {
    throw SentenceTooLongException(
      message: e.message ?? 'One of the sentences is too long',
    );
  }
  if (e.code == 'MODEL_UNAVAILABLE') {
    final d = e.details;
    final extra = d is Map ? d : const <Object?, Object?>{};
    throw ModelUnavailableException(
      message: e.message ?? 'Model unavailable',
      modelName: extra['model_name'] as String?,
      detail: extra['detail'] as String?,
    );
  }
  if (e.code == 'DEVICE_NOT_REGISTERED') {
    throw DeviceNotRegisteredException(
      message: e.message ?? 'Device not registered',
    );
  }
  if (e.code == 'QLIP_SDK_ERROR' && _isDownloadNetworkFailure(e.message)) {
    throw ModelUnavailableException(
      message: 'Model download failed. Try again on a stable connection.',
      detail: e.message,
    );
  }
  throw e;
}

bool _isDownloadNetworkFailure(String? message) {
  if (message == null || message.isEmpty) {
    return false;
  }
  final lower = message.toLowerCase();
  return lower.contains('hf download') || lower.contains('http 206');
}

bool get _isAndroid => !kIsWeb && Platform.isAndroid;

/// Why a staged bundle is not the one that should be staged (AndroidSDK
/// 0.3+). [ModelUpdate.installed] / [ModelUpdate.available] are in this
/// kind's identity space and never comparable across kinds.
enum UpdateKind {
  /// The pinned HF commit moved (or the staged bundle predates pinning).
  revision,

  /// The app ships an AI pack at a different release tag than the staged one.
  tag,

  /// The app names a different delivery route (`hf` / `aipack` / `local`)
  /// than the staged bundle came from; the next load transfers it again.
  route,
}

/// A staged bundle that should be replaced — see
/// [QlipSdk.updateAvailable]. Reported only: a load never replaces it; take
/// it with `prefetchModel(..., replaceExisting: true)`.
class ModelUpdate {
  const ModelUpdate({
    required this.modelType,
    required this.variant,
    required this.installed,
    required this.available,
    required this.kind,
  });

  final String modelType;
  final String variant;

  /// Identity of the bundle on disk now.
  final String installed;

  /// Identity that should be staged.
  final String available;
  final UpdateKind kind;

  factory ModelUpdate.fromMap(Map<String, dynamic> m) {
    final kind = switch (m['kind'] as String?) {
      'tag' => UpdateKind.tag,
      'route' => UpdateKind.route,
      _ => UpdateKind.revision,
    };
    return ModelUpdate(
      modelType: (m['model_type'] as String?) ?? '',
      variant: (m['variant'] as String?) ?? '',
      installed: (m['installed'] as String?) ?? '',
      available: (m['available'] as String?) ?? '',
      kind: kind,
    );
  }
}

/// Where a model start currently is.
///
/// Apple SDK phases: downloading, unpacking, preparing, compiling,
/// loading, ready, unknown. [compiling] is CoreML specializing for the
/// Neural Engine (never emitted on Android).
///
/// Android Play AI packs add [waitingForWifi] / [waitingForConfirmation].
/// Apple never emits those.
///
/// Apple Background Assets add [waitingForNetwork] / [retrying] when a
/// Wi-Fi ↔ cellular switch wedges the OS transfer. Android never emits those.
enum ModelLoadPhase {
  downloading,
  unpacking,
  preparing,
  compiling,
  loading,
  waitingForWifi,
  waitingForConfirmation,
  waitingForNetwork,
  retrying,
  ready,
  unknown;

  /// Wire value as emitted by the native SDKs (snake_case for parked phases).
  String get wireName => switch (this) {
    ModelLoadPhase.waitingForWifi => 'waiting_for_wifi',
    ModelLoadPhase.waitingForConfirmation => 'waiting_for_confirmation',
    ModelLoadPhase.waitingForNetwork => 'waiting_for_network',
    _ => name,
  };

  static ModelLoadPhase parse(String? raw) {
    for (final p in ModelLoadPhase.values) {
      if (p.wireName == raw || p.name == raw) {
        return p;
      }
    }
    return ModelLoadPhase.unknown;
  }

  /// Short human-readable label for a status line.
  String get label => switch (this) {
    ModelLoadPhase.downloading => 'Downloading',
    ModelLoadPhase.unpacking => 'Unpacking',
    ModelLoadPhase.preparing => 'Preparing',
    ModelLoadPhase.compiling => 'Compiling',
    ModelLoadPhase.loading => 'Loading',
    ModelLoadPhase.waitingForWifi => 'Waiting for Wi-Fi',
    ModelLoadPhase.waitingForConfirmation => 'Waiting for confirmation',
    ModelLoadPhase.waitingForNetwork => 'Waiting for network',
    ModelLoadPhase.retrying => 'Retrying download',
    ModelLoadPhase.ready => 'Ready',
    ModelLoadPhase.unknown => 'Loading',
  };

  /// Play AI pack parked on Wi-Fi / cellular confirmation (Android only).
  bool get isPlayWaiting =>
      this == ModelLoadPhase.waitingForWifi ||
      this == ModelLoadPhase.waitingForConfirmation;

  /// Apple Background Assets recovering from a stalled or offline transfer.
  bool get isBaRecovering =>
      this == ModelLoadPhase.waitingForNetwork ||
      this == ModelLoadPhase.retrying;

  /// Play parked fetch — not BA recovery. Kept so Android confirmation
  /// stays isolated from Apple `waiting_for_network` / `retrying`.
  bool get isWaiting => isPlayWaiting;
}

/// One progress event for a model start (iOS `on_status`; Android phases).
class ModelLoadStatus {
  const ModelLoadStatus({
    required this.modelName,
    required this.phase,
    this.progress,
    this.downloadedBytes,
    this.totalBytes,
    this.engineIndex,
    this.engineCount,
    this.source,
    this.contentId,
    this.fallbackReason,
    this.rawPhase,
  });

  final String modelName;
  final ModelLoadPhase phase;

  /// Apple asset events: `apple`, `hf`, or `cache` (iOS only).
  final String? source;
  final String? contentId;

  /// Why a provider fallback happened (`phase=fallback`).
  final String? fallbackReason;

  /// Native phase string before parsing (e.g. `acquiring`, `fallback`).
  final String? rawPhase;

  /// `0.0`–`1.0` when the phase can measure itself (download), else null.
  final double? progress;

  /// Byte counts while downloading, when the transfer reported a length.
  final int? downloadedBytes;
  final int? totalBytes;

  /// 1-based engine being worked on, when the phase is per-engine.
  final int? engineIndex;
  final int? engineCount;

  factory ModelLoadStatus.fromMap(Map<String, dynamic> map) {
    return ModelLoadStatus(
      modelName: (map['model_name'] ?? '').toString(),
      phase: ModelLoadPhase.parse(map['phase'] as String?),
      progress: (map['progress'] as num?)?.toDouble(),
      downloadedBytes: (map['downloaded_bytes'] as num?)?.toInt(),
      totalBytes: (map['total_bytes'] as num?)?.toInt(),
      engineIndex: (map['engine_index'] as num?)?.toInt(),
      engineCount: (map['engine_count'] as num?)?.toInt(),
      source: map['source'] as String?,
      contentId: map['content_id'] as String?,
      fallbackReason: map['reason'] as String?,
      rawPhase: map['phase'] as String?,
    );
  }

  /// Ready-to-display line, e.g. `Downloading 42%` or `Compiling 2/4`.
  String get description {
    final buffer = StringBuffer(phase.label);
    if (engineCount != null && engineCount! > 0 && engineIndex != null) {
      buffer.write(' $engineIndex/$engineCount');
    } else if (progress != null && phase != ModelLoadPhase.ready) {
      buffer.write(' ${(progress! * 100).clamp(0, 100).toStringAsFixed(0)}%');
    }
    return buffer.toString();
  }
}

/// A voice the app already knows.
///
/// Compute these with the `speaker-id` model, store them yourself, and
/// pass them back on every pipeline call. Several samples of one person
/// belong in ONE [EnrolledSpeaker]: they are averaged, and averaging five
/// utterances measured about thirty times better on EER than trusting a
/// single one.
///
/// The vectors must come from the same embedder the pipeline is running.
/// A vector from another model — or another revision of this one — is not
/// slightly worse, it is noise wearing a plausible cosine, and nothing in
/// the SDK can detect that. Re-enroll when you change the embedder.
class EnrolledSpeaker {
  const EnrolledSpeaker({required this.id, required this.vectors});

  /// Single-sample convenience.
  EnrolledSpeaker.single({required this.id, required List<double> vector})
    : vectors = [vector];

  /// Your own identifier, returned verbatim as [SpeakerTranscript.identity].
  /// A display name works.
  final String id;

  /// One or more embeddings of this person.
  final List<List<double>> vectors;

  Map<String, dynamic> toJson() => {'id': id, 'vectors': vectors};
}

/// One stretch of one speaker's speech.
class SpeakerSegment {
  const SpeakerSegment({
    required this.start,
    required this.end,
    required this.speaker,
    this.identity,
  });

  /// Seconds from the start of the recording.
  final double start;
  final double end;

  /// `SPEAKER_00`, `SPEAKER_01`, ... — carried on the segment so a
  /// flattened timeline stays self-describing.
  final String speaker;

  /// The [EnrolledSpeaker.id] this speaker turned out to be, or null when
  /// no enrolled voice claimed them. [speaker] stays a diarization label
  /// either way — the name is an extra fact about it, not a replacement.
  final String? identity;

  /// What to show a human: the name when there is one, else the label.
  String get displayName => identity ?? speaker;

  double get duration => end - start;

  /// The trailing number, for colour tables and the like. -1 if the label
  /// is not in the `SPEAKER_NN` form.
  int get index => int.tryParse(speaker.split('_').last) ?? -1;

  static SpeakerSegment _fromMap(
    Map<String, dynamic> map,
    String speaker, [
    String? identity,
  ]) => SpeakerSegment(
    start: (map['start'] as num).toDouble(),
    end: (map['end'] as num).toDouble(),
    speaker: speaker,
    identity: identity,
  );
}

/// Unified cross-platform API for TheStage on-device inference.
// -- nemotron-multispeaker ------------------------------------------------

/// Knobs of the `nemotron-multispeaker` pipeline (Nemotron-3-Diarization +
/// speaker-id + VAD + ASR). Every field is nullable: null keeps the SDK's
/// measured default, so an app only sends what it changes.
class NemotronMultiSpeakerSettings {
  const NemotronMultiSpeakerSettings({
    this.enrolled = const [],
    this.identityThreshold,
    this.minIdentitySpeech,
    this.language = 'auto',
    this.transcribe = true,
    this.threshold,
    this.minOn,
    this.minSandwich,
    this.maxInterruption,
    this.maxTurnSeconds,
    this.minTurnAsr,
    this.cutPad,
    this.embedHop,
    this.commitPause,
    this.maxUtterance,
    this.vadThreshold,
    this.feedSilence,
    this.maxSilenceFeed,
    this.lookaheadFrames,
    this.speakerMemorySeconds,
    this.neverResetSpeakers = false,
    this.rejoinThreshold,
    this.slotDriftThreshold,
    this.partials = false,
    this.partialInterval,
    this.partialAsr,
    this.partialAsrInterval,
    this.partialMinTurn,
    this.partialActiveWindow,
  });

  /// Voices the app already knows (same `speaker-id` embedder).
  final List<EnrolledSpeaker> enrolled;

  /// Cosine a speaker needs to take an enrolled id (SDK default 0.40).
  final double? identityThreshold;

  /// Clean speech a speaker needs before it may take an enrolled id or
  /// re-join a known speaker after a cache reset (default 2 s).
  final double? minIdentitySpeech;

  /// `auto` detects the language.
  final String language;
  final bool transcribe;

  /// Nemotron speaker probability above which a 10 ms frame is active.
  final double? threshold;

  /// Intervals shorter than this join a neighbour (default 0.25 s).
  final double? minOn;

  /// A short interval between two of the same other speaker is folded in.
  final double? minSandwich;

  /// A turn splits only when ANOTHER speaker talks longer than this
  /// (default 1.0 s). One ASR call per turn.
  final double? maxInterruption;

  /// ASR window; a longer turn is split at its widest gap (default 28 s).
  final double? maxTurnSeconds;

  /// Turns with less speech are reported but not transcribed (0.5 s).
  final double? minTurnAsr;
  final double? cutPad;
  final double? embedHop;

  // -- streaming --------------------------------------------------------

  /// VAD silence that closes an utterance and triggers a Nemotron step
  /// and its transcription (default 0.8 s).
  final double? commitPause;

  /// Longest utterance before a forced commit at its quietest point
  /// (default 27 s = one Nemotron step).
  final double? maxUtterance;

  /// Silero probability at/above which a frame is speech (0.5).
  final double? vadThreshold;

  /// Feed the pauses to Nemotron (default true — measured better).
  final bool? feedSilence;

  /// Only the last this-many seconds of a longer pause are fed (60 s).
  final double? maxSilenceFeed;

  /// Look-ahead frames (80 ms each) a step takes after its chunk (8).
  final int? lookaheadFrames;

  /// Continuous non-speech after which Nemotron's speaker cache is reset
  /// (default 600 s). Returning voices re-join by embedding.
  final double? speakerMemorySeconds;

  /// True = never reset the speaker cache on silence (overrides
  /// [speakerMemorySeconds]).
  final bool neverResetSpeakers;

  /// Cosine a new epoch's speaker needs to re-join a known one (0.45).
  final double? rejoinThreshold;

  /// Drift guard: an utterance embedding below this against its
  /// speaker's centroid does not update it (0.25).
  final double? slotDriftThreshold;

  // -- live previews (streaming only; off = on-pause results only) ------

  /// Emit `partial` events between pauses: who is speaking now and a live
  /// transcript of the current turn. The commit at the pause is unchanged
  /// and replaces them.
  final bool partials;

  /// Seconds between two diarization previews (SDK default 0.5).
  final double? partialInterval;

  /// Transcribe the current turn live (default true; false = who-speaks
  /// previews only).
  final bool? partialAsr;

  /// Seconds between two live transcriptions (default max(1 s,
  /// [partialInterval])).
  final double? partialAsrInterval;

  /// Speech the current turn needs before it is transcribed live (1.0 s).
  final double? partialMinTurn;

  /// A speaker active within this many seconds of the newest audio is
  /// "speaking now" (0.5 s). With several, the longer turn is transcribed.
  final double? partialActiveWindow;

  Map<String, dynamic> toInputs() => {
    'language': language,
    'transcribe': transcribe,
    if (enrolled.isNotEmpty) 'enrolled': [for (final e in enrolled) e.toJson()],
    if (identityThreshold != null) 'identity_threshold': identityThreshold,
    if (minIdentitySpeech != null) 'min_identity_speech': minIdentitySpeech,
    if (threshold != null) 'threshold': threshold,
    if (minOn != null) 'min_on': minOn,
    if (minSandwich != null) 'min_sandwich': minSandwich,
    if (maxInterruption != null) 'max_interruption': maxInterruption,
    if (maxTurnSeconds != null) 'max_turn_seconds': maxTurnSeconds,
    if (minTurnAsr != null) 'min_turn_asr': minTurnAsr,
    if (cutPad != null) 'cut_pad': cutPad,
    if (embedHop != null) 'embed_hop': embedHop,
    if (commitPause != null) 'commit_pause': commitPause,
    if (maxUtterance != null) 'max_utterance': maxUtterance,
    if (vadThreshold != null) 'vad_threshold': vadThreshold,
    if (feedSilence != null) 'feed_silence': feedSilence,
    if (maxSilenceFeed != null) 'max_silence_feed': maxSilenceFeed,
    if (lookaheadFrames != null) 'lookahead_frames': lookaheadFrames,
    // 0 = never (the SDK maps a non-positive value to "no reset").
    if (neverResetSpeakers)
      'speaker_memory_seconds': 0
    else if (speakerMemorySeconds != null)
      'speaker_memory_seconds': speakerMemorySeconds,
    if (rejoinThreshold != null) 'rejoin_threshold': rejoinThreshold,
    if (slotDriftThreshold != null) 'slot_drift_threshold': slotDriftThreshold,
    if (partials) 'partials': true,
    if (partialInterval != null) 'partial_interval': partialInterval,
    if (partialAsr != null) 'partial_asr': partialAsr,
    if (partialAsrInterval != null) 'partial_asr_interval': partialAsrInterval,
    if (partialMinTurn != null) 'partial_min_turn': partialMinTurn,
    if (partialActiveWindow != null)
      'partial_active_window': partialActiveWindow,
  };
}

/// One turn: a run of one speaker's speech, split only by another speaker
/// talking longer than `max_interruption`. One ASR call.
class SpeakerTurn {
  const SpeakerTurn({
    required this.speaker,
    required this.start,
    required this.end,
    required this.segments,
    required this.text,
    required this.transcribed,
    required this.audioSeconds,
    this.identity,
  });

  final String speaker;
  final String? identity;
  String get displayName => identity ?? speaker;
  final double start;
  final double end;
  final List<SpeakerSegment> segments;
  final String text;

  /// False for turns under `min_turn_asr` (reported, not transcribed).
  final bool transcribed;
  final double audioSeconds;

  int get index => int.tryParse(speaker.split('_').last) ?? -1;

  SpeakerTurn relabel(String speaker, String? identity) => SpeakerTurn(
    speaker: speaker,
    identity: identity,
    start: start,
    end: end,
    text: text,
    transcribed: transcribed,
    audioSeconds: audioSeconds,
    segments: [
      for (final s in segments)
        SpeakerSegment(
          start: s.start,
          end: s.end,
          speaker: speaker,
          identity: identity,
        ),
    ],
  );

  static SpeakerTurn fromMap(Map<String, dynamic> m) {
    final speaker = m['speaker'] as String? ?? '';
    final identity = m['identity'] as String?;
    return SpeakerTurn(
      speaker: speaker,
      identity: identity,
      start: (m['start'] as num?)?.toDouble() ?? 0,
      end: (m['end'] as num?)?.toDouble() ?? 0,
      text: m['text'] as String? ?? '',
      transcribed: m['transcribed'] as bool? ?? false,
      audioSeconds: (m['audio_seconds'] as num?)?.toDouble() ?? 0,
      segments: ((m['segments'] as List?) ?? const [])
          .map(
            (e) => SpeakerSegment._fromMap(
              Map<String, dynamic>.from(e as Map),
              speaker,
              identity,
            ),
          )
          .toList(),
    );
  }
}

/// One speaker's voice: its embedding and who it turned out to be.
class SpeakerVoice {
  const SpeakerVoice({
    required this.speaker,
    required this.embedding,
    required this.embeddingSeconds,
    required this.speechSeconds,
    required this.provisional,
    this.identity,
    this.identityScore,
  });

  final String speaker;
  final String? identity;
  String get displayName => identity ?? speaker;
  final double? identityScore;

  /// L2-normalised `speaker-id` embedding (same model as enrollment).
  final List<double> embedding;

  /// Clean speech the embedding was built from — its averaging weight.
  final double embeddingSeconds;
  final double speechSeconds;

  /// Streaming: the label may still change.
  final bool provisional;

  int get index => int.tryParse(speaker.split('_').last) ?? -1;

  static SpeakerVoice fromMap(Map<String, dynamic> m) => SpeakerVoice(
    speaker: m['speaker'] as String? ?? '',
    identity: m['identity'] as String?,
    identityScore: (m['identity_score'] as num?)?.toDouble(),
    embedding: ((m['embedding'] as List?) ?? const [])
        .map((e) => (e as num).toDouble())
        .toList(),
    embeddingSeconds: (m['embedding_seconds'] as num?)?.toDouble() ?? 0,
    speechSeconds: (m['speech_seconds'] as num?)?.toDouble() ?? 0,
    provisional: m['provisional'] as bool? ?? false,
  );
}

/// Offline `nemotron-multispeaker` result: turns in time order, one voice
/// per speaker, and per-stage diagnostics.
class NemotronMultiSpeakerResult {
  const NemotronMultiSpeakerResult({
    required this.turns,
    required this.voices,
    required this.profile,
  });

  final List<SpeakerTurn> turns;
  final List<SpeakerVoice> voices;
  final Map<String, double> profile;

  List<SpeakerSegment> get timeline {
    final all = [for (final t in turns) ...t.segments];
    all.sort((a, b) => a.start.compareTo(b.start));
    return all;
  }
}

/// One event of a live `nemotron-multispeaker` stream.
///
/// `kind`: `utterance` (turns + voices of one committed utterance),
/// `identity_update` (voices whose label or identity changed; [merges] maps
/// old label -> surviving label), `reset` (new speaker-cache epoch),
/// `final` (every speaker of the stream + profile), `cancelled`, and with
/// [NemotronMultiSpeakerSettings.partials] `partial`: tentative [turns] /
/// [segments] of the utterance still open, [activeSpeaker] = who speaks
/// now. A `partial` replaces the previous one; the next `utterance`
/// replaces every partial of its window.
class NemotronStreamEvent {
  const NemotronStreamEvent({
    required this.kind,
    required this.turns,
    required this.voices,
    required this.merges,
    required this.profile,
    this.segments = const [],
    this.reason,
    this.activeSpeaker,
  });

  final String kind;
  final List<SpeakerTurn> turns;
  final List<SpeakerVoice> voices;
  final Map<String, String> merges;
  final Map<String, double> profile;

  /// `reset` only: why the cache was reset.
  final String? reason;

  /// Speaker intervals of this event (`partial`, `utterance`).
  final List<SpeakerSegment> segments;

  /// `partial` only: the speaker speaking now (null when nobody is).
  final String? activeSpeaker;

  bool get isPartial => kind == 'partial';
  bool get isFinal => kind == 'final' || kind == 'cancelled';

  static NemotronStreamEvent fromChunk(Map<String, dynamic> c) {
    final kind = c['kind'] as String? ?? '';
    final delta = c['delta'] as String?;
    final merges = <String, String>{};
    if (kind == 'identity_update' && delta != null && delta.isNotEmpty) {
      for (final pair in delta.split(',')) {
        final parts = pair.split('->');
        if (parts.length == 2) merges[parts[0]] = parts[1];
      }
    }
    List<Map<String, dynamic>> maps(Object? v) => ((v as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    return NemotronStreamEvent(
      kind: kind,
      turns: maps(c['turns']).map(SpeakerTurn.fromMap).toList(),
      voices: maps(c['voices']).map(SpeakerVoice.fromMap).toList(),
      merges: merges,
      reason: kind == 'reset' ? delta : null,
      activeSpeaker: kind == 'partial' ? delta : null,
      segments: maps(c['segments'])
          .map(
            (m) => SpeakerSegment._fromMap(
              m,
              m['speaker'] as String? ?? '',
              m['identity'] as String?,
            ),
          )
          .toList(),
      profile: Map<String, dynamic>.from(
        (c['stage_profile'] as Map?) ?? {},
      ).map((k, v) => MapEntry(k, (v as num).toDouble())),
    );
  }
}

/// A change of the process's NPU session ([QlipSdk.npuSessionEvents]).
/// Android only (AndroidSDK 0.7.2+).
class NpuSessionEvent {
  const NpuSessionEvent({
    required this.kind,
    required this.generation,
    required this.recoverable,
    required this.message,
  });

  /// `lost`, or `recovered` (a new session opened after a loss).
  final String kind;

  /// Sessions lost so far in this process.
  final int generation;

  /// After a loss: a new session can open at the next call. False when
  /// losses keep coming (more than 3 a minute) or no session is left for
  /// the process; the NPU models then work again only after an app restart.
  final bool recoverable;

  final String message;

  @override
  String toString() =>
      'NpuSessionEvent($kind, generation: $generation, '
      'recoverable: $recoverable)';
}

abstract final class QlipSdk {
  static const MethodChannel _channel = MethodChannel('qlip_sdk');
  static const EventChannel _progressChannel = EventChannel(
    'qlip_sdk/progress',
  );
  static const EventChannel _inferStreamChannel = EventChannel(
    'qlip_sdk/tts_stream',
  );
  static const EventChannel _npuSessionChannel = EventChannel(
    'qlip_sdk/npu_session',
  );

  /// NPU session losses, and the new session after each. The SDK retries
  /// the hit call once on a new session by itself; this is for logs.
  /// Android only (empty elsewhere).
  static Stream<NpuSessionEvent> get npuSessionEvents {
    if (!_isAndroid) {
      return const Stream<NpuSessionEvent>.empty();
    }
    return _npuSessionChannel.receiveBroadcastStream().map((e) {
      final m = e as Map<Object?, Object?>;
      return NpuSessionEvent(
        kind: (m['kind'] as String?) ?? 'lost',
        generation: (m['generation'] as num?)?.toInt() ?? 0,
        recoverable: m['recoverable'] != false,
        message: (m['message'] as String?) ?? '',
      );
    });
  }

  /// The NPU session as the runtime reports it (`generation`, `open`,
  /// `recoverable`, `buffers`, `dsp_maps`, `dsp_maps_max`, `dsp_evictions`,
  /// `mapped_bytes`). Null on iOS or without the NPU runtime.
  static Future<Map<String, dynamic>?> npuSessionState() async {
    if (!_isAndroid) {
      return null;
    }
    try {
      final r = await _channel.invokeMethod<Map<Object?, Object?>>(
        'npuSessionState',
      );
      return r?.map((k, v) => MapEntry(k.toString(), v));
    } on MissingPluginException {
      return null;
    }
  }

  /// A text report for a support chat: [appHeader], the device and chip,
  /// the loaded models, the SDK's last events and its recent log lines.
  /// Inputs appear as shapes only, never text. iOS and Android.
  static Future<String> debugReport({String? appHeader}) async {
    final result = await _channel.invokeMethod<String>('debugReport', {
      'app_header': appHeader,
      'skip_compute_plans': false,
    });
    return result ?? '';
  }

  /// Engine delivery preference.
  ///
  /// - `apple-first` (default): on iOS 26+ / macOS 26+ try Apple-Hosted
  ///   Background Assets, then fall back to HuggingFace.
  /// - `hf`: always use HuggingFace (skip Apple packs).
  static String engineSource = 'apple-first';

  static StreamController<Map<String, dynamic>>? _inferEvents;
  static int _nextStreamOrdinal = 0;

  static void _ensureInferChannel() {
    if (_inferEvents != null) {
      return;
    }
    _inferEvents = StreamController<Map<String, dynamic>>.broadcast();
    _inferStreamChannel.receiveBroadcastStream().listen((event) {
      final map = event as Map<Object?, Object?>;
      _inferEvents!.add(
        map.map((key, value) => MapEntry(key.toString(), value)),
      );
    }, onError: (e) => _inferEvents!.addError(e));
  }

  /// Model download/preparation progress. Each event is a map:
  ///
  /// Apple (`on_status` + fraction ticks + Background Assets states):
  ///  - `{model_name, progress}` — fraction-only, no `phase`;
  ///  - `{model_name, progress, downloaded_bytes, total_bytes}` — BA / HF
  ///    fetch ticks (no `phase` when `totalUnitCount` is known);
  ///  - `{model_name, phase, progress?, downloaded_bytes?, total_bytes?,
  ///    engine_index?, engine_count?}`;
  ///  - BA recovery: `phase` `waiting_for_network`, `retrying`, or
  ///    `downloading` (resume after a wait).
  /// Apple never sends `status` or Play waiting phases.
  ///
  /// Android additionally:
  ///  - parked AI-pack events with `status` / `phase` `waiting_for_wifi`
  ///    or `waiting_for_confirmation`;
  ///  - `downloaded_bytes` / `total_bytes` while fetching (often with
  ///    `phase` `downloading`).
  ///
  /// Prefer [onLoadStatus] for a typed view.
  static Stream<Map<String, dynamic>>? _progressStream;

  static Stream<Map<String, dynamic>> get onProgress {
    // ONE platform subscription, shared. `receiveBroadcastStream()` opens a
    // new sink per call and the native side keeps a single event sink — a
    // second subscriber silently displaces the first. Caching a broadcast
    // stream lets [onProgress] and [onLoadStatus] coexist.
    return _progressStream ??= _progressChannel.receiveBroadcastStream().map((
      event,
    ) {
      final map = event as Map<Object?, Object?>;
      return map.map((key, value) => MapEntry(key.toString(), value));
    }).asBroadcastStream();
  }

  /// Typed view of [onProgress]: phase, per-engine counters (Apple + Android),
  /// and byte counts when the SDK reports them.
  ///
  /// Events without a `phase` (Apple fraction-only / BA byte ticks) are
  /// skipped rather than reported as `unknown`. Use [onProgress] for those.
  /// Filter by [ModelLoadStatus.modelName] when several models load at once.
  static Stream<ModelLoadStatus> get onLoadStatus {
    return onProgress
        .where((map) => map['phase'] != null)
        .map(ModelLoadStatus.fromMap);
  }

  /// Device + SDK diagnostics. Full detail on Android; minimal on iOS.
  static Future<Map<String, dynamic>> getDiagnostics() async {
    if (!_isAndroid) {
      return <String, dynamic>{'platform': 'ios'};
    }
    final raw = await _channel.invokeMethod('getDiagnostics');
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v));
    }
    return <String, dynamic>{};
  }

  static Future<void> setThermalPolicy(ThermalPolicy policy) async {
    if (!_isAndroid) {
      return;
    }
    await _channel.invokeMethod('setThermalPolicy', {
      'policy': _thermalPolicyName(policy),
    });
  }

  /// Initialize the SDK with exactly one credential:
  ///
  /// * [clientId] — device-key mode (iOS). The app ships only its public
  ///   client id; every call to TheStage is signed by this install's
  ///   hardware key. Throws [DeviceNotRegisteredException] when this
  ///   install has no confirmed key: run [deviceRegistration], have the
  ///   backend confirm the key, then call this again.
  /// * [apiToken] — the static API token.
  ///
  /// `client_id` is only sent when set, so the Android side keeps
  /// receiving the same arguments as before.
  static Future<void> initialize({String? apiToken, String? clientId}) async {
    try {
      await _channel.invokeMethod('initialize', {
        'api_token': apiToken,
        if (clientId != null) 'client_id': clientId,
      });
    } on PlatformException catch (e) {
      if (e.code == 'DEVICE_NOT_REGISTERED') {
        throw DeviceNotRegisteredException(
          message: e.message ?? 'Device not registered',
        );
      }
      rethrow;
    }
  }

  /// Register a new hardware device key for [clientId] with TheStage.
  /// Send [DeviceRegistration.deviceId] and [DeviceRegistration.keyId] to
  /// the backend, which confirms them with its server-only TheStage token;
  /// then call [initialize] again. Each call creates a new key, which
  /// replaces the previous one once TheStage accepts it.
  ///
  /// Throws [DeviceNotSupportedException] on a device that cannot create
  /// an attested hardware key (the iOS Simulator, macOS) and
  /// [DeviceRegistrationRejectedException] when TheStage refuses the
  /// registration.
  ///
  /// [development] (Android only): `true` registers a development key,
  /// for builds signed with one of the client's development certificates;
  /// `false` a production key, for the certificate Play signs with. `null`
  /// lets the SDK decide (development for debuggable builds). Ignored on
  /// iOS.
  static Future<DeviceRegistration> deviceRegistration({
    required String clientId,
    bool? development,
  }) async {
    try {
      final raw = await _channel.invokeMethod<Map>('deviceRegistration', {
        'client_id': clientId,
        if (_isAndroid && development != null) 'development': development,
      });
      return DeviceRegistration._fromMap(raw!);
    } on PlatformException catch (e) {
      if (e.code == 'DEVICE_NOT_SUPPORTED') {
        throw DeviceNotSupportedException(
          message: e.message ?? 'Device not supported',
        );
      }
      if (e.code == 'DEVICE_REGISTRATION_REJECTED') {
        throw DeviceRegistrationRejectedException(
          message: e.message ?? 'Device registration refused',
        );
      }
      rethrow;
    }
  }

  /// Android (SDK 0.3+): the update for one staged model, or null when it
  /// is current, not installed, or has no determinable target. Local and
  /// cheap — no network. Always null on iOS.
  static Future<ModelUpdate?> updateAvailable({
    required String modelType,
  }) async {
    if (!_isAndroid) {
      return null;
    }
    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>(
        'updateAvailable',
        {'model_type': modelType},
      );
      return result == null ? null : ModelUpdate.fromMap(_asMap(result));
    } on PlatformException catch (e) {
      _rethrowTyped(e);
    }
  }

  /// Android (SDK 0.3+): download + extract [repoId] without loading it.
  /// [replaceExisting] true takes an update [updateAvailable] reported; the
  /// new bundle is verified before the old one is cleared. Progress arrives
  /// on [onProgress] with `repo_id` as `model_name`. Also takes `aipack://`
  /// sources (pass the model's start [config] with its pack keys).
  static Future<String> prefetchModel({
    required String modelType,
    required String repoId,
    Map<String, dynamic>? config,
    bool replaceExisting = false,
  }) async {
    if (!_isAndroid) {
      return '';
    }
    try {
      final res = await _channel.invokeMethod<String>('prefetchModel', {
        'model_type': modelType,
        'repo_id': repoId,
        'revision': '',
        'replace_existing': replaceExisting,
        if (config != null) 'config': config,
      });
      return res ?? '';
    } on PlatformException catch (e) {
      _rethrowTyped(e);
    }
  }

  /// Check whether a model bundle is available for THIS device
  /// BEFORE loading it — no [initialize], no token, no download
  /// (HEAD-only for HF repos, a file stat for local paths).
  ///
  /// Android only; returns [ModelAvailability.none] on other platforms.
  /// Leave [revision] empty: AndroidSDK 0.3+ resolves its own pin.
  static Future<ModelAvailabilityResult> checkModelAvailability({
    required String enginesPath,
    String revision = '',
  }) async {
    if (!_isAndroid) {
      return const ModelAvailabilityResult(
        availability: ModelAvailability.none,
        reason: 'platform_unsupported',
        variant: 'non_android',
      );
    }
    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>(
        'checkModelAvailability',
        {'engines_path': enginesPath, 'revision': revision},
      );
      return ModelAvailabilityResult.fromMap(_asMap(result));
    } on PlatformException catch (e) {
      _rethrowTyped(e);
    }
  }

  static Future<void> applyCpuBoost({
    required String modelName,
    required bool enable,
  }) async {
    if (!_isAndroid) {
      return;
    }
    await _channel.invokeMethod('applyCpuBoost', {
      'model_name': modelName,
      'enable': enable,
    });
  }

  /// Android Genie LLM HTP perf policy on a live NeuTTS model (no reload).
  static Future<bool> setLlmPerfProfile({
    required String modelName,
    String? profile,
  }) async {
    if (!_isAndroid) {
      return false;
    }
    final ok = await _channel.invokeMethod<bool>('setLlmPerfProfile', {
      'model_name': modelName,
      'profile': profile,
    });
    return ok ?? false;
  }

  static Future<Map<String, dynamic>> startModel({
    required String modelType,
    required String modelName,
    required String enginesPath,
    String device = 'gpu',
    String revision = 'main',
    Map<String, String>? devices,
    Map<String, dynamic>? config,
  }) async {
    await _removeIfStaleRevision(modelName, revision);
    try {
      final effectiveConfig = <String, dynamic>{
        ...?config,
        'engine_source': engineSource,
      };
      final result = await _channel
          .invokeMethod<Map<Object?, Object?>>('startModel', {
            'model_type': modelType,
            'model_name': modelName,
            'engines_path': enginesPath,
            'device': device,
            'revision': revision,
            if (devices != null) 'devices': devices,
            'config': effectiveConfig,
          });
      return _asMap(result);
    } on PlatformException catch (e) {
      _rethrowTyped(e);
    }
  }

  // -- stale revision cleanup ------------------------------------------

  static final Logger _log = Logger('QlipSdk');

  /// Model names already checked this run.
  static final Set<String> _revisionChecked = <String>{};

  static final RegExp _commit = RegExp(r'^[0-9a-fA-F]{40}$');

  /// True when [installed] is a known commit that differs from [pinned].
  /// Branch names ("main", "android") are never compared — they resolve on
  /// the SDK side.
  static bool isStaleRevision({
    required String? installed,
    required String pinned,
  }) {
    if (installed == null || !_commit.hasMatch(installed)) {
      return false;
    }
    if (!_commit.hasMatch(pinned)) {
      return false;
    }
    return installed.toLowerCase() != pinned.toLowerCase();
  }

  /// iOS keeps an installed model until it is removed, so a build that pins
  /// a new revision would keep running the old copy. Every [startModel]
  /// passes through here first: an installed copy of a different commit is
  /// removed so the start fetches the pinned one. Checked once per model
  /// name per run; never throws — a failed check just starts what is there.
  static Future<void> _removeIfStaleRevision(
    String modelName,
    String revision,
  ) async {
    if (_isAndroid || !_revisionChecked.add(modelName)) {
      return;
    }
    try {
      final info = await getModelInfo(modelName);
      if (info == null) {
        return;
      }
      final installed = info['revision']?.toString();
      // A copy left half-downloaded by an earlier run reports an error on
      // start until it is removed (AppleSDK APPLE_HOSTED_ASSETS.md), so it is
      // cleared too. This check runs before the first start of the run, so
      // no download of ours is in flight.
      final incomplete = info['complete'] == false;
      // One line per model per run: proves on device that the SDK records
      // the installed revision (a null revision is never removed here).
      _log.info(
        '[MODEL_UPDATE] $modelName installed=${installed ?? 'unknown'} '
        'pinned=$revision source=${info['source']} '
        'complete=${info['complete']}',
      );
      if (!incomplete &&
          !isStaleRevision(installed: installed, pinned: revision)) {
        return;
      }
      final result = await removeModel(modelName: modelName);
      _log.info(
        '[MODEL_UPDATE] $modelName: removed revision $installed '
        '${incomplete ? '(incomplete) ' : ''}'
        '(pinned $revision) removed=${result['removed']} '
        'sharedKept=${result['retainedSharedFiles']}',
      );
    } catch (e) {
      _log.warning('[MODEL_UPDATE] $modelName: revision check failed — $e');
    }
  }

  /// Tests only: forget which model names were checked.
  @visibleForTesting
  static void resetRevisionChecksForTest() => _revisionChecked.clear();

  /// iOS: the installed copy behind [modelName] (repository, revision,
  /// path, complete…), or null when nothing is installed under that name.
  /// No network, works before initialization.
  static Future<Map<String, dynamic>?> getModelInfo(String modelName) async {
    if (_isAndroid) {
      return null;
    }
    return _channel.invokeMapMethod<String, dynamic>('getModelInfo', {
      'model_name': modelName,
    });
  }

  /// iOS: delete [modelName]'s installed files so the next start fetches the
  /// pinned revision. Stop the model first. Shared files are kept.
  static Future<Map<String, dynamic>> removeModel({
    required String modelName,
  }) async {
    if (_isAndroid) {
      return <String, dynamic>{};
    }
    final result = await _channel.invokeMethod<Map<Object?, Object?>>(
      'removeModel',
      {'model_name': modelName},
    );
    return _asMap(result);
  }

  /// Android: delete the staged bundle of [modelType] (one [repository] when
  /// several repos publish that type). Returns the bytes freed. Refused while
  /// the model is loaded. No-op on iOS (use [removeModel]).
  static Future<int> removeAndroidModel({
    required String modelType,
    String? repository,
  }) async {
    if (!_isAndroid) {
      return 0;
    }
    final freed = await _channel.invokeMethod<int>('removeModel', {
      'model_type': modelType,
      if (repository != null) 'repository': repository,
    });
    return freed ?? 0;
  }

  static Future<Map<String, dynamic>> stopModel({
    required String modelName,
  }) async {
    final result = await _channel.invokeMethod<Map<Object?, Object?>>(
      'stopModel',
      {'model_name': modelName},
    );
    return _asMap(result);
  }

  static Future<List<Map<String, dynamic>>> listModelComponents({
    required String modelName,
  }) async {
    if (_isAndroid) {
      return [];
    }
    final result = await _channel.invokeMethod<List<Object?>>(
      'listModelComponents',
      {'model_name': modelName},
    );
    if (result == null) {
      return [];
    }
    return result.map((item) => _asMap(item as Map<Object?, Object?>)).toList();
  }

  /// iOS: native component load. Android: maps to [prepareModel].
  static Future<List<Map<String, dynamic>>> loadModelComponents({
    required String modelName,
    required List<String> componentIds,
  }) async {
    if (_isAndroid) {
      for (final id in componentIds) {
        await prepareModel('$modelName.$id');
      }
      return [];
    }
    final result = await _channel.invokeMethod<List<Object?>>(
      'loadModelComponents',
      {'model_name': modelName, 'component_ids': componentIds},
    );
    if (result == null) {
      return [];
    }
    return result.map((item) => _asMap(item as Map<Object?, Object?>)).toList();
  }

  /// iOS: native component unload. Android: no-op (racing groups handle eviction).
  static Future<List<Map<String, dynamic>>> unloadModelComponents({
    required String modelName,
    required List<String> componentIds,
  }) async {
    if (_isAndroid) {
      return [];
    }
    final result = await _channel.invokeMethod<List<Object?>>(
      'unloadModelComponents',
      {'model_name': modelName, 'component_ids': componentIds},
    );
    if (result == null) {
      return [];
    }
    return result.map((item) => _asMap(item as Map<Object?, Object?>)).toList();
  }

  /// Android-only racing group. No-op on iOS.
  static Future<void> defineRacingGroup(
    String groupName,
    List<String> modelNames,
  ) async {
    if (!_isAndroid) {
      return;
    }
    await _channel.invokeMethod('defineRacingGroup', {
      'group_name': groupName,
      'model_names': modelNames,
      'exclusive': true,
    });
  }

  /// Android: ensure model/component ready. iOS: maps to [loadModelComponents].
  static Future<void> prepareModel(String spec) async {
    if (_isAndroid) {
      try {
        await _channel.invokeMethod('prepareModel', {'model_name': spec});
      } on PlatformException catch (e) {
        _rethrowTyped(e);
      }
      return;
    }
    final dot = spec.indexOf('.');
    if (dot < 0) {
      await loadModelComponents(modelName: spec, componentIds: const []);
      return;
    }
    final modelName = spec.substring(0, dot);
    final componentId = spec.substring(dot + 1);
    await loadModelComponents(
      modelName: modelName,
      componentIds: [componentId],
    );
  }

  static Future<List<Map<String, dynamic>>> infer({
    required String modelName,
    required Map<String, dynamic> inputJson,
  }) async {
    try {
      final result = await _channel.invokeMethod<List<Object?>>('infer', {
        'model_name': modelName,
        'input_json': inputJson,
      });
      if (result == null) {
        return [];
      }
      return result
          .map((item) => _asMap(item as Map<Object?, Object?>))
          .toList();
    } on PlatformException catch (e) {
      _rethrowTyped(e);
    }
  }

  /// [onStarted] runs once the native session exists. The body only starts
  /// when the stream is listened to, so input-consuming streams (whisper)
  /// must wait for it before [appendInferStream].
  static Stream<Map<String, dynamic>> inferStream({
    required String modelName,
    required Map<String, dynamic> inputJson,
    String? streamId,
    void Function()? onStarted,
  }) async* {
    _ensureInferChannel();
    final activeStreamId = streamId ?? _makeStreamId(modelName);
    await _channel.invokeMethod('startInferStream', {
      'model_name': modelName,
      'input_json': inputJson,
      'stream_id': activeStreamId,
    });
    onStarted?.call();
    await for (final chunk in _inferEvents!.stream) {
      if (chunk['stream_id'] != activeStreamId) {
        continue;
      }
      yield chunk;
      if (chunk['is_final'] == true) {
        return;
      }
    }
  }

  /// Abandon a stream. Pass [modelName] for SDK-managed streams (whisper,
  /// VLM) so the SDK session is torn down too — without it iOS only cancels
  /// TTS generation (AppleSDK eaaa928).
  static Future<void> cancelInferStream({
    required String streamId,
    String? modelName,
  }) async {
    try {
      await _channel.invokeMethod('cancelInferStream', {
        'stream_id': streamId,
        if (modelName != null) 'model_name': modelName,
      });
    } catch (_) {}
  }

  /// Push input into a live input-consuming stream opened with [inferStream]
  /// (whisper: `inputJson = {'audio': <typed audio>}`). Completes once the
  /// SDK has processed it — await it to pace capture against inference.
  /// AppleSDK eaaa928 and AndroidSDK 059e078. Android needs `vad_model_name`
  /// in the [inferStream] payload or it refuses the stream.
  static Future<void> appendInferStream({
    required String modelName,
    required String streamId,
    required Map<String, dynamic> inputJson,
  }) async {
    try {
      await _channel.invokeMethod('appendInferStream', {
        'model_name': modelName,
        'stream_id': streamId,
        'input_json': inputJson,
      });
    } on PlatformException catch (e) {
      _rethrowTyped(e);
    }
  }

  /// End of input for a live stream: the SDK flushes what is still open and
  /// [inferStream] emits its final chunk.
  static Future<void> finishInferStream({
    required String modelName,
    required String streamId,
  }) async {
    try {
      await _channel.invokeMethod('finishInferStream', {
        'model_name': modelName,
        'stream_id': streamId,
        'input_json': <String, dynamic>{},
      });
    } on PlatformException catch (e) {
      _rethrowTyped(e);
    }
  }

  static String _makeStreamId(String modelName) {
    _nextStreamOrdinal++;
    return '${modelName}_${DateTime.now().microsecondsSinceEpoch}_'
        '$_nextStreamOrdinal';
  }

  static Map<String, dynamic> _asMap(Map<Object?, Object?>? value) {
    if (value == null) {
      return <String, dynamic>{};
    }
    return value.map((key, item) => MapEntry(key.toString(), item));
  }

  // -- nemotron-multispeaker -------------------------------------------

  /// Wire the `nemotron-multispeaker` pipeline over models that are
  /// ALREADY started: a `nemotron-diarization` model, a `speaker-id`
  /// embedder, and optionally `silero-vad` (needed for streaming) and an
  /// ASR (`whisper`).
  static Future<Map<String, dynamic>> startNemotronMultiSpeaker({
    required String modelName,
    required String diarizationModel,
    required String embeddingModel,
    String? vadModel,
    String? asrModel,
  }) {
    return startModel(
      modelType: 'nemotron-multispeaker',
      modelName: modelName,
      enginesPath: '',
      config: {
        'diarization': diarizationModel,
        'embedding': embeddingModel,
        if (vadModel != null) 'vad': vadModel,
        if (asrModel != null) 'asr': asrModel,
      },
    );
  }

  /// Offline: who said what, turn by turn, plus one voice per speaker.
  static Future<NemotronMultiSpeakerResult> nemotronMultiSpeakerRun({
    required String modelName,
    required Float32List audio,
    NemotronMultiSpeakerSettings settings =
        const NemotronMultiSpeakerSettings(),
  }) async {
    final rows = await infer(
      modelName: modelName,
      inputJson: {
        'audio': {
          'data': audio,
          'shape': [audio.length],
          'dtype': 'float32',
        },
        ...settings.toInputs(),
      },
    );
    final turns = <SpeakerTurn>[];
    final voices = <SpeakerVoice>[];
    var profile = <String, double>{};
    for (final row in rows) {
      if (row['turn'] is Map) {
        turns.add(
          SpeakerTurn.fromMap(Map<String, dynamic>.from(row['turn'] as Map)),
        );
      } else if (row['speaker'] is Map) {
        voices.add(
          SpeakerVoice.fromMap(
            Map<String, dynamic>.from(row['speaker'] as Map),
          ),
        );
      } else if (row['profile'] is Map) {
        profile = Map<String, dynamic>.from(
          row['profile'] as Map,
        ).map((k, v) => MapEntry(k, (v as num).toDouble()));
      }
    }
    return NemotronMultiSpeakerResult(
      turns: turns,
      voices: voices,
      profile: profile,
    );
  }

  /// Live: open a stream. Completes once the native session exists, so
  /// [nemotronMultiSpeakerAppend] may be called right away. Close with
  /// [finishInferStream] (emits `final`, then the stream ends).
  static Future<Stream<NemotronStreamEvent>> nemotronMultiSpeakerOpen({
    required String modelName,
    required String streamId,
    NemotronMultiSpeakerSettings settings =
        const NemotronMultiSpeakerSettings(),
  }) async {
    _ensureInferChannel();
    late final StreamSubscription<Map<String, dynamic>> sub;
    var endedByStream = false;
    // When the caller stops listening, close the channel subscription AND
    // the native session. Detaching the Dart listener alone leaves the
    // session (buffered audio, speaker registry, Nemotron's speaker cache)
    // alive in the SDK until the model stops or the stream id is reused.
    // `model_name` is required for the native cancel; without it only the
    // plugin's forwarding task ends. A stream that already sent `is_final`
    // needs no cancel.
    final out = StreamController<NemotronStreamEvent>(
      onCancel: () async {
        await sub.cancel();
        if (!endedByStream) {
          await cancelInferStream(streamId: streamId, modelName: modelName);
        }
      },
    );
    // Subscribe before starting: the broadcast channel drops events that
    // arrive while nobody listens.
    sub = _inferEvents!.stream.where((c) => c['stream_id'] == streamId).listen((
      chunk,
    ) {
      final event = NemotronStreamEvent.fromChunk(chunk);
      out.add(event);
      if (chunk['is_final'] == true) {
        endedByStream = true;
        sub.cancel();
        out.close();
      }
    }, onError: out.addError);
    try {
      await _channel.invokeMethod('startInferStream', {
        'model_name': modelName,
        'input_json': settings.toInputs(),
        'stream_id': streamId,
      });
    } catch (e) {
      await sub.cancel();
      await out.close();
      rethrow;
    }
    return out.stream;
  }

  /// Append 16 kHz mono audio to a live stream; completes once processed
  /// (including any Nemotron step / ASR it triggered).
  static Future<void> nemotronMultiSpeakerAppend({
    required String modelName,
    required String streamId,
    required Float32List audio,
  }) {
    return appendInferStream(
      modelName: modelName,
      streamId: streamId,
      inputJson: {
        'audio': {
          'data': audio,
          'shape': [audio.length],
          'dtype': 'float32',
        },
      },
    );
  }

  /// Start a new speaker-cache epoch now (returning voices re-join).
  static Future<void> nemotronMultiSpeakerResetSpeakers({
    required String modelName,
    required String streamId,
  }) {
    return appendInferStream(
      modelName: modelName,
      streamId: streamId,
      inputJson: {'reset_speakers': true},
    );
  }

  /// Fresh stream id for [nemotronMultiSpeakerOpen].
  static String newStreamId(String modelName) => _makeStreamId(modelName);
}
