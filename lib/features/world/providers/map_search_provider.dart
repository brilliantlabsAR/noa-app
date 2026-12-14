import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/rate_limit.dart';
import 'package:noa/features/world/providers/friends_list_provider.dart';
import 'package:noa/features/safety/providers/safety_provider.dart';
import 'package:noa/features/world/providers/map_friends_provider.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/core/utils/user_search_ranking.dart';
import 'package:noa/features/world/utils/users_discover_filter.dart';
import 'package:noa/models/friend_search_user.dart';

final _log = Logger('MapSearch');

/// Map camera target + optional user id when several markers share coordinates.
class MapNavPoint {
  final double lat;
  final double lng;
  final String? userId;

  /// A marker to show at this point on Local (the player's own NPC opened
  /// from My NPCs). It may be far from the player, so it is not in the
  /// presence list; it stays until the next tap away, which returns to self.
  final MapNavNpcPin? npcPin;

  /// The player at [userId], for the pin drawn when they are not on the map
  /// yet (a connection's "See Mia on map").
  final String? name;
  final String? avatarUrl;

  const MapNavPoint(
    this.lat,
    this.lng, {
    this.userId,
    this.npcPin,
    this.name,
    this.avatarUrl,
  });
}

/// Player-made NPC drawn by [MapNavPoint.npcPin].
class MapNavNpcPin {
  const MapNavNpcPin({required this.npcId, required this.name, this.imageUrl});

  final String npcId;
  final String name;
  final String? imageUrl;
}

/// State for the friend-search typeahead on the world map.
class MapSearchState {
  final String query;
  final List<FriendSearchUser> results;
  final bool isLoading;
  final String? error;

  const MapSearchState({
    this.query = '',
    this.results = const [],
    this.isLoading = false,
    this.error,
  });

