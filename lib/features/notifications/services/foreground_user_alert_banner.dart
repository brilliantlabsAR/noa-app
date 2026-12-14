import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/notifications/providers/hatch_alert_hold_provider.dart';
import 'package:noa/features/notifications/services/local_notification_service.dart';
import 'package:noa/features/notifications/services/notification_inbox_id.dart';
import 'package:noa/features/notifications/services/user_alert_toast_person.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/services/friends/local_friend_actions.dart';
import 'package:noa/services/game/game_fcm_payload.dart';
import 'package:noa/services/game/game_inbox_payload.dart';
import 'package:noa/services/game/pve_session_fields.dart';
import 'package:noa/services/game/pvp_session_fields.dart';
import 'package:noa/services/messaging/app_message.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/genesis/genesis_fcm_payload.dart';
import 'package:noa/services/messaging/app_message_channel.dart';
import 'package:noa/core/utils/app_haptics.dart';
import 'package:noa/widgets/local_notification_overlay.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

final _log = Logger('ForegroundUserAlertBanner');

/// What is on screen, for "is this alert about the thing already open?".
class OverlayAlertContext {
  const OverlayAlertContext({
    required this.kind,
    this.challengeId,
    this.sessionIds = const {},
    this.profileSlug,
    this.npcTalkId,
    this.holdHatchAlert,
  });

  static const none = OverlayAlertContext(kind: ActiveOverlayKind.none);

  final ActiveOverlayKind kind;

  /// Open PvP match.
  final String? challengeId;

  /// Open PvP / PvE session ids (server and DB ids).
  final Set<String> sessionIds;

  /// Open NPC encounter's character.
  final String? profileSlug;

  /// Open NPC talk ([NpcTalk.id]: a connection id, or `shadow:<id>`,
  /// `advice_approval:<id>`, ...).
  final String? npcTalkId;

  /// True while first-run voice setup runs; read again until it ends.
  final bool Function()? holdHatchAlert;

  /// [read] is `ref.read` — a [Ref] or a [WidgetRef] both fit.
  static OverlayAlertContext read(
    T Function<T>(ProviderListenable<T> provider) read,
  ) {
    final kind = read(activeOverlayKindProvider);
    bool holdHatchAlert() => read(hatchAlertHoldProvider);
    if (kind == ActiveOverlayKind.npcTalk) {
      return OverlayAlertContext(
        kind: kind,
        holdHatchAlert: holdHatchAlert,
        npcTalkId: read(npcTalkProvider).talk?.id,
      );
    }
    if (kind != ActiveOverlayKind.encounter) {
      return OverlayAlertContext(kind: kind, holdHatchAlert: holdHatchAlert);
    }
    final e = read(encounterControllerProvider);
    return OverlayAlertContext(
      kind: kind,
      holdHatchAlert: holdHatchAlert,
      challengeId: e.pvpChallengeId,
      sessionIds: {
        for (final id in [e.pvpSessionId, e.encounterId])
          if (id != null && id.isNotEmpty) id,
      },
      profileSlug: e.pveProfileSlug,
    );
  }
}

/// The overlay on screen is about this very event, so it already shows it.
/// Genesis hides Genesis pushes, evolution hides evolution pushes, and an
/// encounter hides only its own match / session / character. Anything else
/// (user2's challenge during user1's match, a non-combat invite mid-PvP) is
/// news and still toasts.
bool alertRelatesToOverlay({
  required OverlayAlertContext overlay,
  required String? type,
  required Map<String, dynamic> flat,
}) {
  switch (overlay.kind) {
    case ActiveOverlayKind.none:
    case ActiveOverlayKind.wizard:
    case ActiveOverlayKind.program:
      return false;
    case ActiveOverlayKind.npcTalk:
      // Only a push about the talk on screen (its connection, shadow or
      // advice ask): the talk already shows it.
      final talkId = overlay.npcTalkId;
      if (talkId == null || talkId.isEmpty) {
        return false;
      }
      // Posts & Chat: the DM chat or thread already on screen.
      if (talkId.startsWith('posts:') &&
          PostsFcmTypes.talkIdFor(flat) == talkId) {
        return true;
      }
      for (final key in const ['connection_id', 'shadow_id', 'challenge_id']) {
        final id = flat[key]?.toString().trim() ?? '';
        if (id.isNotEmpty && (talkId == id || talkId.endsWith(':$id'))) {
          return true;
        }
      }
      return false;
    case ActiveOverlayKind.genesis:
      return flat['category'] == 'genesis' || isGenesisClientFcmType(type);
    case ActiveOverlayKind.evolution:
      return EvolutionFcmTypes.matches(type) ||
          flat['category'] == EvolutionFcmTypes.category;
    case ActiveOverlayKind.encounter:
      final challengeId = pvpString(flat, 'challenge_id');
      if (challengeId != null && challengeId == overlay.challengeId) {
        return true;
      }
      final sessionId = pveString(flat, 'session_id');
      if (sessionId != null && overlay.sessionIds.contains(sessionId)) {
        return true;
      }
      final slug = pveString(flat, 'profile_slug');
      return slug != null && slug == overlay.profileSlug;
  }
}

