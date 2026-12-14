import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/notifications/services/notification_handler.dart';
import 'package:noa/features/notifications/services/notification_inbox_ack.dart';
import 'package:noa/features/programs/providers/programs_catalog_loader.dart';
import 'package:noa/features/programs/providers/published_programs_provider.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/models/records/notification_variant.dart';

/// When the store owner publishes a new version, backend sends FCM and applies
/// fork updates server-side. Mobile only refreshes lists from the API.
class ProgramUpdateNotificationHandler implements NotificationHandler {
  ProgramUpdateNotificationHandler(this._ref);

  final Ref _ref;
  final _log = Logger('ProgramUpdateNotificationHandler');

  @override
  bool canHandle(NotificationVariant variant) =>
      variant is ProgramUpdateVariant;

  @override
  Future<bool> handle(
    InboxNotification notification,
    NotificationVariant variant, {
    BuildContext? context,
  }) async {
    final v = variant as ProgramUpdateVariant;
    _log.info(
      'program_update: ${v.programName} storeId=${v.storeId} '
      'newVersion=${v.newVersion} — refreshing programs from API',
    );
    _refreshProgramsCatalog();
    await acknowledgeInboxNotification(_ref, notification);
    return true;
  }

  /// Refetch library + store lists (no per-program GET storm).
  static void refreshProgramsCatalog(Ref ref) {
    ref.invalidate(programsCatalogLoaderProvider);
    unawaited(
      ref.read(publishedProgramsCatalogProvider.notifier).refreshInBackground(),
    );
  }

  void _refreshProgramsCatalog() {
    refreshProgramsCatalog(_ref);
  }
}
