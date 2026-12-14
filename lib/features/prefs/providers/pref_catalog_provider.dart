import 'dart:async';

import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/prefs_repository.dart';
import 'package:noa/core/storage/auth_session_store.dart';
import 'package:noa/features/prefs/models/pref_catalog_state.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'pref_catalog_provider.g.dart';

final _log = Logger('PrefCatalog');

/// Single session cache for `GET /api/pref/agents/`.
///
/// Call [ensureLoaded] once after login / restore — not on every settings open.
@Riverpod(keepAlive: true)
class PrefCatalog extends _$PrefCatalog {
  Future<void>? _loadInFlight;

  @override
  Future<PrefCatalogState> build() async {
    return PrefCatalogState.empty;
  }

  /// Fetches the agents catalog if not already [PrefCatalogState.loaded].
  Future<void> ensureLoaded() async {
    if (!AuthSessionStore.isLoggedIn) {
      state = const AsyncData(PrefCatalogState.empty);
      return;
    }

    final current = state.value;
    if (current != null && current.loaded) {
      return;
    }

    final inFlight = _loadInFlight;
    if (inFlight != null) {
      await inFlight;
      return;
    }

    final future = _load();
    _loadInFlight = future;
    try {
      await future;
    } finally {
      if (identical(_loadInFlight, future)) {
        _loadInFlight = null;
      }
    }
  }

  Future<void> _load() async {
    state = const AsyncLoading<PrefCatalogState>();

    state = await AsyncValue.guard(() async {
      final agents = await ref
          .read(prefsRepositoryProvider)
          .fetchAgents(includeInactive: false);

      _log.info('Pref catalog loaded: ${agents.length} agents');

      return PrefCatalogState(agents: agents, loaded: true);
    });
  }

  /// User-initiated retry from settings UI.
  Future<void> refresh() async {
    if (!AuthSessionStore.isLoggedIn) {
      state = const AsyncData(PrefCatalogState.empty);
      return;
    }
    _loadInFlight = null;
    state = const AsyncData(PrefCatalogState.empty);
    await ensureLoaded();
  }

  void clear() {
    _loadInFlight = null;
    state = const AsyncData(PrefCatalogState.empty);
  }
}
