import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/notifications/services/notification_inbox_ack.dart';
import 'package:noa/features/programs/notifications/program_review_fcm_cache.dart';
import 'package:noa/features/programs/notifications/program_update_notification_handler.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/programs/utils/mini_app_log.dart';
import 'package:noa/features/programs/utils/miniapp_review_fcm.dart';

final _log = Logger('ProgramReviewFcmHandler');

/// Applies store moderation outcomes (`approved` / `rejected`) to the library list.
class ProgramReviewFcmHandler {
  ProgramReviewFcmHandler(this._ref);

  final Ref _ref;

  void handleFcmData(Map<String, dynamic> data) {
    final review = parseMiniappReviewFromFcm(data);
    if (review == null) {
      return;
    }
    applyReview(review, fcmData: data);
  }

  void applyReview(
    MiniappReviewFcmPayload review, {
    Map<String, dynamic>? fcmData,
  }) {
    MiniAppLog.reviewStatus(programId: review.programId, status: review.status);
    _log.info('Review FCM: prog=${review.programId} status=${review.status}');

    _patchLocalProgram(review);
    ProgramUpdateNotificationHandler.refreshProgramsCatalog(_ref);

    if (fcmData != null) {
      unawaited(acknowledgeInboxFromFcmPayload(_ref, fcmData));
    }
  }

  void _patchLocalProgram(MiniappReviewFcmPayload review) {
    final existing = _ref
        .read(programsNotifierProvider)
        .programsById[review.programId];
    if (existing == null) {
      return;
    }

    _ref
        .read(programsNotifierProvider.notifier)
        .updateProgram(
          existing.copyWith(
            publishStatus: review.status,
            publishRemark: review.remark,
            published: review.isApproved ? true : existing.published,
          ),
        );
  }
}

/// Applies review outcomes cached while the app was backgrounded.
Future<void> flushProgramReviewFcmCache(Ref ref) async {
  final cached = ProgramReviewFcmCache.drainAll();
  if (cached.isEmpty) {
    return;
  }
  final handler = ProgramReviewFcmHandler(ref);
  for (final review in cached) {
    handler.applyReview(review);
  }
}
