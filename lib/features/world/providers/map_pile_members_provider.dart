import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/features/world/services/map_cell_users_repository.dart';
import 'package:noa/models/friend_search_user.dart';

final _log = Logger('MapPileMembers');

/// Why the "+N" list stopped loading.
enum MapPileMembersError {
  /// 403 `app_update_required`: the server wants a newer build.
  appUpdate,

  /// Any other failure; a retry may work.
  failed,
}

/// The "+N" list of one Global map pile.
class MapPileMembersState {
  const MapPileMembersState({
    required this.pile,
    this.users = const [],
    this.loading = false,
    this.hasMore = false,
    this.error,
  });

  final MapPresenceCluster pile;
  final List<FriendSearchUser> users;
  final bool loading;
  final bool hasMore;
  final MapPileMembersError? error;

  /// People in the pile (the server's count, never fewer than listed).
  int get total => users.length > pile.count ? users.length : pile.count;

  MapPileMembersState copyWith({
    List<FriendSearchUser>? users,
    bool? loading,
    bool? hasMore,
    MapPileMembersError? error,
    bool clearError = false,
  }) {
    return MapPileMembersState(
      pile: pile,
      users: users ?? this.users,
      loading: loading ?? this.loading,
      hasMore: hasMore ?? this.hasMore,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Open pile list; null when closed. Shows the faces already on the map at
/// once, then pages through each server cell behind the pile (a pile the
/// phone merged can span several), skipping people already listed.
class MapPileMembersNotifier extends Notifier<MapPileMembersState?> {
  var _cellIndex = 0;
  var _nextPage = 1;
  var _gen = 0;

  @override
  MapPileMembersState? build() => null;

  /// [withNpcs]: the Local circle's list, where NPCs stand too (Global
  /// draws none, so its piles list people only).
  void open(MapPresenceCluster pile, {bool withNpcs = false}) {
    _gen++;
    _cellIndex = 0;
    _nextPage = 1;
    final known = pile.knownMembers.isNotEmpty
        ? pile.knownMembers
        : pile.representatives;
    state = MapPileMembersState(
      pile: pile,
      users: [
        for (final u in known)
          if ((withNpcs || !u.isNpc) && u.userId.isNotEmpty) u,
      ],
      hasMore: pile.serverCellIds.isNotEmpty,
    );
    loadMore();
  }

  void close() {
    _gen++;
    state = null;
  }

  /// Next page; no-op while loading or when everything is listed.
  Future<void> loadMore() async {
    final current = state;
    if (current == null || current.loading || !current.hasMore) {
      return;
    }
    final cells = current.pile.serverCellIds;
    if (_cellIndex >= cells.length) {
      state = current.copyWith(hasMore: false);
      return;
    }
    final gen = _gen;
    final cellId = cells[_cellIndex];
    state = current.copyWith(loading: true, clearError: true);
    try {
      final page = await ref
          .read(mapCellUsersRepositoryProvider)
          .page(cellId, page: _nextPage);
      if (gen != _gen || state == null) {
        return;
      }
      final seen = {for (final u in state!.users) u.userId};
      final added = [
        for (final u in page.users)
          if (seen.add(u.userId)) u,
      ];
      if (page.hasNext) {
        _nextPage++;
      } else {
        _cellIndex++;
        _nextPage = 1;
      }
      state = state!.copyWith(
        users: [...state!.users, ...added],
        loading: false,
        hasMore: _cellIndex < cells.length,
      );
    } on ApiException catch (e) {
      if (gen != _gen || state == null) {
        return;
      }
      if (e.statusCode == 400 || e.statusCode == 404) {
        // A cell id the server does not know (it moved on), or a page past
        // the end because the cell shrank since the last page: skip it.
        _log.info('cell $cellId refused (${e.errorCode}); skipping');
        _cellIndex++;
        _nextPage = 1;
        state = state!.copyWith(
          loading: false,
          hasMore: _cellIndex < cells.length,
        );
        return;
      }
      state = state!.copyWith(
        loading: false,
        error: e.statusCode == 403 && e.errorCode == 'app_update_required'
            ? MapPileMembersError.appUpdate
            : MapPileMembersError.failed,
      );
    } catch (e) {
      if (gen != _gen || state == null) {
        return;
      }
      _log.warning('cell $cellId page $_nextPage failed: $e');
      state = state!.copyWith(
        loading: false,
        error: MapPileMembersError.failed,
      );
    }
  }
}

final mapPileMembersProvider =
    NotifierProvider<MapPileMembersNotifier, MapPileMembersState?>(
      MapPileMembersNotifier.new,
    );

/// A row of the Local circle's "+N" list was tapped: the map opens that
/// person's card as a tap on them would. Kept apart from the search / Play
/// hub profile tap, which highlights the pin instead.
class MapLocalPileTapNotifier extends Notifier<FriendSearchUser?> {
  @override
  FriendSearchUser? build() => null;

  void tap(FriendSearchUser user) => state = user;

  void consume() => state = null;
}

final mapLocalPileTapProvider =
    NotifierProvider<MapLocalPileTapNotifier, FriendSearchUser?>(
      MapLocalPileTapNotifier.new,
    );