/// Where a user-facing alert goes while the Flutter engine is alive.
enum UserAlertSurface { toast, osNotification, none }

/// App in front → in-app toast, never an OS banner: the user is already
/// looking at Noa, a system banner only pulls them out.
/// The overlay for this very event is up ([alertRelatesToOverlay]) → nothing. Not in front (a WebSocket event while backgrounded) → the
/// OS notification as before. A null lifecycle (before the first lifecycle
/// event) counts as in front: the foreground push listener only fires then.
UserAlertSurface userAlertSurfaceFor({
  required AppLifecycleState? lifecycle,
  required bool relatedOverlayUp,
}) {
  if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
    return UserAlertSurface.osNotification;
  }
  if (relatedOverlayUp) {
    return UserAlertSurface.none;
  }
  return UserAlertSurface.toast;
}

/// One line for the toast: the push title leads unless it is the generic app
/// name, e.g. "Sudden Death: You and @MonkeyTron are level."
String userAlertToastText({required String title, required String body}) {
  final t = title.trim();
  final b = body.trim();
  if (t.isEmpty || t.toLowerCase() == 'noa' || b.isEmpty) {
    return b.isEmpty ? t : b;
  }
  return '$t: $b';
}

/// Mid-flow / overlay-consumed signals — never raise an OS banner.
bool shouldSuppressForegroundAlertBanner(String? type) {
  if (type == null || type.isEmpty) {
    return false;
  }
  if (isPveSessionProgressInboxType(type)) {
    return true;
  }
  if (GenesisFcmTypes.interactCompletionTypes.contains(type)) {
    return true;
  }
  if (HaloActivityTypes.matches(type: type, category: null)) {
    return true;
  }
  // Retired: older builds still get these; this app shows nothing for them.
  if (StoryFcmTypes.matches(type) ||
      type == FriendActivityFcmTypes.leaderboardRankChange) {
    return true;
  }
  return const {
    GameFcmTypes.pvpActionComplete,
    GameFcmTypes.pvpGenerationComplete,
    GameFcmTypes.pvcChallengeReceived,
    GameFcmTypes.error,
    GameFcmTypes.encounterOutOfRange,
  }.contains(type);
}

/// User-facing alerts we surface from WebSocket when FCM push is missing.
bool shouldShowUserFacingAlertBanner(String? type) {
  if (type == null || type.isEmpty) {
    return false;
  }
  if (shouldSuppressForegroundAlertBanner(type)) {
    return false;
  }
  return const {
    GameFcmTypes.pveStart,
    GameFcmTypes.nonCombatInvite,
    GrowthFcmTypes.growthPoints,
    GrowthFcmTypes.growthPointsDaily,
    InboxFcmTypes.friendRequest,
    InboxFcmTypes.friendRequestAccepted,
    InboxFcmTypes.friendRequestRejected,
    'challenge_created',
    GameFcmTypes.challengeAccepted,
    GameFcmTypes.pvpChallengeAccepted,
    GameFcmTypes.pvpChallengeDecline,
    'challenge_declined',
    'challenge_turn',
    'challenge_result',
    GenesisFcmTypes.hatchCompleted,
    // Not [FriendActivityFcmTypes.leaderboardRankChange]: retired, dropped.
    FriendActivityFcmTypes.levelUp,
    FriendActivityFcmTypes.pvpResult,
    ...ShadowNpcFcmTypes.visible,
    ...StoryConnectionFcmTypes.all,
    ...CircleFcmTypes.all,
    MonthRecapFcmTypes.recap,
    ...AdviceFcmTypes.all,
    WorldChapterFcmTypes.chapter,
    UserWaveFcmTypes.wave,
    ...PostsFcmTypes.visible,
  }.contains(type);
}

