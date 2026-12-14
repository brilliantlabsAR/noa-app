import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/avatar/providers/xp_burst_provider.dart';
import 'package:noa/features/avatar/services/wear_xp_scheduler.dart';
import 'package:noa/services/messaging/app_message.dart';

final _log = Logger('GrowthPointsAward');

/// `growth_points_awarded` (WebSocket only, silent): the server just added
/// growth points outside the daily job — today 0.1 for wearing Halo, at most
/// once per 15 min. Plays the "+XP" coin; nothing else is shown or stored.
abstract final class GrowthPointsAwardHandler {
  /// Returns true when [message] is a growth award and was consumed.
  static bool tryHandle(Ref ref, AppMessage message) {
    if (message.type != GrowthFcmTypes.growthPointsAwarded) {
      return false;
    }
    final raw = message.raw['data'];
    final data = raw is Map ? raw : message.flat;
    _log.info(
      'growth_points_awarded source=${data['source']} '
      'points=${data['points']} total=${data['total_points']} '
      'level=${data['level']} levelChanged=${data['level_changed']}',
    );

    if (data['source'] == 'halo_wear') {
      ref.read(wearXpSchedulerProvider).serverAwardSeen();
    }
    // Off screen, XpBurstBackgroundRelay plays it on Halo.
    ref.read(xpBurstProvider.notifier).trigger(source: XpBurstSource.wear);
    return true;
  }
}
