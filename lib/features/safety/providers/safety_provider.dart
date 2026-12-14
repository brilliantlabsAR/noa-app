import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/safety_repository.dart';

final _log = Logger('SafetyNotifier');

/// What this account must not see: users it blocked, and NPCs /
/// store programs it reported this session (the server also hides them from
/// the reporter — this hides them at once, before any refresh).
class SafetyState {
  const SafetyState({
    this.blockedUserIds = const {},
    this.hiddenNpcIds = const {},
    this.hiddenProgramIds = const {},
  });

  final Set<String> blockedUserIds;
  final Set<String> hiddenNpcIds;
  final Set<String> hiddenProgramIds;

  /// A map marker / search row / inbox sender that must not show.
  bool hidesUser(String userId) {
    final id = userId.trim();
    return id.isNotEmpty &&
        (blockedUserIds.contains(id) || hiddenNpcIds.contains(id));
  }

  bool hidesProgram(String programId) =>
      hiddenProgramIds.contains(programId.trim());

  SafetyState copyWith({
    Set<String>? blockedUserIds,
    Set<String>? hiddenNpcIds,
    Set<String>? hiddenProgramIds,
  }) => SafetyState(
    blockedUserIds: blockedUserIds ?? this.blockedUserIds,
    hiddenNpcIds: hiddenNpcIds ?? this.hiddenNpcIds,
    hiddenProgramIds: hiddenProgramIds ?? this.hiddenProgramIds,
  );
}

class SafetyNotifier extends Notifier<SafetyState> {
  int _refreshGeneration = 0;

  @override
  SafetyState build() => const SafetyState();

  /// Server truth for the blocked list (login, resume, reconnect). A failure
  /// — including an older backend without the endpoint — keeps what we have.
  Future<void> refreshBlocked() async {
    final run = ++_refreshGeneration;
    try {
      final ids = await ref.read(safetyRepositoryProvider).fetchBlockedIds();
      if (!ref.mounted || run != _refreshGeneration) {
        return;
      }
      if (setEquals(ids, state.blockedUserIds)) {
        return;
      }
      state = state.copyWith(blockedUserIds: ids);
      _log.info('[SAFETY] blocked list: ${ids.length} user(s)');
    } catch (e) {
      _log.fine('[SAFETY] blocked list not refreshed: $e');
    }
  }

  void markBlocked(String userId) {
    final id = userId.trim();
    if (id.isEmpty || state.blockedUserIds.contains(id)) {
      return;
    }
    // A refresh already in flight predates this block.
    _refreshGeneration++;
    state = state.copyWith(blockedUserIds: {...state.blockedUserIds, id});
  }

  void markUnblocked(String userId) {
    final id = userId.trim();
    if (!state.blockedUserIds.contains(id)) {
      return;
    }
    _refreshGeneration++;
    state = state.copyWith(
      blockedUserIds: {...state.blockedUserIds}..remove(id),
    );
  }

  void hideNpc(String npcId) {
    final id = npcId.trim();
    if (id.isEmpty || state.hiddenNpcIds.contains(id)) {
      return;
    }
    state = state.copyWith(hiddenNpcIds: {...state.hiddenNpcIds, id});
  }

  void hideProgram(String programId) {
    final id = programId.trim();
    if (id.isEmpty || state.hiddenProgramIds.contains(id)) {
      return;
    }
    state = state.copyWith(hiddenProgramIds: {...state.hiddenProgramIds, id});
  }
}

final safetyProvider = NotifierProvider<SafetyNotifier, SafetyState>(
  SafetyNotifier.new,
);
