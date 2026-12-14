import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/repositories/friends_repository.dart';
import 'package:noa/core/utils/shell_tab_navigation.dart';
import 'package:noa/features/connections/models/story_connection.dart';
import 'package:noa/features/connections/services/connections_repository.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/features/safety/providers/safety_provider.dart';
import 'package:noa/features/world/providers/map_friends_provider.dart';
import 'package:noa/features/world/providers/map_marker_ui_provider.dart';
import 'package:noa/features/world/providers/friends_list_provider.dart';
import 'package:noa/features/world/providers/map_search_provider.dart';
import 'package:noa/features/world/services/friend_relationship_applier.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

final _log = Logger('StoryConnections');

/// The Play hub's Connections list (last 30 days), read on every open.
final storyConnectionListProvider =
    FutureProvider.autoDispose<List<StoryConnection>>(
      (ref) => ref.watch(connectionsRepositoryProvider).list(),
    );

/// Refusals after which the server's state moved on (sent elsewhere, closed,
/// blocked, not read yet): re-read what it allows now.
const _staleCodes = {
  'connection_already_sent',
  'connection_expired',
  'connection_blocked',
  'connection_not_read',
};

/// A connection a freed NPC brings (`story_connection` push), told in the
/// shared NPC talk overlay and read aloud: the other player (card, add
/// friend, fly to their NPC pin) and the one message each way. Never a Noa
/// session.
class StoryConnectionsNotifier extends Notifier<void> {
  /// The connection on screen, and what its reply box shows.
  StoryConnection? _open;
  String? _avatarUrl;
  String? _error;
  bool _sending = false;

  int _tapGen = 0;

  /// Players asked from a connection this run: Add friend goes away.
  final Set<String> _askedIds = {};

  /// The connection whose other player's card was opened from it (the card
  /// opens over the connection, which stays open under it).
  String? _cardOpenedFrom;

  @override
  void build() {
    // A flow started from that card (Challenge, a PvP, Talk) or a block ends
    // the connection, as when the card used to close it on opening: it must
    // not come back up after the fight, nor stay open on a blocked player.
    ref.listen<ActiveOverlayKind>(activeOverlayKindProvider, (_, next) {
      final takesOver = switch (next) {
        ActiveOverlayKind.encounter ||
        ActiveOverlayKind.genesis ||
        ActiveOverlayKind.wizard ||
        ActiveOverlayKind.evolution => true,
        _ => false,
      };
      final id = _cardOpenedFrom;
      if (takesOver && id != null && _isOnScreen(id)) {
        _closeAfterCard();
      }
    });
    // Back from their card: what was done there (Add friend) shows here.
    ref.listen(mapMarkerUiProvider.select((s) => s.openProfile), (prev, next) {
      final id = _cardOpenedFrom;
      if (prev != null && next == null && id != null && _isOnScreen(id)) {
        _refresh();
      }
    });
    ref.listen<Set<String>>(safetyProvider.select((s) => s.blockedUserIds), (
      _,
      blocked,
    ) {
      final c = _open;
      final other = c?.otherUserId;
      if (c != null &&
          other != null &&
          blocked.contains(other) &&
          _isOnScreen(c.connectionId)) {
        _closeAfterCard();
      }
    });
  }

  void _closeAfterCard() {
    final id = _cardOpenedFrom ?? _open?.connectionId;
    _cardOpenedFrom = null;
    // Not inside the listener: the overlay kind can be re-read mid-build.
    scheduleMicrotask(() {
      if (ref.mounted && id != null && _isOnScreen(id)) {
        ref.read(npcTalkProvider.notifier).dismiss();
      }
    });
  }