  MapSearchState copyWith({
    String? query,
    List<FriendSearchUser>? results,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) {
    return MapSearchState(
      query: query ?? this.query,
      results: results ?? this.results,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class MapSearchNotifier extends Notifier<MapSearchState> {
  Timer? _debounce;
  int _searchSeq = 0;

  @override
  MapSearchState build() {
    ref.onDispose(() => _debounce?.cancel());

    ref.listen(friendRelationshipOverridesProvider, (_, next) {
      if (state.results.isEmpty) {
        return;
      }
      final patched = applyDiscoverRelationshipOverrides(state.results, next);
      if (_sameSearchResults(state.results, patched)) {
        return;
      }
      state = state.copyWith(results: patched);
    });

    return const MapSearchState();
  }

  bool _sameSearchResults(
    List<FriendSearchUser> previous,
    List<FriendSearchUser> next,
  ) {
    if (previous.length != next.length) {
      return false;
    }
    for (var i = 0; i < previous.length; i++) {
      final a = previous[i];
      final b = next[i];
      if (a.userId != b.userId || a.requestStatus != b.requestStatus) {
        return false;
      }
    }
    return true;
  }

  /// Cached friends (all of them — the friends list has no cap).
  List<FriendSearchUser> _cachedFriends() {
    return ref.read(friendsListProvider).value ?? const [];
  }

  /// Friends matching [query] locally, relationship overrides applied.
  List<FriendSearchUser> _friendMatches(String query) {
    final overrides = ref.read(friendRelationshipOverridesProvider);
    return applyDiscoverRelationshipOverrides(
      filterFriendsByQuery(_cachedFriends(), query),
      overrides,
    );
  }

  /// Friends filter locally from the first letter (starts-with first); at ≥2
  /// chars server results are appended below after the debounce.
  void onQueryChanged(String query) {
    _debounce?.cancel();

    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      // Keep typeahead open with friends list (not blank).
      unawaited(loadInitial());
      return;
    }

    // Drop any in-flight server search for an older query.
    _searchSeq++;
    final friendMatches = _friendMatches(trimmed)
        .take(userSearchResultLimit)
        .toList(growable: false);
    state = state.copyWith(
      query: trimmed,
      results: friendMatches,
      isLoading: false,
      clearError: true,
    );

    if (trimmed.length < 2) {
      return;
    }

    _debounce = Timer(
      const Duration(milliseconds: 200),
      () => unawaited(_search(trimmed)),
    );
  }

  Future<void> _search(String query) async {
    final seq = ++_searchSeq;
    try {
      state = state.copyWith(isLoading: true, clearError: true);
      final users = await ref
          .read(friendServiceProvider)
          .searchGameUsers(query);
      if (seq != _searchSeq || !ref.mounted) {
        return;
      }
      final overrides = ref.read(friendRelationshipOverridesProvider);
      final safety = ref.read(safetyProvider);
      final patched = applyDiscoverRelationshipOverrides(
        users.where((u) => !safety.hidesUser(u.userId)).toList(),
        overrides,
      );
      state = state.copyWith(
        results: mergeFriendAndServerResults(
          friendMatches: _friendMatches(query),
          serverUsers: patched,
          query: query,
        ),
        isLoading: false,
        clearError: true,
      );
    } catch (e, st) {
      _log.fine('Map search failed', e, st);
      if (seq != _searchSeq || !ref.mounted) {
        return;
      }
      if (isRateLimited(e)) {
        // Over the server's search limit: keep the friend matches shown and
        // try this query again once the server allows it.
        state = state.copyWith(isLoading: false);
        _debounce?.cancel();
        _debounce = Timer(rateLimitRetryDelay(e), () {
          if (ref.mounted && state.query == query) {
            unawaited(_search(query));
          }
        });
        return;
      }
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  /// Seed typeahead from the friends list (reuse cache; fetch once if empty).
  Future<void> loadInitial() async {
    _debounce?.cancel();
    _searchSeq++;

    final cached = ref.read(friendsListProvider).value;
    if (cached != null && cached.isNotEmpty) {
      state = MapSearchState(results: cached.take(20).toList(growable: false));
      return;
    }

    state = state.copyWith(
      query: '',
      results: const [],
      isLoading: true,
      clearError: true,
    );
    try {
      final friends = await ref.read(friendsListProvider.future);
      if (!ref.mounted) {
        return;
      }
      // If user already typed while loading, do not clobber search results:
      // put the now-known friend matches on top of them instead.
      final typed = state.query.trim();
      if (typed.isNotEmpty) {
        state = state.copyWith(
          results: mergeFriendAndServerResults(
            friendMatches: _friendMatches(typed),
            serverUsers: state.results,
            query: typed,
          ),
        );
        return;
      }
      state = MapSearchState(
        results: friends.take(20).toList(growable: false),
        isLoading: false,
      );
    } catch (e, st) {
      _log.fine('Friends seed failed', e, st);
      if (!ref.mounted) {
        return;
      }
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  void clearSearch() {
    _debounce?.cancel();
    state = const MapSearchState();
  }
}

final mapSearchProvider = NotifierProvider<MapSearchNotifier, MapSearchState>(
  () => MapSearchNotifier(),
);

/// Notifier that signals a lat/lng for the map to animate to when a search
/// result is tapped. WorldPage listens and calls [consume] after responding.
class MapNavigateNotifier extends Notifier<MapNavPoint?> {
  @override
  MapNavPoint? build() => null;

  void navigateTo(MapNavPoint point) => state = point;

  void consume() => state = null;
}

final mapNavigateProvider = NotifierProvider<MapNavigateNotifier, MapNavPoint?>(
  () => MapNavigateNotifier(),
);

/// Notifier that signals a [FriendSearchUser] to open in a [FriendProfileOverlay]
/// when the user taps a search-result row.
/// [WorldPage] listens and calls [consume] after it has set local state.
class MapProfileTapNotifier extends Notifier<FriendSearchUser?> {
  @override
  FriendSearchUser? build() => null;

  void tap(FriendSearchUser user) => state = user;

  void consume() => state = null;
}

final mapProfileTapProvider =
    NotifierProvider<MapProfileTapNotifier, FriendSearchUser?>(
      () => MapProfileTapNotifier(),
    );
