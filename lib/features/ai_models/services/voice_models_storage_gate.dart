import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/router/router_config.dart' as app_router;
import 'package:noa/core/utils/storage_space.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/ai_models/models/model_configs.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/services/model_prefetch_checkpoint.dart';
import 'package:noa/features/ai_models/services/model_storage_planner.dart';
import 'package:noa/features/ai_models/widgets/low_storage_voice_dialog.dart';

final _log = Logger('VoiceModelsStorageGate');

/// Decides, before a voice session picks its mode, whether this phone can
/// fit the on-device voice models (Whisper + TTS). When they are missing and
/// there is no room, the user is asked first: use cloud voice, or free up
/// space (Android opens its storage screen; the session waits and checks
/// again on return). Once there is room it goes back to on-device at the
/// next session. Never blocks a download: free space it cannot read keeps
/// on-device voice.
///
/// The decision is fixed for a session: audio routing reads the flag live,
/// so it must not change under a running session (free space also drops
/// while Whisper downloads). Only a session start decides again.
abstract final class VoiceModelsStorageGate {
  static bool _askedThisRun = false;
  static bool _sessionDecided = false;
  static Future<void>? _asking;

  /// Re-checks. [sessionStart]: a voice session is about to pick its mode;
  /// this always decides and, when the models do not fit and Noa is on
  /// screen, asks the user once per app run (waiting for the answer). Other
  /// calls (background downloads) decide only until the first session has,
  /// and never ask.
  static Future<void> refresh({bool sessionStart = false}) async {
    if (!sessionStart && _sessionDecided) {
      return;
    }
    try {
      await _refresh(ask: sessionStart);
      if (sessionStart) {
        _sessionDecided = true;
      }
    } catch (e) {
      // Never let the check stop a session: keep the last decision.
      _log.warning('[STORAGE] voice models check failed: $e');
    }
  }

  static Future<void> _refresh({required bool ask}) async {
    // A second session start while the user is still deciding: wait for
    // that answer instead of asking twice.
    final pending = _asking;
    if (pending != null) {
      await pending;
    }
    final room = await _measure();
    if (room == null || !room.noRoom || !ask || _askedThisRun) {
      return;
    }
    final context = app_router.RouterConfig.rootNavigatorKey.currentContext;
    final onScreen =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    if (context == null || !context.mounted || !onScreen) {
      // A session started in the background (Halo) stays on cloud voice;
      // the user is asked at the next session start on screen.
      return;
    }
    _askedThisRun = true;
    final asking = _askUntilDecided(room);
    _asking = asking;
    try {
      await asking;
    } finally {
      _asking = null;
    }
  }

  /// Asks until the user picks cloud voice, or frees enough space.
  static Future<void> _askUntilDecided(_Room first) async {
    var room = first;
    while (true) {
      final context = app_router.RouterConfig.rootNavigatorKey.currentContext;
      if (context == null || !context.mounted) {
        return;
      }
      final choice = await showLowStorageVoiceDialog(
        context,
        neededBytes: room.needed,
      );
      if (choice != LowStorageVoiceChoice.freeUpSpace) {
        _log.info('[STORAGE] user chose cloud voice');
        return;
      }
      final back = _backInNoa();
      final opened = await StorageSpace.openManageStorage(room.shortfall);
      if (!opened) {
        back.cancel();
        _log.info('[STORAGE] storage screen did not open → cloud voice');
        return;
      }
      _log.info('[STORAGE] user is freeing up space — waiting');
      await back.future;
      final next = await _measure();
      if (next == null || !next.noRoom) {
        _log.info('[STORAGE] room now → on-device voice');
        return;
      }
      room = next;
    }
  }

  /// Sets the no-room flag from what is missing and free now. Null when no
  /// on-device voice is wanted or nothing is missing.
  static Future<_Room?> _measure() async {
    final was = VasCapability.voiceModelsNoRoom;
    if (!VasCapability.wantsOnDeviceSpeech()) {
      // Hybrid / realtime speak through the cloud anyway.
      VasCapability.setVoiceModelsNoRoom(false);
      return null;
    }
    final checkpoint = ModelPrefetchCheckpoint();
    // A download already let through was counted when it started; the
    // space it has taken since must not count against it.
    final missing = [
      for (final id in kVasSpeechGateModelIds)
        if (!checkpoint.isModelOnPhone(id) && !ModelDownloadRoom.allowed(id))
          id,
    ];
    if (missing.isEmpty) {
      VasCapability.setVoiceModelsNoRoom(false);
      return null;
    }
    final needed = ModelStoragePlanner.neededBytes(
      missing,
      ttsModelName: modelConfigs[ModelId.tts]?.modelName ?? '',
    );
    final free = await StorageSpace.freeBytes();
    final noRoom = !ModelStoragePlanner.fits(
      freeBytes: free,
      neededBytes: needed,
    );
    VasCapability.setVoiceModelsNoRoom(noRoom);
    if (noRoom != was) {
      _log.info(
        noRoom
            ? (StorageSpace.mayLogBytes
                  ? '[STORAGE] voice models need '
                        '${StorageSpace.format(needed)}, free '
                        '${StorageSpace.format(free!)} → cloud voice'
                  : '[STORAGE] voice models do not fit → cloud voice')
            : '[STORAGE] room for voice models → on-device voice',
      );
    }
    // fits() never refuses unknown free space, so [free] is set when noRoom.
    return _Room(needed: needed, free: free ?? needed, noRoom: noRoom);
  }

  /// Completes when Noa comes back on screen (after the storage screen).
  static _BackInNoa _backInNoa() {
    final done = Completer<void>();
    late final AppLifecycleListener listener;
    listener = AppLifecycleListener(
      onResume: () {
        listener.dispose();
        if (!done.isCompleted) {
          done.complete();
        }
      },
    );
    return _BackInNoa(done.future, listener.dispose);
  }
}

class _Room {
  const _Room({required this.needed, required this.free, required this.noRoom});

  final int needed;
  final int free;
  final bool noRoom;

  /// What Android is asked to free.
  int get shortfall => needed > free ? needed - free : needed;
}

class _BackInNoa {
  const _BackInNoa(this.future, this.cancel);

  final Future<void> future;
  final void Function() cancel;
}