  /// Push tap: the NPC tells it at once from the push data, then the read
  /// (which marks it read and allows the message) fills in the rest.
  Future<void> openFromTap(Map<String, dynamic> flat) async {
    final id = connectionIdFrom(flat);
    if (id == null) {
      _log.warning('connection tap without connection_id');
      return;
    }
    final metadata = flat['metadata'];
    final data = metadata is Map
        ? {...flat, ...metadata.cast<String, dynamic>()}
        : flat;
    // A newer tap (or a close) makes this read stale.
    final tap = ++_tapGen;
    final before = ref.read(npcTalkProvider);
    _avatarUrl = null;
    _error = null;
    _sending = false;
    final fromPush = StoryConnection.fromJson(data);
    var shown = false;
    if (fromPush != null && _line(fromPush).isNotEmpty) {
      _open = fromPush;
      ref.read(npcTalkProvider.notifier).open(_talk(fromPush));
      shown = true;
    }
    try {
      final full = await ref.read(connectionsRepositoryProvider).fetch(id);
      if (!ref.mounted || tap != _tapGen) {
        return;
      }
      if (shown) {
        // Shown from the push: fill it in only while it is still on screen.
        if (!_isOnScreen(id)) {
          return;
        }
        _open = full;
        _refresh();
      } else {
        // Never open over whatever the player moved to (or after a close)
        // while the read was out.
        final now = ref.read(npcTalkProvider);
        if (now.tick != before.tick || !identical(now.talk, before.talk)) {
          return;
        }
        _open = full;
        ref.read(npcTalkProvider.notifier).open(_talk(full));
      }
      unawaited(_loadAvatar(full));
      // The read marked it read: the Play hub row (and 👾's dot) update.
      ref.invalidate(storyConnectionListProvider);
    } catch (e) {
      _log.info('connection read failed: $e');
      if (!shown && tap == _tapGen) {
        LocalNotification.showError("Couldn't open this connection.");
      }
    }
  }

  /// The other player's reply arrived (`story_connection_message`): show it
  /// on the open connection. Shown only; nobody reads it out.
  Future<void> onMessage(Map<String, dynamic> flat) async {
    final id = connectionIdFrom(flat);
    if (id == null || _open?.connectionId != id || !_isOnScreen(id)) {
      return;
    }
    try {
      final full = await ref.read(connectionsRepositoryProvider).fetch(id);
      if (!ref.mounted || !_isOnScreen(id)) {
        return;
      }
      _open = full;
      _refresh();
    } catch (e) {
      _log.fine('connection re-read failed: $e');
    }
  }

  NpcTalk _talk(StoryConnection c) {
    final mine = c.myMessage?.text;
    return NpcTalk(
      id: c.connectionId,
      speaker: NpcTalkSpeaker(
        name: c.npc?.name ?? 'A shadow',
        imageUrl: c.npc?.imageUrl,
        cacheKey: c.npc?.npcId,
      ),
      header: _header(c),
      message: _line(c),
      footer: _footer(c),
      contact: c.otherUserId == null
          ? null
          : NpcTalkContact(
              name: c.otherName,
              avatarUrl: c.otherAvatarUrl ?? _avatarUrl,
              avatarCacheKey: c.otherAvatarId,
              onTap: () => _openProfile(c),
              actions: [
                // Nearby / same place: the hello is the one message, one tap.
                if (_canHello(c))
                  NpcTalkAction(
                    label: 'Say hello',
                    primary: true,
                    onTap: () => unawaited(_send(c.connectionId, c.hello!)),
                  ),
                // Only to someone not already a friend (or asked).
                if (!_isFriendOrAsked(c.otherUserId!))
                  NpcTalkAction(
                    label: 'Add friend',
                    primary: !_canHello(c),
                    onTap: () => unawaited(_addFriend(c)),
                  ),
                if (c.otherLocation != null)
                  NpcTalkAction(
                    // The name is beside it on the card; repeating it here
                    // left no room for the name itself ("Flu…").
                    label: 'See on map',
                    onTap: () => unawaited(_showOnMap(c)),
                  ),
              ],
            ),
      reply: NpcTalkReply(
        // One message each way: say so before the player writes it.
        hint: c.theirMessage == null
            ? 'Send ${c.otherName} one message…'
            : 'Send ${c.otherName} one reply…',
        note: mine == null ? null : 'One message each way.',
        sentFirst: _sentFirst(c),
        canSend: c.canMessage && mine == null,
        sending: _sending,
        sent: mine,
        received: c.theirMessage?.text,
        error: _error,
        onSend: (text) => _send(c.connectionId, text),
      ),
    );
  }

