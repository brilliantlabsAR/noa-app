import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:noa/services/game/game_fcm_payload.dart';
import 'package:noa/services/game/pve_session_fields.dart';
import 'package:noa/services/game/pvp_session_fields.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/core/constants/realtime_types.dart';
import 'package:noa/services/genesis/genesis_fcm_payload.dart';
import 'package:noa/services/messaging/app_message.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_message_deduper.g.dart';

final _log = Logger('AppMessageDeduper');

/// Prevents duplicate handling when the same event arrives over WebSocket and FCM.
@Riverpod(keepAlive: true)
AppMessageDeduper appMessageDeduper(Ref ref) {
  return AppMessageDeduper();
}

class AppMessageDeduper {
  @visibleForTesting
  static const maxKeys = 128;

  final LinkedHashMap<String, void> _seen = LinkedHashMap<String, void>();

  /// Returns true when [message] should be processed (first delivery).
  bool shouldProcess(AppMessage message) {
    // Incoming webhooks are WS-only (no FCM twin) and carry no per-delivery
    // id, so every delivery would share one key and all but the first drop.
    if (message.type == RealtimeAppMessageTypes.miniappWebhookReceived) {
      return true;
    }
    // Relationship rows (sent / cancelled / removed / blocked) are WS-only
    // and carry no request id: the key would be the same for every user.
    // Applying one twice is harmless.
    if (InboxFcmTypes.relationshipRowEvents.contains(message.type)) {
      return true;
    }
    // `map.users.changed` carries only the rung: every nudge for one map
    // shares a key, so all but the first would drop. Applying one twice only
    // re-reads that map (coalesced by the presence debounce).
    if (message.type == RealtimeAppMessageTypes.mapUsersChanged) {
      return true;
    }
    final key = _dedupeKey(message);
    if (_seen.containsKey(key)) {
      _log.fine(
        'Dropping duplicate app message channel=${message.channel.name} '
        'type=${message.type} key=$key',
      );
      return false;
    }
    _seen[key] = null;
    _prune();
    return true;
  }

  void reset() {
    _seen.clear();
  }

  String _dedupeKey(AppMessage message) {
    final flat = message.flat;
    final jobId = gameJobRequestId(flat);
    final sessionId = pveString(flat, 'session_id');
    final challengeId = pvpString(flat, 'challenge_id');
    final inboxId = _idString(flat, const [
      'in_app_notification_id',
      'inAppNotificationId',
    ]);
    // Friend request / accepted / rejected carry only `requestId` — without
    // it two requests from different users collapse to one key and the FCM
    // twin of a WS event is keyed on transport messageId instead.
    final friendRequestId = _idString(flat, const ['requestId', 'request_id']);
    final clientRequestId =
        pvpString(flat, 'client_request_id') ??
        pvpString(flat, 'clientRequestId');
    final batchIndex = flat['batchIndex']?.toString();
    // Local map sends multiple npc_data frames for one clientRequestId
    // (NPCs first, then nearby users) with no batchIndex — fingerprint rows.
    final mapBatch = _mapPresenceBatchFingerprint(message.type, flat);
    final genesisProgress = genesisInteractProgressKey(flat);
    final growthKey = _growthPointsFingerprint(
      message.type,
      message.category,
      flat,
    );
    // Friend activity: the same `data.id` arrives by push and by socket.
    final friendActivityId =
        FriendActivityFcmTypes.matches(
          type: message.type,
          category: message.category,
        )
        ? _idString(flat, const ['id'])
        : null;
    // Billing events carry no other id; without `eventId` every WS
    // `billing.plan_changed` after the first would share one key and drop.
    final billingEventId =
        BillingFcmTypes.matches(type: message.type, category: message.category)
        ? _idString(flat, const ['eventId', 'event_id'])
        : null;
    // A wave's push and socket twin share this; two wavers do not.
    final waveId = UserWaveFcmTypes.dedupeId(flat);
    // Posts & Chat: a DM / reply / post id, the same on push and socket.
    final postsId = PostsFcmTypes.dedupeId(flat);
    // Transport `messageId` is FCM-only; WS never carries one. Including it
    // when a business id exists splits the key across channels and lets the
    // same backend event process twice (FCM + WS dual publish). Use it only
    // as a last-resort discriminator when the payload has no stable ids.
    final hasBusinessId =
        (sessionId?.isNotEmpty ?? false) ||
        (challengeId?.isNotEmpty ?? false) ||
        jobId != null ||
        (inboxId?.isNotEmpty ?? false) ||
        (friendRequestId?.isNotEmpty ?? false) ||
        (clientRequestId?.isNotEmpty ?? false) ||
        (batchIndex?.isNotEmpty ?? false) ||
        mapBatch.isNotEmpty ||
        genesisProgress.isNotEmpty ||
        growthKey.isNotEmpty ||
        (friendActivityId?.isNotEmpty ?? false) ||
        (billingEventId?.isNotEmpty ?? false) ||
        waveId.isNotEmpty ||
        postsId.isNotEmpty;
    final messageId = hasBusinessId ? '' : (message.messageId ?? '');

    return '${message.type}|${sessionId ?? ''}|${challengeId ?? ''}|'
        '${jobId ?? ''}|${inboxId ?? ''}|${friendRequestId ?? ''}|'
        '${clientRequestId ?? ''}|${batchIndex ?? ''}|$mapBatch|'
        '$genesisProgress|$growthKey|${friendActivityId ?? ''}|'
        '${billingEventId ?? ''}|$waveId|$postsId|$messageId';
  }

