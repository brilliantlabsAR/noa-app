import 'package:logging/logging.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/features/ai_models/models/model_configs.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/services/model_prefetch_revision.dart';

final _log = Logger('ModelPrefetchCheckpoint');

/// Per-model disk cache flags after silent prefetch (VAS-only).
///
/// Connect-time [ensureReady] still runs for session activation; flags only
/// prevent re-downloading artifacts that prefetch already cached.
class ModelPrefetchCheckpoint {
  ModelPrefetchCheckpoint({UserPrefs? userPrefs})
    : _prefs = userPrefs ?? UserPrefs();

  final UserPrefs _prefs;

  /// In-memory: vision models skipped for this process (phone mode / hard fail).
  /// Does NOT set disk cache — Halo reconnect can still download later.
  static final Set<ModelId> _sessionSkippedVision = <ModelId>{};

  /// Consecutive hard load failures per vision model (process lifetime).
  static final Map<ModelId, int> _visionFailureCounts = <ModelId, int>{};

  static const int kVisionLoadFailureSkipThreshold = 3;

  static const Set<ModelId> kVisionPrefetchModelIds = {
    ModelId.vlm,
    ModelId.imageEmbedding,
    ModelId.textEmbedding,
  };

  static const _diskKeys = {
    ModelId.vad: StorageKeys.modelPrefetchVadDisk,
    ModelId.wakeWord: StorageKeys.modelPrefetchWakeWordDisk,
    ModelId.smartTurn: StorageKeys.modelPrefetchSmartTurnDisk,
    ModelId.whisper: StorageKeys.modelPrefetchWhisperDisk,
    ModelId.speakerId: StorageKeys.modelPrefetchSpeakerIdDisk,
    ModelId.tts: StorageKeys.modelPrefetchTtsDisk,
    ModelId.vlm: StorageKeys.modelPrefetchVlmDisk,
    ModelId.imageEmbedding: StorageKeys.modelPrefetchClipDisk,
    ModelId.textEmbedding: StorageKeys.modelPrefetchGemmaDisk,
    ModelId.nemotronDiarization: StorageKeys.modelPrefetchNemotronDisk,
    ModelId.glinerel: StorageKeys.modelPrefetchGlinerelDisk,
  };

  String get _storedRevision =>
      _prefs.prefs.getString(StorageKeys.modelPrefetchRevisionStamp) ?? '';

  bool get revisionMatches =>
      _storedRevision == currentModelPrefetchRevisionStamp();

  String? _diskKeyFor(ModelId id) => _diskKeys[id];

  /// The HF revision a model's disk flag was set for.
  static String _revisionKey(String diskKey) => '${diskKey}_revision';

  static String _pinnedRevision(ModelId id) =>
      modelConfigs[id]?.revision ?? 'main';

  bool isModelDiskCached(ModelId id) {
    if (!revisionMatches) {
      return false;
    }
    final key = _diskKeyFor(id);
    if (key == null) {
      return false;
    }
    return diskFlagValid(
      flag: _prefs.prefs.getBool(key) ?? false,
      cachedFor: _prefs.prefs.getString(_revisionKey(key)),
      pinned: _pinnedRevision(id),
    );
  }

  /// A pin bump for one model resets only that model's row. Flags written
  /// before per-model revisions existed carry none and stay valid.
  static bool diskFlagValid({
    required bool flag,
    required String? cachedFor,
    required String pinned,
  }) {
    if (!flag) {
      return false;
    }
    return cachedFor == null || cachedFor == pinned;
  }

  Future<void> _setDiskCached(ModelId id, String key) async {
    await _prefs.prefs.setBool(key, true);
    await _prefs.prefs.setString(_revisionKey(key), _pinnedRevision(id));
    await _prefs.prefs.setString(_installedKey(key), _installedStamp(id));
  }

  /// The model name and pin a model's files were downloaded as. Kept when
  /// [clearDiskFlags] runs: the shared stamp also changes for a language or
  /// vision-model switch, which leaves Whisper's files on the phone as they
  /// were.
  static String _installedKey(String diskKey) => '${diskKey}_installed';

  static String _installedStamp(ModelId id) =>
      '${modelConfigs[id]?.modelName ?? ''}@${_pinnedRevision(id)}';

  /// Whether this model's current files are already on the phone, so
  /// starting it downloads nothing. Wider than [isModelDiskCached]: it
  /// survives a shared-stamp reset as long as this model's own name and pin
  /// are unchanged. Used by the free-storage check, which must never turn
  /// down a model that needs no download.
  bool isModelOnPhone(ModelId id) {
    if (isModelDiskCached(id)) {
      return true;
    }
    final key = _diskKeyFor(id);
    if (key == null) {
      return false;
    }
    return _prefs.prefs.getString(_installedKey(key)) == _installedStamp(id);
  }

  /// Whether this vision model is session-skipped (gate may pass without disk).
  bool isVisionSessionSkipped(ModelId id) {
    return kVisionPrefetchModelIds.contains(id) &&
        _sessionSkippedVision.contains(id);
  }

  /// Skip all vision models for this session (phone mode or hard failures).
  void markVisionModelsSessionSkipped({required String reason}) {
    _sessionSkippedVision.addAll(kVisionPrefetchModelIds);
    _log.warning(
      '[MODEL_PREFETCH] Vision models session-skipped — $reason '
      '(voice gate may proceed; disk cache unchanged)',
    );
  }

  void clearVisionSessionSkips() {
    if (_sessionSkippedVision.isEmpty && _visionFailureCounts.isEmpty) {
      return;
    }
    _sessionSkippedVision.clear();
    _visionFailureCounts.clear();
    _log.info('[MODEL_PREFETCH] Vision session skips cleared');
  }