  /// What the NPC says (spoken and shown). Never `message`: that is the old
  /// Noa card text, written to the player and repeating the line.
  /// Same place adds its short chapter after the line, read aloud with it.
  static String _line(StoryConnection c) {
    final line = c.npcLine ?? c.connection ?? '';
    final chapter = c.kind == ConnectionKind.samePlace ? c.text : null;
    if (chapter == null || chapter == line) {
      return line;
    }
    return line.isEmpty ? chapter : '$line\n\n$chapter';
  }

  /// What brought it, above the bubble: "Nearby", or "Same place, same time
  /// · Bukit Jalil National Stadium". A daily connection has none.
  static String? _header(StoryConnection c) => switch (c.kind) {
    ConnectionKind.connection => null,
    ConnectionKind.nearby => 'Nearby',
    ConnectionKind.samePlace =>
      c.placeName == null
          ? 'Same place, same time'
          : 'Same place, same time · ${c.placeName}',
  };

  /// The one-tap hello: only while the one message is still unsent.
  static bool _canHello(StoryConnection c) =>
      c.hello != null && c.canMessage && c.myMessage == null;

  /// The player's message was written before theirs (shown first). Without
  /// both times, theirs stays first, as before.
  static bool _sentFirst(StoryConnection c) {
    final mine = c.myMessage?.createdAt;
    final theirs = c.theirMessage?.createdAt;
    if (mine == null || theirs == null) {
      return false;
    }
    return mine.isBefore(theirs);
  }

  /// The shared thing, and how many more share it ("Boxing · 3 more people
  /// share this").
  static String? _footer(StoryConnection c) {
    final title = (c.title ?? c.thing)?.trim() ?? '';
    final more = c.others <= 0
        ? ''
        : (c.others == 1
              ? '1 more person shares this'
              : '${c.others} more people share this');
    final parts = [title, more].where((p) => p.isNotEmpty).toList();
    return parts.isEmpty ? null : parts.join(' · ');
  }

  bool _isOnScreen(String id) => ref.read(npcTalkProvider).talk?.id == id;

  void _refresh() {
    final c = _open;
    if (c != null) {
      ref.read(npcTalkProvider.notifier).update(_talk(c));
    }
  }

  /// Only for payloads without `other_avatar_url` (older ones): read the
  /// other player's picture from their profile.
  Future<void> _loadAvatar(StoryConnection c) async {
    final userId = c.otherUserId;
    if (userId == null || c.otherAvatarUrl != null) {
      return;
    }
    try {
      final user = await ref
          .read(friendsRepositoryProvider)
          .fetchDiscoverUser(userId);
      if (!ref.mounted || _open?.connectionId != c.connectionId) {
        return;
      }
      _avatarUrl = user.avatar;
      _refresh();
    } catch (e) {
      _log.fine('connection profile read failed: $e');
    }
  }

  /// Sends the one message; true when sent. A refusal keeps the text in the
  /// box with the server's reason.
  Future<bool> _send(String connectionId, String text) async {
    if (_sending) {
      return false;
    }
    _sending = true;
    _error = null;
    _refresh();
    try {
      final sent = await ref
          .read(connectionsRepositoryProvider)
          .sendMessage(connectionId: connectionId, text: text);
      final open = _open;
      if (open != null && open.connectionId == connectionId) {
        _open = open.withMyMessage(sent);
      }
      return true;
    } on ApiException catch (e) {
      _log.info('connection message refused code=${e.errorCode}');
      _error = e.message.trim().isEmpty
          ? 'This message cannot be sent.'
          : e.message.trim();
      if (_staleCodes.contains(e.errorCode)) {
        unawaited(onMessage({'connection_id': connectionId}));
      }
      return false;
    } catch (e) {
      _log.warning('connection message failed: $e');
      _error = "Couldn't send. Try again.";
      return false;
    } finally {
      _sending = false;
      if (ref.mounted) {
        _refresh();
      }
    }
  }

