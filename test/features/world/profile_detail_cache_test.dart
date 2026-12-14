import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/services/friend_relationship_applier.dart';
import 'package:noa/features/world/services/profile_detail_cache.dart';
import 'package:noa/models/friend_search_user.dart';

void main() {
  final t0 = DateTime(2026, 11, 30, 12);
  late DateTime clock;
  late DateTime savedLiveWrite;

  setUp(() {
    clock = t0;
    ProfileDetailCache.now = () => clock;
    ProfileDetailCache.clear();
    savedLiveWrite = FriendRelationshipApplier.lastLiveWriteAt;
    FriendRelationshipApplier.lastLiveWriteAt = DateTime(2000);
  });

  tearDown(() {
    ProfileDetailCache.now = DateTime.now;
    ProfileDetailCache.clear();
    FriendRelationshipApplier.lastLiveWriteAt = savedLiveWrite;
  });

  const user = FriendSearchUser(userId: 'u1', username: 'u1');

  test('reopening within the time limit reuses the read', () {
    ProfileDetailCache.put(
      user,
      t0,
      startedInSession: ProfileDetailCache.session,
    );
    clock = t0.add(const Duration(seconds: 29));
    final hit = ProfileDetailCache.fresh('u1');
    expect(hit?.user.userId, 'u1');
    expect(hit?.fetchedAt, t0);
  });

  test('after the time limit it asks the server again', () {
    ProfileDetailCache.put(
      user,
      t0,
      startedInSession: ProfileDetailCache.session,
    );
    clock = t0.add(ProfileDetailCache.ttl);
    expect(ProfileDetailCache.fresh('u1'), isNull);
  });

  test('a live friend change after the read drops it', () {
    ProfileDetailCache.put(
      user,
      t0,
      startedInSession: ProfileDetailCache.session,
    );
    FriendRelationshipApplier.lastLiveWriteAt = t0.add(
      const Duration(seconds: 1),
    );
    clock = t0.add(const Duration(seconds: 2));
    expect(ProfileDetailCache.fresh('u1'), isNull);
  });

  test('waving (invalidate) and logout (clear) drop it', () {
    ProfileDetailCache.put(
      user,
      t0,
      startedInSession: ProfileDetailCache.session,
    );
    ProfileDetailCache.invalidate('u1');
    expect(ProfileDetailCache.fresh('u1'), isNull);

    ProfileDetailCache.put(
      user,
      t0,
      startedInSession: ProfileDetailCache.session,
    );
    ProfileDetailCache.clear();
    expect(ProfileDetailCache.fresh('u1'), isNull);
  });

  test('a read started before a wave is not saved; a later one is', () {
    clock = t0.add(const Duration(seconds: 1));
    ProfileDetailCache.invalidate('u1');
    ProfileDetailCache.put(
      user,
      t0,
      startedInSession: ProfileDetailCache.session,
    );
    expect(ProfileDetailCache.fresh('u1'), isNull);
    ProfileDetailCache.put(
      user,
      t0.add(const Duration(seconds: 2)),
      startedInSession: ProfileDetailCache.session,
    );
    expect(ProfileDetailCache.fresh('u1'), isNotNull);
  });

  test('other players are not affected', () {
    ProfileDetailCache.put(
      user,
      t0,
      startedInSession: ProfileDetailCache.session,
    );
    expect(ProfileDetailCache.fresh('u2'), isNull);
    expect(ProfileDetailCache.fresh('u1'), isNotNull);
  });

  test('a read that finishes after logout is not saved', () {
    final before = ProfileDetailCache.session;
    ProfileDetailCache.clear();
    ProfileDetailCache.put(user, t0, startedInSession: before);
    expect(ProfileDetailCache.fresh('u1'), isNull);
  });

  test('expired reads are cleared out as new ones are saved', () {
    for (var i = 0; i < 70; i++) {
      ProfileDetailCache.put(
        FriendSearchUser(userId: 'old$i', username: 'old$i'),
        t0,
        startedInSession: ProfileDetailCache.session,
      );
    }
    clock = t0.add(ProfileDetailCache.ttl);
    ProfileDetailCache.put(
      user,
      clock,
      startedInSession: ProfileDetailCache.session,
    );
    expect(ProfileDetailCache.fresh('u1'), isNotNull);
    expect(ProfileDetailCache.fresh('old0'), isNull);
  });
}