  /// Records a hard vision load failure; returns new count. At threshold, skips.
  int recordVisionLoadFailure(ModelId id) {
    if (!kVisionPrefetchModelIds.contains(id)) {
      return 0;
    }
    final n = (_visionFailureCounts[id] ?? 0) + 1;
    _visionFailureCounts[id] = n;
    _log.warning('[MODEL_PREFETCH] Vision load failure $id count=$n');
    if (n >= kVisionLoadFailureSkipThreshold) {
      markVisionModelsSessionSkipped(
        reason:
            '$id failed $n times (threshold $kVisionLoadFailureSkipThreshold)',
      );
    }
    return n;
  }

  /// Whether this model is satisfied for prefetch completion.
  bool isPrefetchModelSatisfied(ModelId id) {
    if (isVisionSessionSkipped(id)) {
      return true;
    }
    return VisionPipelineConfig.isPrefetchModelSatisfied(id, isModelDiskCached);
  }

  bool get isPrefetchCompleteForCurrentRevision {
    if (!revisionMatches) {
      return false;
    }
    return prefetchOrderForCurrentTier().every(isPrefetchModelSatisfied);
  }

  /// Prefetch order for the active VAS + vision tier.
  List<ModelId> prefetchOrderForCurrentTier() {
    return VisionPipelineConfig.prefetchOrder(
      speechOnDevice: VasCapability.isOnDeviceSpeechSupported(),
    );
  }

  /// First model in tier order not yet satisfied for prefetch.
  ModelId? firstModelNeedingPrefetch() {
    final order = prefetchOrderForCurrentTier();
    if (!revisionMatches) {
      return order.first;
    }
    for (final id in order) {
      if (!isPrefetchModelSatisfied(id)) {
        return id;
      }
    }
    return null;
  }

  Future<void> markListeningModelsDiskCached() async {
    if (!VasCapability.isPlatformSupported()) {
      return;
    }
    await ensureRevisionStamp();
    for (final id in kVasListeningOnlyModelIds) {
      if (id == ModelId.smartTurn && !VasCapability.smartTurnNeeded) {
        continue;
      }
      final key = _diskKeyFor(id);
      if (key == null) {
        continue;
      }
      await _setDiskCached(id, key);
    }
    _log.info('[MODEL_PREFETCH] Listening-tier disk checkpoints set');
  }

  Future<void> ensureRevisionStamp() async {
    if (!VasCapability.isPlatformSupported()) {
      return;
    }
    final stamp = currentModelPrefetchRevisionStamp();
    if (_storedRevision != stamp) {
      _log.info(
        '[MODEL_PREFETCH] Revision changed — clearing disk checkpoints '
        '(was=$_storedRevision)',
      );
      await clearDiskFlags();
      await _prefs.prefs.setString(
        StorageKeys.modelPrefetchRevisionStamp,
        stamp,
      );
    }
  }

  Future<void> markModelDiskCached(ModelId id) async {
    if (!VasCapability.isPlatformSupported()) {
      return;
    }
    await ensureRevisionStamp();
    final key = _diskKeyFor(id);
    if (key == null) {
      _log.warning('[MODEL_PREFETCH] No disk key for $id — skip checkpoint');
      return;
    }
    await _setDiskCached(id, key);
    _log.info('[MODEL_PREFETCH] Disk checkpoint set: $id');
  }

  /// Marks voice session models cached after connect/session load.
  ///
  /// When [includeVlm] is false (Phone mode / vision skipped), do **not** mark
  /// VLM, CLIP, or Gemma — those were never downloaded.
  Future<void> markAllVasModelsDiskCached({bool includeVlm = true}) async {
    if (!VasCapability.isPlatformSupported()) {
      return;
    }
    await ensureRevisionStamp();
    for (final id in kVasPrefetchModelOrder) {
      if (!includeVlm && kVisionPrefetchModelIds.contains(id)) {
        continue;
      }
      if (id == ModelId.smartTurn && !VasCapability.smartTurnNeeded) {
        continue;
      }
      // Marked by its own setup step only — a voice-only load never fetches it.
      if (id == ModelId.nemotronDiarization || id == ModelId.glinerel) {
        continue;
      }
      final key = _diskKeyFor(id);
      if (key == null) {
        continue;
      }
      await _setDiskCached(id, key);
    }
    _log.info(
      '[MODEL_PREFETCH] Disk checkpoints set '
      '(includeVlm=$includeVlm)',
    );
  }

  Future<void> clearDiskFlags() async {
    for (final key in _diskKeys.values) {
      await _prefs.prefs.delete(key);
      await _prefs.prefs.delete(_revisionKey(key));
    }
  }

  Future<void> clearAll() async {
    await _prefs.prefs.delete(StorageKeys.modelPrefetchRevisionStamp);
    await clearDiskFlags();
    for (final key in _diskKeys.values) {
      await _prefs.prefs.delete(_installedKey(key));
    }
  }
}

/// Full on-device prefetch order when all vision tiers are enabled (reference).
List<ModelId> get kVasPrefetchModelOrder => [
  ...kVasVoicePrefetchModelOrder,
  ModelId.vlm,
  ModelId.imageEmbedding,
  ModelId.textEmbedding,
];

/// Hybrid prefetch — listening tier (VAD + WW + smart-turn + SID + seg).
const List<ModelId> kVasListeningPrefetchModelOrder = [
  ...kVasListeningGateModelIds,
];