/// Stable key shared by WS + FCM so we never double-banner the same event.
String userAlertBannerDedupeKey({
  required String? type,
  required Map<String, dynamic> flat,
}) {
  final resolvedType = (type ?? flat['type']?.toString() ?? '').trim();
  final inboxId = inboxNotificationIdFromPayload(flat) ?? '';
  final challengeId = pvpString(flat, 'challenge_id') ?? '';
  final sessionId = pveString(flat, 'session_id') ?? '';
  final requestId = friendRequestIdFromPayload(flat);
  final jobId = gameJobRequestId(flat)?.toString() ?? '';
  // Friend activity alerts carry no other id; `id` is unique per alert.
  final friendActivityId = FriendActivityFcmTypes.all.contains(resolvedType)
      ? flat['id']?.toString() ?? ''
      : '';
  // Waves carry no other id: two people waving must both show.
  final waveId = UserWaveFcmTypes.dedupeId(flat);
  return '$resolvedType|$inboxId|$challengeId|$sessionId|$requestId|$jobId|'
      '$friendActivityId$waveId';
}

String friendRequestIdFromPayload(Map<String, dynamic> flat) {
  return flat['requestId']?.toString() ??
      flat['request_id']?.toString() ??
      flat['friendRequestId']?.toString() ??
      '';
}

/// The server words `friend_request_accepted` for the requester and sends
/// it to both sides; the accepter already knows.
bool suppressAcceptedEchoForAccepter(String? type, Map<String, dynamic> flat) {
  return type == InboxFcmTypes.friendRequestAccepted &&
      LocalFriendActions.acceptedHere(friendRequestIdFromPayload(flat));
}

String? _alertTypeForMessage(AppMessage message, Map<String, dynamic> flat) {
  for (final candidate in <String?>[
    message.type,
    flat['type']?.toString(),
    message.raw['type']?.toString(),
  ]) {
    if (candidate != null &&
        candidate.isNotEmpty &&
        shouldShowUserFacingAlertBanner(candidate)) {
      return candidate;
    }
  }
  final nested = message.raw['data'];
  if (nested is Map) {
    final nestedType = nested['type']?.toString();
    if (nestedType != null &&
        nestedType.isNotEmpty &&
        shouldShowUserFacingAlertBanner(nestedType)) {
      return nestedType;
    }
  }
  return message.type.isNotEmpty ? message.type : flat['type']?.toString();
}

/// Claims + shows at most one OS banner per event across WS and FCM.
abstract final class ForegroundUserAlertBanner {
  static final LinkedHashMap<String, void> _claimed = LinkedHashMap();
  static const int _maxKeys = 64;

  /// Returns true once per [key]; false if this event already showed a banner.
  static bool claim(String key) {
    final trimmed = key.trim();
    if (trimmed.isEmpty || trimmed == '|||||') {
      return false;
    }
    if (_claimed.containsKey(trimmed)) {
      return false;
    }
    _claimed[trimmed] = null;
    while (_claimed.length > _maxKeys) {
      _claimed.remove(_claimed.keys.first);
    }
    return true;
  }

  static int notificationIdForKey(String key) {
    return key.hashCode & 0x7fffffff;
  }

  @visibleForTesting
  static void resetForTest() {
    _claimed.clear();
  }

  /// "Avatar has hatched" opens the hatch when tapped; during first-run
  /// setup that pulls the user out of it. The hatch itself is staged from
  /// the same message and plays on its own once setup ends, so the alert is
  /// dropped, not held. Returns true when dropped.
  static bool _dropHatchAlertDuringSetup({
    required String? type,
    required OverlayAlertContext overlay,
  }) {
    final hold = overlay.holdHatchAlert;
    if (type != GenesisFcmTypes.hatchCompleted ||
        hold == null ||
        !_safeHold(hold)) {
      return false;
    }
    _log.info('Hatch alert dropped during first-run setup');
    return true;
  }

  /// A read from a torn-down container counts as "not held".
  static bool _safeHold(bool Function() hold) {
    try {
      return hold();
    } catch (_) {
      return false;
    }
  }

  static const _toastDuration = Duration(seconds: 5);

