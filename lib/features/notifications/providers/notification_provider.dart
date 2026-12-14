import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/notifications_repository.dart';
import 'package:noa/core/storage/auth_session_store.dart';
import 'package:noa/features/notifications/services/notification_parser.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/models/records/notification_variant.dart';
import 'package:noa/services/game/npc_challenge_payload.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'notification_provider.g.dart';

/// REST mutations for notifications — backend exposes mark-read only.
class NotificationService {
  NotificationService(this._repository);

  final NotificationsRepository _repository;
  final _log = Logger('NotificationService');

  /// `PATCH` [ApiEndpoints.notificationMarkRead].
  Future<void> markAsRead(String id) async {
    if (isSyntheticNotificationId(id)) {
      return;
    }
    try {
      await _repository.markAsRead(id);
    } catch (e) {
      _log.warning('Failed to mark notification as read (retrying): $e');
      try {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        await _repository.markAsRead(id);
      } catch (e2) {
        _log.warning('Failed to mark notification as read after retry: $e2');
      }
    }
  }
}

@Riverpod(keepAlive: true)
NotificationService notificationService(Ref ref) {
  return NotificationService(ref.read(notificationsRepositoryProvider));
}

class NotificationsListState {
  final List<InboxNotification> items;

  const NotificationsListState({this.items = const []});

  NotificationsListState copyWith({List<InboxNotification>? items}) {
    return NotificationsListState(items: items ?? this.items);
  }
}

/// Session-local in-app notification rows fed by WS / FCM only — there is no
/// inbox screen and no `GET /api/notifications/`; game and chat flows read
/// [items] for challenge / invite state.
@Riverpod(keepAlive: true)
class NotificationsList extends _$NotificationsList {
  static final _log = Logger('NotificationsList');

  /// Saved invites are reloaded from REST at most this often by a map tap;
  /// live invites arrive over the socket in between.
  static const Duration _inviteRestoreTtl = Duration(minutes: 10);

  /// When [restoreGameInvites] last succeeded; null = never / stale.
  DateTime? _invitesRestoredAt;

  @override
  NotificationsListState build() {
    _invitesRestoredAt = null;
    if (!AuthSessionStore.isLoggedIn) {
      return const NotificationsListState();
    }
    return const NotificationsListState();
  }

  /// Insert or update one notification from an FCM data payload.
  void upsertFromFcm(InboxNotification incoming) {
    final notification = withNpcChallengeExpiry(incoming);
    // container.read: LocallyDismissed also touches this notifier — avoid Ref cycle.
    final dismissed = ref.container.read(locallyDismissedNotificationsProvider);
    if (dismissed.contains(notification.id)) {
      return;
    }
    // Blank title+body synths only produce empty home bubbles — drop them.
    if (!notification.hasDisplayableBubbleContent) {
      return;
    }
    if (!notification.dismissed && notification.isActive) {
      final existing = state.items.indexWhere((n) => n.id == notification.id);
      final next = List<InboxNotification>.from(state.items);
      if (existing >= 0) {
        next[existing] = notification;
      } else {
        next.insert(0, notification);
      }
      state = state.copyWith(items: next);
    }
  }

  /// Rows only live for this app session (WS / FCM), but the server keeps
  /// saved game invites. After a restart the map can still show an NPC's
  /// invite badge with no row here — this reloads just those invites (with
  /// their text and avatar). Other saved rows are left alone.
  /// True while the last [restoreGameInvites] is recent enough that a map tap
  /// can trust the in-memory list (no REST round trip, ~1 s).
  bool get gameInvitesFresh {
    final at = _invitesRestoredAt;
    return at != null && DateTime.now().difference(at) < _inviteRestoreTtl;
  }

  /// Next map tap reloads saved invites (app resumed: pushes may have landed
  /// while the socket was down).
  void markGameInvitesStale() {
    _invitesRestoredAt = null;
  }

  Future<int> restoreGameInvites() async {
    if (!AuthSessionStore.isLoggedIn) {
      return 0;
    }
    final rows = await ref.read(notificationsRepositoryProvider).listUnread();
    var restored = 0;
    for (final n in parseNotificationRows(rows)) {
      // Real NPC invites only. Saved "too far" refusals, round results and
      // errors carry the NPC's profile_slug too, and a map tap read them as
      // its invite (wrong Y/N text, no image).
      final variant = NotificationVariant.parse(n);
      if (variant is! EncounterVariant || !variant.isNpcInvite) {
        continue;
      }
      final before = state.items.length;
      upsertFromFcm(n);
      if (state.items.length > before) {
        restored++;
      }
    }
    _log.info(
      '[INVITE_RESTORE] ${rows.length} saved row(s), $restored invite(s) restored',
    );
    _invitesRestoredAt = DateTime.now();
    return restored;
  }

  void removeLocal(String id) {
    if (id.isEmpty) {
      return;
    }
    if (!state.items.any((n) => n.id == id)) {
      return;
    }
    state = state.copyWith(
      items: state.items.where((n) => n.id != id).toList(),
    );
  }
}

@Riverpod(keepAlive: true)
class LocallyDismissedNotifications extends _$LocallyDismissedNotifications {
  @override
  Set<String> build() => const {};

  /// Optimistic UI removal only. Pair with [acknowledgeInboxNotification] for API sync.
  void localDismiss(String id) {
    if (id.isEmpty) {
      return;
    }
    state = {...state, id};
    ref.read(notificationsListProvider.notifier).removeLocal(id);
  }
}
