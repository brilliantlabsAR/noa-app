import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/providers/router_provider.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/features/notifications/services/notification_handler.dart';
import 'package:noa/features/notifications/services/notification_inbox_ack.dart';
import 'package:noa/features/programs/notifications/program_request_fcm_handler.dart';
import 'package:noa/features/programs/providers/programs_catalog_loader.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/models/records/notification_variant.dart';

/// Handles `miniapp_job` inbox taps — opens library and tracks build status.
class ProgramRunNotificationHandler implements NotificationHandler {
  ProgramRunNotificationHandler(this._ref);

  final Ref _ref;

  @override
  bool canHandle(NotificationVariant variant) => variant is ProgramRunVariant;

  @override
  Future<bool> handle(
    InboxNotification notification,
    NotificationVariant variant, {
    BuildContext? context,
  }) async {
    final v = variant as ProgramRunVariant;

    _ref.read(goRouterProvider).go(RouteConstants.tools);
    _ref.invalidate(programsCatalogLoaderProvider);

    ProgramRequestFcmHandler(_ref).handleVariant(v);

    // Dismiss from home stack on tap (user navigates to Library).
    await acknowledgeInboxNotification(_ref, notification);
    if (v.jobRequestId.isNotEmpty) {
      await acknowledgeInboxProgramJob(_ref, v.jobRequestId);
    }
    return true;
  }
}
