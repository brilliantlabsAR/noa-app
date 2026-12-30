import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/world/services/friend_service.dart';

final _log = Logger('NpcCreatorName');

/// Name of the player who made an NPC, by their user id. Null when they have
/// no name or can't be read (blocked, deleted, offline): the card then shows
/// no creator.
final npcCreatorNameProvider = FutureProvider.autoDispose
    .family<String?, String>((ref, creatorId) async {
      try {
        final user = await ref
            .read(friendServiceProvider)
            .fetchDiscoverUser(creatorId);
        final name = user.name?.trim() ?? '';
        return name.isEmpty ? null : name;
      } catch (e) {
        _log.fine('creator $creatorId not read: $e');
        return null;
      }
    });