  /// First non-empty value under [keys], stringified (WS may send ints).
  static String? _idString(Map<String, dynamic> flat, List<String> keys) {
    for (final key in keys) {
      final value = flat[key]?.toString().trim();
      if (value != null && value.isNotEmpty) {
        return value;
      }
    }
    return null;
  }

  static String _growthPointsFingerprint(
    String type,
    String? category,
    Map<String, dynamic> flat,
  ) {
    // Fingerprint Halo activity growth flash (not phone growth_points inbox).
    if (!HaloActivityTypes.matches(type: type, category: category)) {
      return '';
    }
    final nested = flat['data'];
    final dataMap = nested is Map
        ? {for (final e in nested.entries) e.key.toString(): e.value}
        : const <String, dynamic>{};
    final subtype = (dataMap['subtype'] ?? flat['subtype'] ?? '')
        .toString()
        .trim();
    final date = (dataMap['date'] ?? flat['date'] ?? '').toString().trim();
    final total = (dataMap['total_points'] ?? flat['total_points'] ?? '')
        .toString()
        .trim();
    return 'activity:$subtype:$date:$total';
  }

  /// Distinguishes multi-frame map presence payloads sharing one request id.
  static String _mapPresenceBatchFingerprint(
    String type,
    Map<String, dynamic> flat,
  ) {
    if (type == RealtimeAppMessageTypes.npcDataAndNearbyUsersData) {
      return _rowIdFingerprint(flat['placements'] ?? flat['users']);
    }
    if (type == RealtimeAppMessageTypes.globalMapUsers) {
      final users = _rowIdFingerprint(flat['users']);
      final clusters = _clusterFingerprint(flat['clusters']);
      return 'u:$users|c:$clusters';
    }
    // Each pin_ready is a distinct NPC — fingerprint by placement id so a
    // second create is not dropped as a duplicate of the first.
    if (type == PlayerNpcFcmTypes.playerNpcPinReady) {
      final placement = flat['placement'];
      if (placement is Map) {
        return _rowIdFingerprint([placement]);
      }
      return '';
    }
    // Advice summary (WS + FCM twins): one per challenge.
    if (type == AdviceFcmTypes.summary) {
      final id = _idString(flat, const ['challenge_id']);
      return id == null ? '' : 'advice_summary:$id';
    }
    if (type == WorldChapterFcmTypes.chapter) {
      final id = _idString(flat, const ['chapter_id']);
      return id == null ? '' : 'world_chapter:$id';
    }
    if (type == AdviceFcmTypes.approval) {
      final id = _idString(flat, const ['challenge_id']);
      return id == null ? '' : 'advice_approval:$id';
    }
    if (type == AdviceFcmTypes.read) {
      // The server only sends `in_app_notification_id` (same on both).
      final id = _idString(flat, const [
        'in_app_notification_id',
        'id',
        'message_id',
        'notification_id',
      ]);
      return id == null ? '' : 'advice_read:$id';
    }
    if (type == AdviceFcmTypes.thanks) {
      final id = _idString(flat, const [
        'in_app_notification_id',
        'id',
        'message_id',
        'notification_id',
      ]);
      return id == null ? '' : 'advice_thanks:$id';
    }
    // Connection card / message (WS + FCM twins).
    if (type == MonthRecapFcmTypes.recap) {
      final id = _idString(flat, const ['recap_id', 'month']);
      return id == null ? '' : 'month_recap:$id';
    }
    // Circle pushes: one per circle and what it is about.
    if (CircleFcmTypes.matches(type)) {
      final circle = _idString(flat, const ['circle_id']);
      final what = _idString(flat, const [
        'question_id',
        'story_id',
        'round',
        'ends_at',
      ]);
      return circle == null ? '' : '$type:$circle:${what ?? ''}';
    }
    if (StoryConnectionFcmTypes.cards.contains(type)) {
      final id = _idString(flat, const ['connection_id']);
      return id == null ? '' : 'connection:$id';
    }
    if (type == StoryConnectionFcmTypes.message) {
      final id = _idString(flat, const ['message_id']);
      return id == null ? '' : 'connection_message:$id';
    }
    // Shadow pushes (WS + FCM twins): one per shadow / freed NPC.
    if (type == ShadowNpcFcmTypes.shadowNpc) {
      final id = _idString(flat, const ['shadow_id']);
      return id == null ? '' : 'shadow:$id';
    }
    // Socket-only and carries no job / message id: without this every
    // picture shared one key and the second shadow of a session stuck on
    // "Taking shape…".
    if (type == ShadowNpcFcmTypes.pictureReady) {
      final id = _idString(flat, const ['shadow_id']);
      return id == null ? '' : 'shadow_picture:$id';
    }
    if (type == ShadowNpcFcmTypes.appeared) {
      final id = _idString(flat, const ['npc_id']);
      return id == null ? '' : 'appeared:$id';
    }
    // `player_npc_created` carries no session / job / inbox id, so the key fell
    // back to the FCM-only messageId and the WS + FCM twins both toasted.
    if (type == PlayerNpcFcmTypes.playerNpcCreated) {
      final id = _idString(flat, const [
        'npc_id',
        'npcId',
        'profile_slug',
        'user_id',
        'userId',
      ]);
      final name = _idString(flat, const ['npc_name', 'npcName']);
      if (id == null && name == null) {
        return '';
      }
      return 'created:${id ?? ''}:${name ?? ''}';
    }
    return '';
  }

