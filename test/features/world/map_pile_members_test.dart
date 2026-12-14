import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/features/world/providers/map_pile_members_provider.dart';
import 'package:noa/features/world/services/map_cell_users_repository.dart';
import 'package:noa/models/friend_search_user.dart';

FriendSearchUser _u(String id) => FriendSearchUser(userId: id, username: id);

class _FakeRepo implements MapCellUsersRepository {
  _FakeRepo(this.pages);

  /// cellId → pages (each a list of ids, or an error to throw).
  final Map<String, List<Object>> pages;
  final calls = <String>[];

  @override
  Future<MapCellUsersPage> page(
    String cellId, {
    required int page,
    int pageSize = MapCellUsersPage.defaultPageSize,
  }) async {
    calls.add('$cellId#$page');
    final all = pages[cellId] ?? const [];
    final entry = all[page - 1];
    if (entry is ApiException) {
      throw entry;
    }
    return MapCellUsersPage(
      cellId: cellId,
      count: 0,
      users: [for (final id in entry as List<String>) _u(id)],
      hasNext: page < all.length,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  ProviderContainer containerWith(_FakeRepo repo) {
    final c = ProviderContainer(
      overrides: [mapCellUsersRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(c.dispose);
    return c;
  }

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('page JSON: users parsed, NPCs dropped, next decides hasNext', () {
    final page = MapCellUsersPage.fromJson({
      'cellId': '7:3',
      'count': 31,
      'next': 'https://x/api/game/map/cells/7:3/users/?page=2',
      'previous': null,
      'results': [
        {'user_id': 'a', 'username': 'a'},
        {'user_id': 'npc', 'username': 'n', 'is_npc': true},
      ],
    });
    expect(page.count, 31);
    expect(page.hasNext, isTrue);
    expect(page.users.map((u) => u.userId), ['a']);
    expect(
      MapCellUsersPage.fromJson({'results': <Object>[], 'next': null}).hasNext,
      isFalse,
    );
  });

  test('shows map faces at once, then pages without duplicates', () async {
    final repo = _FakeRepo({
      'c1': [
        ['a', 'b', 'c'],
        ['d'],
      ],
    });
    final c = containerWith(repo);
    final notifier = c.read(mapPileMembersProvider.notifier);
    notifier.open(
      MapPresenceCluster(
        cellId: 'c1',
        count: 4,
        latitude: 0,
        longitude: 0,
        representatives: [_u('a'), _u('b')],
      ),
    );
    expect(c.read(mapPileMembersProvider)!.users.map((u) => u.userId), [
      'a',
      'b',
    ]);
    await settle();
    var state = c.read(mapPileMembersProvider)!;
    expect(state.users.map((u) => u.userId), ['a', 'b', 'c']);
    expect(state.hasMore, isTrue);

    await notifier.loadMore();
    state = c.read(mapPileMembersProvider)!;
    expect(state.users.map((u) => u.userId), ['a', 'b', 'c', 'd']);
    expect(state.hasMore, isFalse);
    expect(repo.calls, ['c1#1', 'c1#2']);
  });

  test('a merged pile pages through each of its cells', () async {
    final repo = _FakeRepo({
      'c1': [
        ['a'],
      ],
      'c2': [
        ['b'],
      ],
    });
    final c = containerWith(repo);
    final notifier = c.read(mapPileMembersProvider.notifier);
    notifier.open(
      MapPresenceCluster(
        cellId: 'c1',
        count: 3,
        latitude: 0,
        longitude: 0,
        memberCellIds: const ['c1', 'c2'],
        knownMembers: [_u('solo')],
      ),
    );
    await settle();
    await notifier.loadMore();
    final state = c.read(mapPileMembersProvider)!;
    expect(state.users.map((u) => u.userId), ['solo', 'a', 'b']);
    expect(state.hasMore, isFalse);
  });

  test('a pile made of solos only never calls the server', () async {
    final repo = _FakeRepo({});
    final c = containerWith(repo);
    c
        .read(mapPileMembersProvider.notifier)
        .open(
          MapPresenceCluster(
            cellId: '${MapPresenceCluster.syntheticCellPrefix}1_2',
            count: 7,
            latitude: 0,
            longitude: 0,
            knownMembers: [for (var i = 0; i < 7; i++) _u('s$i')],
          ),
        );
    await settle();
    final state = c.read(mapPileMembersProvider)!;
    expect(state.users, hasLength(7));
    expect(state.hasMore, isFalse);
    expect(repo.calls, isEmpty);
  });

  test(
    'old build refusal and failures show an error; 400 and 404 are skipped',
    () async {
      final repo = _FakeRepo({
        'gone': [
          ApiException.server(message: 'invalid_cell_id', statusCode: 400),
        ],
        'shrank': [
          ApiException.server(message: 'Invalid page.', statusCode: 404),
        ],
        'c2': [ApiException.server(message: 'boom', statusCode: 500)],
      });
      final c = containerWith(repo);
      final notifier = c.read(mapPileMembersProvider.notifier);
      notifier.open(
        const MapPresenceCluster(
          cellId: 'gone',
          count: 9,
          latitude: 0,
          longitude: 0,
          memberCellIds: ['gone', 'shrank', 'c2'],
        ),
      );
      await settle();
      var state = c.read(mapPileMembersProvider)!;
      expect(state.error, isNull);
      expect(state.hasMore, isTrue);

      // A page past the end (the cell shrank) is skipped too.
      await notifier.loadMore();
      state = c.read(mapPileMembersProvider)!;
      expect(state.error, isNull);
      expect(state.hasMore, isTrue);

      await notifier.loadMore();
      state = c.read(mapPileMembersProvider)!;
      expect(state.error, MapPileMembersError.failed);
      expect(state.loading, isFalse);
    },
  );

  test('closing drops a page that lands late', () async {
    final repo = _FakeRepo({
      'c1': [
        ['a'],
      ],
    });
    final c = containerWith(repo);
    final notifier = c.read(mapPileMembersProvider.notifier);
    notifier.open(
      const MapPresenceCluster(
        cellId: 'c1',
        count: 2,
        latitude: 0,
        longitude: 0,
      ),
    );
    notifier.close();
    await settle();
    expect(c.read(mapPileMembersProvider), isNull);
  });
}
