import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/features/avatar/genesis/genesis_inbox.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/world/providers/map_presence_provider.dart';

/// One-time post-hatch coach: "+" (Play). The "Characters" spotlight that
/// followed is retired (no system NPCs on the map); its seen flag stays, as
/// it still marks the end of this first-run window.
@immutable
class CharactersCoachState {
  const CharactersCoachState({
    this.hydrated = false,
    this.seen = false,
    this.playSeen = false,
  });

  final bool hydrated;
  final bool seen;

  /// The "+" coach was tapped through.
  final bool playSeen;

  /// This first-run window is still open.
  bool get wanted => hydrated && !seen;

  /// "+" coach still to come. Only inside the same first-run window as
  /// Characters, so accounts that already finished it are not interrupted.
  bool get wantsPlay => wanted && !playSeen;

  CharactersCoachState copyWith({bool? seen, bool? playSeen}) {
    return CharactersCoachState(
      hydrated: hydrated,
      seen: seen ?? this.seen,
      playSeen: playSeen ?? this.playSeen,
    );
  }
}

class CharactersCoachNotifier extends Notifier<CharactersCoachState> {
  static final _log = Logger('CharactersCoachNotifier');

  String? _userId;

  /// Second Local presence ask after naming, if the first brought no NPC.
  Timer? _npcRetryTimer;
  static const _npcRetryDelay = Duration(seconds: 3);

  @override
  CharactersCoachState build() {
    ref.onDispose(() {
      _npcRetryTimer?.cancel();
      _npcRetryTimer = null;
    });
    // The server has no NPCs for us until the creature hatches, and nothing
    // re-asks for the Local map while the player stands still (location push
    // needs 30 m) — the coach only came after an app restart. Ask again the
    // moment naming completes.
    ref.listen<bool?>(
      profileProvider.select(
        (p) => p.value == null ? null : profileGenesisNamingComplete(p.value),
      ),
      (previous, next) {
        if (previous == false && next == true) {
          _refreshLocalNpcsAfterNaming();
        }
      },
    );
    ref.listen<String?>(appStateManagerProvider.select((s) => s.userId), (
      previous,
      next,
    ) {
      if (previous != next) {
        // A naming refresh queued for the last account must not fire now.
        _npcRetryTimer?.cancel();
        _npcRetryTimer = null;
        state = _readForUser(next);
      }
    });
    return _readForUser(
      ref.read(appStateManagerProvider.select((s) => s.userId)),
    );
  }

  void _refreshLocalNpcsAfterNaming() {
    _log.info('[CHARACTERS_COACH] naming complete — asking for Local NPCs');
    // mapPresenceProvider does not depend on this provider, so reading it
    // here cannot form a dependency cycle.
    unawaited(ref.read(mapPresenceProvider.notifier).refreshAfterPvpEvent());
    _npcRetryTimer?.cancel();
    _npcRetryTimer = Timer(_npcRetryDelay, () {
      _npcRetryTimer = null;
      if (!ref.mounted) {
        return;
      }
      // Global never carries NPCs; a forced Global refresh there is harmless.
      final hasNpc = ref.read(mapPresenceProvider).users.any((u) => u.isNpc);
      if (hasNpc) {
        return;
      }
      _log.info('[CHARACTERS_COACH] still no Local NPC — asking once more');
      unawaited(ref.read(mapPresenceProvider.notifier).refreshAfterPvpEvent());
    });
  }

  CharactersCoachState _readForUser(String? userId) {
    _userId = (userId == null || userId.isEmpty) ? null : userId;
    final uid = _userId;
    if (uid == null) {
      return const CharactersCoachState();
    }
    final storage = AppStorage.instance;
    final seen =
        storage.getString('${StorageKeys.charactersCoachSeenPrefix}$uid') ==
        '1';
    final playSeen =
        storage.getString('${StorageKeys.playCoachSeenPrefix}$uid') == '1';
    return CharactersCoachState(hydrated: true, seen: seen, playSeen: playSeen);
  }

  /// A named, onboarded account on a fresh install: the first run happened
  /// on another install, so neither post-hatch coach is news. Called where
  /// the post-tab tours make the same call (same rule, same moment); the
  /// flags only live in local storage, so without this both spotlights came
  /// back after every reinstall.
  void skipForReturningAccount() {
    if (!state.wanted && !state.wantsPlay) {
      return;
    }
    _log.info(
      '[CHARACTERS_COACH] returning onboarded account — Play + Characters '
      'coaches skipped',
    );
    markPlaySeen();
    markSeen();
  }

  /// The "+" coach was tapped through — never show it again for this user.
  void markPlaySeen() {
    final uid = _userId;
    if (uid == null || state.playSeen) {
      return;
    }
    _log.info('[PLAY_COACH] seen');
    state = state.copyWith(playSeen: true);
    unawaited(
      AppStorage.instance.setString(
        '${StorageKeys.playCoachSeenPrefix}$uid',
        '1',
      ),
    );
  }

  /// The coach was tapped through — never show it again for this user.
  void markSeen() {
    final uid = _userId;
    if (uid == null || state.seen) {
      return;
    }
    _log.info('[CHARACTERS_COACH] seen');
    state = state.copyWith(seen: true);
    unawaited(
      AppStorage.instance.setString(
        '${StorageKeys.charactersCoachSeenPrefix}$uid',
        '1',
      ),
    );
  }
}

final charactersCoachProvider =
    NotifierProvider<CharactersCoachNotifier, CharactersCoachState>(
      CharactersCoachNotifier.new,
    );