  /// The other player's card (Add friend, Challenge, their NPCs).
  void _openProfile(StoryConnection c) {
    final userId = c.otherUserId;
    if (userId == null) {
      return;
    }
    // Their card opens over the connection, which stays open under it: the
    // card's ✕ is back on the connection, not the map.
    _cardOpenedFrom = c.connectionId;
    ref
        .read(mapMarkerUiProvider.notifier)
        .openFriendCard(
          userId: userId,
          name: c.otherName,
          avatarUrl: c.otherAvatarUrl ?? _avatarUrl,
        );
  }

  /// Already a friend, or asked from this card this run.
  bool _isFriendOrAsked(String userId) {
    if (_askedIds.contains(userId)) {
      return true;
    }
    // Asked or accepted from their card (opened over this connection).
    final now = ref.read(friendRelationshipOverridesProvider)[userId];
    if (now == FriendRequestStatus.pendingSent ||
        now == FriendRequestStatus.friends) {
      return true;
    }
    final friends = ref.read(friendsListProvider).value ?? const [];
    return friends.any((f) => f.userId == userId);
  }

  /// Same path as the friend card's Connect: [FriendService], the shared
  /// relationship update, and its failure wording.
  Future<void> _addFriend(StoryConnection c) async {
    final userId = c.otherUserId;
    if (userId == null || _askedIds.contains(userId)) {
      return;
    }
    _askedIds.add(userId);
    try {
      final sentId =
          (await ref.read(friendServiceProvider).sendFriendRequest(userId))
              .trim();
      FriendRelationshipApplier.apply(
        ref,
        userId: userId,
        status: FriendRequestStatus.pendingSent,
        friendRequestId: sentId.isEmpty ? null : sentId,
      );
      LocalNotification.showSuccess('Friend request sent to ${c.otherName}.');
    } catch (e) {
      _log.info('connection friend request failed: $e');
      final alreadyFriends = e is FriendServiceException && e.statusCode == 409;
      if (alreadyFriends) {
        unawaited(ref.read(friendsListProvider.notifier).reload());
        LocalNotification.showInfo(friendRequestFailureMessage(e));
      } else {
        _askedIds.remove(userId);
        LocalNotification.showError(friendRequestFailureMessage(e));
      }
    }
    if (ref.mounted) {
      _refresh();
    }
  }

  /// Fly the map to the other player, the way friend search does: their
  /// exact spot for a friend sharing location, else the ~5 km cell the map
  /// already shows them in. Drawn with their name and picture when they are
  /// not on the map yet.
  Future<void> _showOnMap(StoryConnection c) async {
    final at = c.otherLocation;
    if (at == null) {
      return;
    }
    final navigate = ref.read(mapNavigateProvider.notifier);
    final point = MapNavPoint(
      at.lat,
      at.long,
      userId: c.otherUserId,
      name: c.otherName,
      avatarUrl: c.otherAvatarUrl ?? _avatarUrl,
    );
    ref.read(npcTalkProvider.notifier).dismiss();
    await ensureShellTab(ref.read, ShellTab.home);
    // Closing the talk overlay recentres the map on the player on the next
    // frame; the fly goes after it so it is not pulled back (as the friend
    // card's "See on map").
    SchedulerBinding.instance.addPostFrameCallback((_) {
      navigate.navigateTo(point);
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  static String? connectionIdFrom(Map<String, dynamic> flat) {
    final metadata = flat['metadata'];
    final raw =
        flat['connection_id'] ??
        (metadata is Map ? metadata['connection_id'] : null);
    final id = raw?.toString().trim() ?? '';
    return id.isEmpty ? null : id;
  }
}

final storyConnectionsProvider =
    NotifierProvider<StoryConnectionsNotifier, void>(
      StoryConnectionsNotifier.new,
    );
