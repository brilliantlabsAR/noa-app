import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/features/avatar/providers/xp_burst_provider.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/core/api/repositories/programs_repository.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/programs/providers/pending_programs_provider.dart';
import 'package:noa/features/notifications/services/foreground_user_alert_banner.dart';
import 'package:noa/features/notifications/services/notification_inbox_ack.dart';
import 'package:noa/features/programs/providers/programs_catalog_loader.dart';
import 'package:noa/models/records/notification_variant.dart';
import 'package:noa/features/programs/notifications/pending_program_fcm_cache.dart';
import 'package:noa/features/programs/utils/miniapp_pending_request_parser.dart';
import 'package:noa/services/game/game_inbox_payload.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

final _log = Logger('ProgramRequestFcmHandler');

/// Applies VibeCode / LiveKit miniapp job status from FCM (`miniapp_job` / `miniapp`).
///
/// No polling — after `POST /api/programs/requests/`, the client waits for
/// push, then refreshes the library catalog on terminal status only.
class ProgramRequestFcmHandler {
  ProgramRequestFcmHandler(this._ref);

  final Ref _ref;
  final Set<String> _terminalNotified = {};

  void handleFcmData(Map<String, dynamic> data) {
    if (!isMiniappJobFcm(data)) {
      return;
    }
    final req = parsePendingProgramRequestFromFcm(data);
    if (req == null) {
      _log.warning('miniapp_job FCM missing jobRequestId: $data');
      return;
    }
    applyPendingRequest(req, fcmData: data);
  }

  /// Applies a cached or foreground miniapp job update.
  void applyPendingRequest(
    PendingProgramRequest req, {
    Map<String, dynamic>? fcmData,
  }) {
    _applyRequestUpdate(req, fcmData: fcmData);
  }

  void handleVariant(ProgramRunVariant variant) {
    if (variant.jobRequestId.isEmpty) {
      return;
    }
    _applyRequestUpdate(
      PendingProgramRequest.fromFcm(
        jobRequestId: variant.jobRequestId,
        programId: variant.programId,
        status: variant.status,
        payload: variant.payload,
        error: variant.error,
      ),
    );
  }

  void _applyRequestUpdate(
    PendingProgramRequest req, {
    Map<String, dynamic>? fcmData,
  }) {
    final notifier = _ref.read(pendingProgramsNotifierProvider.notifier);
    notifier.upsert(req);
    _log.info(
      'miniapp_job FCM: id=${req.id} programId=${req.programId} '
      'status=${req.status}',
    );

    if (req.isPending) {
      return;
    }

    if (req.isDone || req.isError) {
      _handleTerminal(
        req,
        fcmPayload: fcmData != null
            ? flattenNotificationFcmData(fcmData)
            : null,
      );
    }
  }

  void _handleTerminal(
    PendingProgramRequest req, {
    Map<String, dynamic>? fcmPayload,
  }) {
    if (!_terminalNotified.add(req.id)) {
      return;
    }

    _log.info('Miniapp job ${req.id} terminal: ${req.status}');

    _ref
        .read(chatOverlayNotifierProvider.notifier)
        .endMiniappBuildSuppression();

    unawaited(acknowledgeInboxProgramJob(_ref, req.id));
    if (fcmPayload != null) {
      unawaited(acknowledgeInboxFromFcmPayload(_ref, fcmPayload));
    }

    try {
      final display = _ref.read(displayControllerProvider.notifier);
      if (req.isError) {
        display.showStatusHint('Build Error: ${req.error ?? 'Build failed'}');
      } else if (req.isDone) {
        display.showStatusHint('App ready!');
        _showReadyToast(req);
        _ref
            .read(xpBurstProvider.notifier)
            .trigger(source: XpBurstSource.miniapp);
        _ref.invalidate(programsCatalogLoaderProvider);
        // Read it now: with no Library page open nothing watches the loader,
        // so the invalidate alone would not refetch — the new app would not
        // reach the catalog or the agent's `programs` attribute.
        unawaited(_ref.read(programsCatalogLoaderProvider.future));
        if (req.programId.isNotEmpty) {
          _ref
              .read(pendingProgramsNotifierProvider.notifier)
              .markDoneByProgramId(req.programId);
          return;
        }
      }
    } catch (e) {
      _log.warning('Failed to notify on terminal miniapp job: $e');
    }

    Future.delayed(const Duration(seconds: 4), () {
      _ref.read(pendingProgramsNotifierProvider.notifier).remove(req.id);
    });
  }

  /// In-app toast when a build finishes while Noa is in front — the only
  /// notice for it ([ForegroundUserAlertBanner.maybeShowFromFcm] skips a
  /// finished build's banner). Once per job, whichever of the push and the
  /// live update (or a background cache flush) arrives first.
  void _showReadyToast(PendingProgramRequest req) {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      return;
    }
    if (!ForegroundUserAlertBanner.claim('miniapp_ready|${req.id}')) {
      return;
    }
    LocalNotification.showSuccess(
      'Mini-app ready! Ask Noa to run it.',
      duration: const Duration(seconds: 5),
    );
  }
}

/// Applies miniapp job updates cached while the app was backgrounded.
Future<void> flushPendingProgramFcmCache(Ref ref) async {
  final cached = PendingProgramFcmCache.drainAll();
  if (cached.isEmpty) {
    return;
  }
  final handler = ProgramRequestFcmHandler(ref);
  for (final req in cached) {
    handler.applyPendingRequest(req);
  }
}

/// One-time reconcile for in-flight jobs after cold start (not polling).
Future<void> hydratePendingProgramRequestsOnce(Ref ref) async {
  final isLoggedIn = ref.read(appStateManagerProvider).isLoggedIn;
  if (!isLoggedIn) {
    return;
  }
  final userId = ref.read(appStateManagerProvider).userId ?? '';
  if (userId.isEmpty) {
    return;
  }

  final repository = ref.read(programsRepositoryProvider);
  final notifier = ref.read(pendingProgramsNotifierProvider.notifier);
  await notifier.loadFromApi(repository, userId);
}
