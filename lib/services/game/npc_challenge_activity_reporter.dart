import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/auth_session_store.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/features/world/services/map_ws_requests.dart';
import 'package:noa/services/realtime/map_realtime_transport.dart';

final _log = Logger('NpcChallengeActivityReporter');

/// Activities that may bring the nearest NPC to the player (~1 min later,
/// by push). Story is raised server-side; mini apps never report.
enum NpcChallengeTrigger {
  conversation('conversation'),
  capture('capture');

  const NpcChallengeTrigger(this.wire);

  final String wire;
}

/// The one place the app reports `activity.finished`.
///
/// Fire-and-forget: the server owns the delay, cooldown, one-open-at-a-time
/// rule and every skip (no genesis, encounter active, no NPC), so callers only
/// say "this activity ended" once per activity.
final npcChallengeActivityReporterProvider =
    Provider<NpcChallengeActivityReporter>((ref) {
      return NpcChallengeActivityReporter(ref);
    });

class NpcChallengeActivityReporter {
  NpcChallengeActivityReporter(this._ref);

  final Ref _ref;

  void reportFinished(NpcChallengeTrigger trigger) {
    try {
      if (!AuthSessionStore.isLoggedIn) {
        return;
      }
      // Games off: noaapi drops game pushes, but the row would still burn
      // the cooldown — don't queue a challenge nobody will see.
      if (!_ref.read(appStateManagerProvider).gameMode) {
        return;
      }
      final fix = _lastPersistedFix();
      final payload = MapWsRequests.activityFinished(
        trigger: trigger.wire,
        clientRequestId: 'act_${newMapClientRequestId()}',
        latitude: fix?.$1,
        longitude: fix?.$2,
      );
      _log.info(
        '[NPC_CHALLENGE] activity.finished trigger=${trigger.wire} '
        'hasFix=${fix != null}',
      );
      _ref.read(mapRealtimeTransportProvider).sendActivityFinished(payload);
    } catch (e, st) {
      _log.warning('[NPC_CHALLENGE] activity.finished send failed', e, st);
    }
  }

  /// Last accepted map fix (MMKV). Read directly so reporting never builds
  /// the map location notifier (GPS stream + motion permission ask). The
  /// player does not walk to the NPC, so an old fix is fine.
  (double, double)? _lastPersistedFix() {
    final storage = AppStorage.instance;
    final lat = storage.getDouble(StorageKeys.mapLastKnownLat);
    final lng = storage.getDouble(StorageKeys.mapLastKnownLng);
    if (lat == null || lng == null) {
      return null;
    }
    return (lat, lng);
  }
}
