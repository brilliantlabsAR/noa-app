import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/providers/router_provider.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/features/notifications/services/notification_handler.dart';
import 'package:noa/features/notifications/services/notification_inbox_ack.dart';
import 'package:noa/features/programs/notifications/program_review_fcm_handler.dart';
import 'package:noa/features/programs/utils/miniapp_review_fcm.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/models/records/notification_variant.dart';

/// Inbox tap for `App Approved` / `App Rejected` moderation pushes.
class ProgramReviewNotificationHandler implements NotificationHandler {
  ProgramReviewNotificationHandler(this._ref);

  final Ref _ref;

  @override
  bool canHandle(NotificationVariant variant) =>
      variant is ProgramReviewVariant;

  @override
  Future<bool> handle(
    InboxNotification notification,
    NotificationVariant variant, {
    BuildContext? context,
  }) async {
    final v = variant as ProgramReviewVariant;

    _ref.read(goRouterProvider).go(RouteConstants.tools);
    ProgramReviewFcmHandler(_ref).applyReview(
      MiniappReviewFcmPayload(
        programId: v.programId,
        status: v.status,
        remark: v.remark,
      ),
    );

    await acknowledgeInboxNotification(_ref, notification);
    return true;
  }
}