  /// In front → tappable toast ([onTap] opens the event like a banner tap);
  /// the event's own overlay up → nothing; otherwise the OS notification.
  static Future<void> _present({
    required String title,
    required String body,
    required String? payload,
    required int? id,
    required bool relatedOverlayUp,
    required VoidCallback? onTap,
    bool allowOsNotification = true,
    ({String url, String? cacheKey})? person,
  }) async {
    final surface = userAlertSurfaceFor(
      lifecycle: WidgetsBinding.instance.lifecycleState,
      relatedOverlayUp: relatedOverlayUp,
    );
    if (surface == UserAlertSurface.osNotification && !allowOsNotification) {
      return;
    }
    switch (surface) {
      case UserAlertSurface.none:
        return;
      case UserAlertSurface.toast:
        // In front only: the OS notification buzzes by itself otherwise.
        AppHaptics.notify();
        // About a person: their avatar, and "Open" when a tap opens it.
        LocalNotification.showInfo(
          userAlertToastText(title: title, body: body),
          duration: _toastDuration,
          onTap: onTap,
          avatarUrl: person?.url,
          avatarCacheKey: person?.cacheKey,
          actionLabel: person != null && onTap != null ? 'Open' : null,
        );
        return;
      case UserAlertSurface.osNotification:
        await LocalNotificationService.showNotification(
          title: title,
          body: body,
          payload: payload,
          id: id,
        );
    }
  }

  /// WebSocket path — app is alive; FCM may be missing.
  static Future<void> maybeShowFromWebsocket(
    AppMessage message, {
    OverlayAlertContext overlay = OverlayAlertContext.none,
    VoidCallback? onTap,
  }) async {
    if (message.channel != AppMessageChannel.websocket) {
      return;
    }
    if (message.silent) {
      return;
    }
    final flat = flattenGameFcmData(message.raw);
    final type = _alertTypeForMessage(message, flat);
    if (!shouldShowUserFacingAlertBanner(type) ||
        suppressAcceptedEchoForAccepter(type, flat)) {
      return;
    }
    final title = message.title ?? flat['title']?.toString() ?? 'Noa';
    final body = message.body ?? flat['body']?.toString() ?? '';
    if (body.trim().isEmpty) {
      return;
    }
    final key = userAlertBannerDedupeKey(type: type, flat: flat);
    if (!claim(key)) {
      return;
    }
    Future<void> show() => _present(
      title: title,
      body: body,
      payload: jsonEncode(message.raw),
      id: notificationIdForKey(key),
      relatedOverlayUp: alertRelatesToOverlay(
        overlay: overlay,
        type: type,
        flat: flat,
      ),
      onTap: onTap,
      // Friend activity is low priority: out of front, the server's own
      // passive push (Android channel `friend_activity`) is the alert.
      allowOsNotification: !FriendActivityFcmTypes.all.contains(type),
      person: userAlertToastPerson(flat),
    );
    if (_dropHatchAlertDuringSetup(type: type, overlay: overlay)) {
      return;
    }
    await show();
  }

  /// FCM foreground path — skip progress noise and WS twins already shown.
  static Future<void> maybeShowFromFcm({
    required String title,
    required String body,
    required Map<String, dynamic> data,
    String? payload,
    OverlayAlertContext overlay = OverlayAlertContext.none,
    VoidCallback? onTap,
  }) async {
    if (body.trim().isEmpty) {
      return;
    }
    final flat = flattenGameFcmData(data);
    final type = flat['type']?.toString() ?? data['type']?.toString();
    // A finished mini-app build gets the app's own "Mini-app ready!" toast
    // (whichever of the push or the live update lands first); a banner as
    // well would show it twice. A failed build keeps its banner.
    if (isMiniappJobFcm(data) &&
        flattenNotificationFcmData(data)['status']?.toString() == 'completed') {
      return;
    }
    if (shouldSuppressForegroundAlertBanner(type) ||
        suppressAcceptedEchoForAccepter(type, flat)) {
      return;
    }
    final key = userAlertBannerDedupeKey(type: type, flat: flat);
    if (type != null && type.isNotEmpty && !claim(key)) {
      return;
    }
    Future<void> show() => _present(
      title: title,
      body: body,
      payload: payload,
      id: type != null && type.isNotEmpty ? notificationIdForKey(key) : null,
      relatedOverlayUp: alertRelatesToOverlay(
        overlay: overlay,
        type: type,
        flat: flat,
      ),
      onTap: onTap,
      allowOsNotification: !FriendActivityFcmTypes.all.contains(type),
      person: userAlertToastPerson(flat),
    );
    if (_dropHatchAlertDuringSetup(type: type, overlay: overlay)) {
      return;
    }
    await show();
  }
}