  static String _rowIdFingerprint(dynamic raw) {
    if (raw is! List || raw.isEmpty) {
      return '0';
    }
    final ids = <String>[];
    for (final row in raw) {
      if (row is! Map) {
        continue;
      }
      final id = (row['userId'] ?? row['user_id'] ?? row['id'])
          ?.toString()
          .trim();
      if (id != null && id.isNotEmpty) {
        // Server rows carry a version: a new version of the same row is a
        // new update, not a duplicate (the WS + FCM twins share it).
        final version = row['updated_at']?.toString().trim() ?? '';
        ids.add(version.isEmpty ? id : '$id@$version');
      }
    }
    ids.sort();
    return '${ids.length}:${ids.join(',')}';
  }

  static String _clusterFingerprint(dynamic raw) {
    if (raw is! List || raw.isEmpty) {
      return '0';
    }
    final ids = <String>[];
    for (final row in raw) {
      if (row is! Map) {
        continue;
      }
      final id = row['cellId']?.toString().trim();
      if (id != null && id.isNotEmpty) {
        ids.add(id);
      }
    }
    ids.sort();
    return '${ids.length}:${ids.join(',')}';
  }

  void _prune() {
    while (_seen.length > maxKeys) {
      _seen.remove(_seen.keys.first);
    }
  }
}
