import 'dart:io';

import 'package:logging/logging.dart';
import 'package:noa/core/utils/storage_space.dart';
import 'package:noa/features/ai_models/models/model_configs.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/services/model_prefetch_checkpoint.dart';

final _log = Logger('ModelStorage');

/// How much free storage an on-device model download needs, and whether
/// the phone has it.
///
/// Sizes are what one phone downloads (Android Play packs ship one build
/// per chip; iOS Apple-hosted pack zips). A download needs about twice its
/// size for a while (Android unpacks the pack, iOS compiles the model), plus
/// [marginBytes] so the phone itself never runs full.
abstract final class ModelStoragePlanner {
  static const int _mb = 1024 * 1024;

  /// Room left for the phone after a download.
  static const int marginBytes = 500 * _mb;

  /// Optional photo-understanding models: skipped quietly when they do not
  /// fit, and checked against the room iOS keeps for optional downloads.
  static const Set<ModelId> visionModels = {
    ModelId.vlm,
    ModelId.imageEmbedding,
    ModelId.textEmbedding,
  };

  /// Download size in MB on one phone. [ios] / [ttsModelName] are for
  /// tests; they default to this phone and its voice model.
  static int sizeMb(ModelId id, {bool? ios, String ttsModelName = ''}) {
    final apple = ios ?? Platform.isIOS;
    // English uses the small Phonon voice; other languages a larger Pocket
    // TTS one (Android: the largest hexrt bundle, Greek ~164 MB).
    final smallVoice = ttsModelName.toLowerCase().contains('phonon');
    return switch (id) {
      ModelId.vad => 1,
      ModelId.wakeWord => apple ? 4 : 5,
      ModelId.smartTurn => apple ? 9 : 8,
      ModelId.speakerId => apple ? 4 : 5,
      ModelId.nemotronDiarization => apple ? 54 : 64,
      // iPhone: a Core AI per-chip pack (~407 MB) is the larger of the two
      // TheWhisper v3 builds (standard ~368 MB).
      ModelId.whisper => apple ? 407 : 330,
      ModelId.tts => smallVoice ? (apple ? 84 : 63) : (apple ? 252 : 164),
      ModelId.vlm => apple ? 359 : 401,
      ModelId.imageEmbedding => apple ? 11 : 14,
      ModelId.textEmbedding => apple ? 178 : 257,
      // ~50 MB Hugging Face download (AppleSDK glinerel_test README); the
      // Android hexrt bundle size is assumed the same until measured.
      ModelId.glinerel => 50,
    };
  }

  /// Listening models (a few MB each) every voice mode needs, cloud voice
  /// included. They skip [marginBytes]: refusing them would leave no voice
  /// at all, while the margin is there to keep big downloads from filling
  /// the phone.
  static const Set<ModelId> _noMargin = {
    ModelId.vad,
    ModelId.wakeWord,
    ModelId.smartTurn,
    ModelId.speakerId,
  };

  /// Free bytes needed to download every model in [missing] (models already
  /// on the phone are not passed in). Zero when nothing is missing.
  static int neededBytes(
    Iterable<ModelId> missing, {
    bool? ios,
    String ttsModelName = '',
  }) {
    var mb = 0;
    var margin = false;
    for (final id in missing.toSet()) {
      mb += sizeMb(id, ios: ios, ttsModelName: ttsModelName) * 2;
      margin = margin || !_noMargin.contains(id);
    }
    if (mb == 0) {
      return 0;
    }
    return mb * _mb + (margin ? marginBytes : 0);
  }

  /// True when [freeBytes] covers [neededBytes]. Unknown free space never
  /// blocks: a reading we could not get must not stop a download.
  static bool fits({required int? freeBytes, required int neededBytes}) {
    if (freeBytes == null || neededBytes <= 0) {
      return true;
    }
    return freeBytes >= neededBytes;
  }

  /// Start of every storage message, so the issue banner can tell it from
  /// other load failures.
  static const String messagePrefix = 'Not enough storage';

  /// What the user reads: how much is needed, how much is free, and where
  /// to free some up (iOS has no link to iPhone Storage, so it says where).
  static String shortMessage({
    required int neededBytes,
    required int freeBytes,
    bool? ios,
  }) {
    final apple = ios ?? Platform.isIOS;
    final where = apple
        ? 'Free up space in Settings → General → iPhone Storage, then Reload.'
        : 'Free up some space, then Reload.';
    return '$messagePrefix: needs about ${StorageSpace.format(neededBytes)} '
        'free, you have ${StorageSpace.format(freeBytes)}. $where';
  }
}

/// A model download refused because the phone does not have the room.
///
/// [toString] carries no byte counts: on iOS disk-space values must never
/// leave the phone, and an exception can end up in a crash report. The
/// numbers are only in [userMessage], shown on screen.
class ModelStorageException implements Exception {
  ModelStorageException({
    required this.id,
    required this.neededBytes,
    required this.freeBytes,
  });

  final ModelId id;
  final int neededBytes;
  final int freeBytes;

  String get userMessage => ModelStoragePlanner.shortMessage(
    neededBytes: neededBytes,
    freeBytes: freeBytes,
  );

  @override
  String toString() => 'ModelStorageException(${id.name}: not enough space)';
}

/// The one check every model download goes through (the model registry and
/// the photo scene gate).
abstract final class ModelDownloadRoom {
  /// Downloads let through this app run. Their space was checked when they
  /// started; later checks must not count them again while free space drops
  /// as they download.
  static final Set<ModelId> _allowed = <ModelId>{};

  /// Whether [id]'s download was let through this app run.
  static bool allowed(ModelId id) => _allowed.contains(id);

  /// Throws [ModelStorageException] when [id] is not on the phone yet and
  /// the phone has no room to download it. A model already on the phone,
  /// or free space that cannot be read, never blocks. Photo models are
  /// optional: they use the room iOS keeps for optional downloads.
  static Future<void> ensure(ModelId id) async {
    if (ModelPrefetchCheckpoint().isModelOnPhone(id)) {
      return;
    }
    final needed = ModelStoragePlanner.neededBytes([
      id,
    ], ttsModelName: modelConfigs[ModelId.tts]?.modelName ?? '');
    final free = await StorageSpace.freeBytes(
      opportunistic: ModelStoragePlanner.visionModels.contains(id),
    );
    final fits = ModelStoragePlanner.fits(freeBytes: free, neededBytes: needed);
    final verdict = fits ? 'ok' : 'refused: not enough space';
    _log.info(
      StorageSpace.mayLogBytes
          ? '[STORAGE] ${id.name} need=${StorageSpace.format(needed)} '
                'free=${free == null ? 'unknown' : StorageSpace.format(free)} '
                '→ $verdict'
          : '[STORAGE] ${id.name} → $verdict',
    );
    if (!fits) {
      throw ModelStorageException(
        id: id,
        neededBytes: needed,
        freeBytes: free!,
      );
    }
    _allowed.add(id);
  }
}
