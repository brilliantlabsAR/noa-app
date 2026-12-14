import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/map_viewport_constants.dart';
import 'package:noa/core/constants/realtime_types.dart';
import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/providers/map_presence_provider.dart';
import 'package:noa/features/world/services/map_ws_requests.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/services/messaging/app_message_deduper.dart';
import 'package:noa/services/messaging/app_message_parser.dart';
import 'package:noa/services/messaging/app_message_type_aliases.dart';

void main() {
  group('MapViewportConstants.viewportFromBbox', () {
    test('maps n/e/w/s to min/max Lat/Lng + zoom', () {
      final viewport = MapViewportConstants.viewportFromBbox(
        n: 40.1,
        e: -73.9,
        w: -74.1,
        s: 39.9,
        zoom: 14.8,
      );
      expect(viewport['minLat'], 39.9);
      expect(viewport['minLng'], -74.1);
      expect(viewport['maxLat'], 40.1);
      expect(viewport['maxLng'], -73.9);
      expect(viewport['zoom'], 14.8);
    });
  });

  group('MapWsRequests', () {
    test('global location uses latitude/longitude', () {
      final payload = MapWsRequests.updateUserLocation(
        mapMode: RealtimeMapModes.global,
        latitude: 1.5,
        longitude: 2.5,
      );
      expect(
        payload[RealtimePayloadKeys.type],
        RealtimeClientTypes.updateUserLocation,
      );
      expect(payload[RealtimePayloadKeys.map], RealtimeMapModes.global);
      expect(payload[RealtimePayloadKeys.location], {
        'latitude': 1.5,
        'longitude': 2.5,
      });
      expect(payload.containsKey('user_id'), isFalse);
      expect(payload.containsKey('userId'), isFalse);
      // Location pushes omit clientRequestId so list responses aren't dropped.
      expect(payload.containsKey(RealtimePayloadKeys.clientRequestId), isFalse);
    });

    test('local location uses latitude/longitude', () {
      final payload = MapWsRequests.updateUserLocation(
        mapMode: RealtimeMapModes.local,
        latitude: 1.5,
        longitude: 2.5,
      );
      expect(payload[RealtimePayloadKeys.location], {
        'latitude': 1.5,
        'longitude': 2.5,
      });
      expect(payload['event'], RealtimeClientTypes.updateUserLocation);
      expect(payload.containsKey(RealtimePayloadKeys.clientRequestId), isFalse);
    });

    test('global users list includes viewport', () {
      final viewport = MapWsRequests.viewportFromNewsBbox(
        n: 1,
        e: 2,
        w: 3,
        s: 4,
        zoom: 5,
      );
      final payload = MapWsRequests.updateUsersListGlobal(
        viewport: viewport,
        latitude: 10,
        longitude: 20,
        clientRequestId: 'list-1',
      );
      expect(
        payload[RealtimePayloadKeys.type],
        RealtimeClientTypes.updateUsersList,
      );
      expect(payload[RealtimePayloadKeys.map], RealtimeMapModes.global);
      expect(payload[RealtimePayloadKeys.viewport], viewport);
    });

    test('local users list carries the NPC placement viewport', () {
      final viewport = MapWsRequests.viewportFromNewsBbox(
        n: 10.001,
        e: 20.001,
        w: 19.999,
        s: 9.999,
        zoom: 16.9,
      );
      final payload = MapWsRequests.updateUsersListLocal(
        viewport: viewport,
        latitude: 10,
        longitude: 20,
        clientRequestId: 'list-2',
      );
      expect(payload[RealtimePayloadKeys.map], RealtimeMapModes.local);
      expect(payload[RealtimePayloadKeys.viewport], viewport);
      // Same key shape as Global; backend validates min < max.
      expect(viewport['minLat']! < viewport['maxLat']!, isTrue);
      expect(viewport['minLng']! < viewport['maxLng']!, isTrue);
    });

    test('HTTP enqueue body omits type, event, and user ids', () {
      final ws = MapWsRequests.updateUsersListGlobal(
        viewport: MapWsRequests.viewportFromNewsBbox(
          n: 1,
          e: 2,
          w: 3,
          s: 4,
          zoom: 5,
        ),
        latitude: 10,
        longitude: 20,
        clientRequestId: 'map-uuid',
      );
      ws['user_id'] = 'should-not-send';
      ws['userId'] = 'should-not-send';
      final body = MapWsRequests.httpEnqueueBody(ws);
      expect(body.containsKey(RealtimePayloadKeys.type), isFalse);
      expect(body.containsKey(RealtimePayloadKeys.event), isFalse);
      expect(body.containsKey('user_id'), isFalse);
      expect(body.containsKey('userId'), isFalse);
      expect(body[RealtimePayloadKeys.map], RealtimeMapModes.global);
      expect(body[RealtimePayloadKeys.clientRequestId], 'map-uuid');
      expect(body[RealtimePayloadKeys.location], {
        'latitude': 10,
        'longitude': 20,
      });
      expect(body[RealtimePayloadKeys.viewport], isNotNull);
    });

    test('HTTP location body keeps map and omits clientRequestId', () {
      final ws = MapWsRequests.updateUserLocation(
        mapMode: RealtimeMapModes.local,
        latitude: 28.5,
        longitude: -80.8,
      );
      final body = MapWsRequests.httpEnqueueBody(ws);
      expect(body[RealtimePayloadKeys.map], RealtimeMapModes.local);
      expect(body.containsKey(RealtimePayloadKeys.clientRequestId), isFalse);
      expect(body.containsKey(RealtimePayloadKeys.event), isFalse);
    });

    test('resolveRealtimeMapMode follows zoom only', () {
      expect(
        resolveRealtimeMapMode(zoomLevel: MapZoomLevel.global),
        RealtimeMapModes.global,
      );
      expect(
        resolveRealtimeMapMode(zoomLevel: MapZoomLevel.local),
        RealtimeMapModes.local,
      );
    });
  });

  group('FriendSearchUser map shape', () {
    test('parses snake_case ids, is_npc, and bio fields', () {
      final user = FriendSearchUser.fromJson({
        'user_id': 'u1',
        'avatar_name': 'Neo',
        'name': 'Neo',
        'is_npc': true,
        'location': {'lat': 1.1, 'long': 2.2},
        'strengths': ['brave', 'kind'],
        'liabilities': ['rash'],
        'essence': 'spark',
        'theme': 'ocean',
        'profile': 'hero',
        'encounters': 3,
      });
      expect(user.userId, 'u1');
      expect(user.username, 'Neo');
      expect(user.isNpc, isTrue);
      expect(user.latitude, 1.1);
      expect(user.longitude, 2.2);
    });

    test('presenceEquals detects field changes', () {
      const a = FriendSearchUser(
        userId: 'u1',
        username: 'A',
        latitude: 1,
        longitude: 2,
      );
      const b = FriendSearchUser(
        userId: 'u1',
        username: 'A',
        latitude: 1,
        longitude: 2,
      );
      const c = FriendSearchUser(
        userId: 'u1',
        username: 'A',
        latitude: 1.5,
        longitude: 2,
      );
      expect(a.presenceEquals(b), isTrue);
      expect(a.presenceEquals(c), isFalse);
    });

    test('cluster reps identity detects challengeCount change only', () {
      const rep = FriendSearchUser(
        userId: 'u1',
        username: 'A',
        latitude: 1,
        longitude: 2,
        avatar: 'https://cdn/a.png?sig=1',
      );
      const resigned = FriendSearchUser(
        userId: 'u1',
        username: 'A',
        latitude: 1,
        longitude: 2,
        avatar: 'https://cdn/a.png?sig=2',
      );
      final nudged = rep.withChallengeCount(2);
      expect(mapClusterRepsIdentityEqual([rep], [resigned]), isTrue);
      expect(mapClusterRepsIdentityEqual([rep], [nudged]), isFalse);
      expect(mapClusterRepsIdentityEqual([rep], const []), isFalse);
    });
  });

  group('AppMessageParser map types', () {
    test('parses global_map_users', () {
      final message = AppMessageParser.parseFromWebSocket({
        RealtimePayloadKeys.type: RealtimeAppMessageTypes.globalMapUsers,
        RealtimePayloadKeys.clientRequestId: 'cr-1',
        'complete': false,
        'batchIndex': 0,
        'users': [
          {'userId': 'a', 'username': 'A', 'latitude': 1.0, 'longitude': 2.0},
        ],
      });
      expect(message, isNotNull);
      expect(message!.type, RealtimeAppMessageTypes.globalMapUsers);
      expect(message.flat[RealtimePayloadKeys.clientRequestId], 'cr-1');
    });

    test('aliases camelCase globalMapUsers → global_map_users', () {
      final message = AppMessageParser.parseFromWebSocket({
        RealtimePayloadKeys.type: RealtimeAppMessageTypes.globalMapUsersCamel,
        RealtimePayloadKeys.clientRequestId: 'cr-camel',
        'users': const <Map<String, dynamic>>[],
      });
      expect(message, isNotNull);
      expect(message!.type, RealtimeAppMessageTypes.globalMapUsers);
    });

    test('parses local placements type', () {
      final message = AppMessageParser.parseFromWebSocket({
        RealtimePayloadKeys.type:
            RealtimeAppMessageTypes.npcDataAndNearbyUsersData,
        'placements': [
          {'user_id': 'npc1', 'avatar_name': 'Guard', 'is_npc': true},
        ],
      });
      expect(message, isNotNull);
      expect(message!.type, RealtimeAppMessageTypes.npcDataAndNearbyUsersData);
    });

    test('parses nested data.placements envelope (local map result)', () {
      final message = AppMessageParser.parseFromWebSocket({
        'type': 'npc_data_and_nearby_users_data',
        'category': 'game',
        'data': {
          'event': 'npc_data_and_nearby_users_data',
          'user_id': 'a1b2c3d4e5f60718293a',
          'clientRequestId': 'req-local-1',
          'placements': [
            {
              'user_id': '358826ec-642f-4453-a43d-0c6da51a5008',
              'username': 'binky',
              'name': 'Binky',
              'avatar_name': 'binky',
              'avatar': 'https://example.com/binky.png',
              'location': {'latitude': 28.5161687, 'longitude': -80.772968},
              'is_npc': true,
            },
          ],
        },
      });
      expect(message, isNotNull);
      expect(message!.type, RealtimeAppMessageTypes.npcDataAndNearbyUsersData);
      expect(message.flat['clientRequestId'], 'req-local-1');
      final placements = message.flat['placements'];
      expect(placements, isA<List>());
      expect((placements as List).length, 1);
      final npc = FriendSearchUser.fromJson(
        (placements.first as Map).cast<String, dynamic>(),
      );
      expect(npc.userId, '358826ec-642f-4453-a43d-0c6da51a5008');
      expect(npc.isNpc, isTrue);
      expect(npc.latitude, closeTo(28.5161687, 1e-7));
      expect(npc.longitude, closeTo(-80.772968, 1e-7));
    });

    test('ignores game.event.queued as non-router ack', () {
      expect(
        isRealtimeControlMessageType(RealtimeAckTypes.gameEventQueued),
        isTrue,
      );
      expect(
        AppMessageParser.parseFromWebSocket({
          RealtimePayloadKeys.type: RealtimeAckTypes.gameEventQueued,
          RealtimePayloadKeys.clientRequestId: 'x',
        }),
        isNull,
      );
    });
  });

  group('AppMessageDeduper map batches', () {
    test('allows same clientRequestId across batchIndex', () {
      final deduper = AppMessageDeduper();
      final first = AppMessageParser.parseFromWebSocket({
        RealtimePayloadKeys.type: RealtimeAppMessageTypes.globalMapUsers,
        RealtimePayloadKeys.clientRequestId: 'same',
        'batchIndex': 0,
        'users': const [],
      })!;
      final second = AppMessageParser.parseFromWebSocket({
        RealtimePayloadKeys.type: RealtimeAppMessageTypes.globalMapUsers,
        RealtimePayloadKeys.clientRequestId: 'same',
        'batchIndex': 1,
        'users': const [],
      })!;
      expect(deduper.shouldProcess(first), isTrue);
      expect(deduper.shouldProcess(second), isTrue);
      expect(deduper.shouldProcess(first), isFalse);
    });

    test('allows local npc + nearby frames for same clientRequestId', () {
      final deduper = AppMessageDeduper();
      final npcs = AppMessageParser.parseFromWebSocket({
        'type': RealtimeAppMessageTypes.npcDataAndNearbyUsersData,
        'category': 'game',
        'data': {
          'event': RealtimeAppMessageTypes.npcDataAndNearbyUsersData,
          'clientRequestId': 'wscat-local-1',
          'placements': [
            {
              'user_id': 'npc-1',
              'username': 'binky',
              'is_npc': true,
              'location': {'latitude': 1.0, 'longitude': 2.0},
            },
          ],
        },
      })!;
      final nearby = AppMessageParser.parseFromWebSocket({
        'type': RealtimeAppMessageTypes.npcDataAndNearbyUsersData,
        'category': 'game',
        'data': {
          'event': RealtimeAppMessageTypes.npcDataAndNearbyUsersData,
          'clientRequestId': 'wscat-local-1',
          'placements': [
            {
              'userId': 'user-1',
              'username': 'alice',
              'is_npc': false,
              'location': {'latitude': 1.1, 'longitude': 2.1},
            },
          ],
        },
      })!;
      expect(deduper.shouldProcess(npcs), isTrue);
      expect(deduper.shouldProcess(nearby), isTrue);
      expect(deduper.shouldProcess(npcs), isFalse);
    });

    test('player_npc_created WS + FCM twins toast once', () {
      final deduper = AppMessageDeduper();
      final ws = AppMessageParser.parseFromWebSocket({
        'type': 'player_npc_created',
        'category': 'game',
        'data': {'npc_name': 'Binky'},
      })!;
      final fcm = AppMessageParser.parseFromFcm({
        'type': 'player_npc_created',
        'category': 'game',
        'npc_name': 'Binky',
      }, messageId: 'fcm-123')!;
      final other = AppMessageParser.parseFromWebSocket({
        'type': 'player_npc_created',
        'category': 'game',
        'data': {'npc_name': 'Sprout'},
      })!;
      expect(deduper.shouldProcess(ws), isTrue);
      expect(deduper.shouldProcess(fcm), isFalse);
      expect(deduper.shouldProcess(other), isTrue);
    });
  });

  group('MapPresenceCluster live shape', () {
    test('parses global cluster cell + representatives', () {
      final cluster = MapPresenceCluster.fromJson({
        'cellId': '114:308:0.25',
        'count': 12,
        'center': {'latitude': 28.504865975, 'longitude': -80.77306096666666},
        'representatives': [
          {
            'userId': 'd4e5f60718293a4b5c6d',
            'username': 'player_one',
            'name': 'Alex',
            'requestStatus': 'accepted',
            'location': {'latitude': 28.5041991, 'longitude': -80.7733569},
            'is_npc': false,
            'isGenesisCompleted': false,
            'rank': 8,
            'growth': 175.47,
          },
        ],
      });
      expect(cluster.cellId, '114:308:0.25');
      expect(cluster.count, 12);
      expect(cluster.latitude, closeTo(28.504865975, 1e-9));
      expect(cluster.representatives, hasLength(1));
      expect(cluster.representatives.first.userId, 'd4e5f60718293a4b5c6d');
      expect(
        cluster.representatives.first.relationship,
        FriendRequestStatus.friends,
      );
    });
  });

  group('Map presence NPC policy', () {
    test('global markers never include is_npc rows', () {
      final rows = [
        const FriendSearchUser(userId: 'u1', username: 'A'),
        const FriendSearchUser(userId: 'npc1', username: 'Binky', isNpc: true),
      ];
      final globalVisible = rows.where((u) => !u.isNpc).toList();
      expect(globalVisible.map((u) => u.userId), ['u1']);
    });

    test('local list payload matches team sample shape', () {
      final bbox = MapViewportConstants.bboxAround(
        lat: 28.503535,
        lng: -80.7726,
      );
      final payload = MapWsRequests.updateUsersListLocal(
        viewport: MapWsRequests.viewportFromNewsBbox(
          n: bbox.n,
          e: bbox.e,
          w: bbox.w,
          s: bbox.s,
          zoom: 16.9,
        ),
        latitude: 28.503535,
        longitude: -80.7726,
        clientRequestId: 'optional',
      );
      expect(payload['event'], RealtimeClientTypes.updateUsersList);
      expect(payload[RealtimePayloadKeys.map], RealtimeMapModes.local);
      expect(payload[RealtimePayloadKeys.location], {
        'latitude': 28.503535,
        'longitude': -80.7726,
      });
    });
  });

  group('Shared user shape', () {
    test('parses nested location + requestStatus (global/local rows)', () {
      final user = FriendSearchUser.fromJson({
        'userId': 'user-id',
        'username': 'alice',
        'name': 'Alice',
        'avatar': 'https://example.com/a.png',
        'avatarName': 'avatar-name',
        'requestStatus': 'accepted',
        'friendRequestId': null,
        'growth': 1200,
        'rank': 15,
        'isGenesisCompleted': true,
        'genesisOnboardingStep': 7,
        'challengeCount': 2,
        'location': {'latitude': 28.51, 'longitude': -80.78},
        'is_npc': false,
      });
      expect(user.userId, 'user-id');
      expect(user.latitude, 28.51);
      expect(user.longitude, -80.78);
      expect(user.relationship, FriendRequestStatus.friends);
      expect(user.isNpc, isFalse);
      expect(user.growth, 1200);
    });

    test('parses local placement snake_case NPC row', () {
      final npc = FriendSearchUser.fromJson({
        'user_id': '358826ec-642f-4453-a43d-0c6da51a5008',
        'username': 'binky',
        'name': 'Binky',
        'avatar_name': 'binky',
        'avatar': 'https://example.com/binky.png',
        'location': {'latitude': 28.5161687, 'longitude': -80.772968},
        'is_npc': true,
      });
      expect(npc.userId, '358826ec-642f-4453-a43d-0c6da51a5008');
      expect(npc.isNpc, isTrue);
      expect(npc.avatarName, 'binky');
      expect(npc.latitude, closeTo(28.5161687, 1e-7));
    });

    test('withRelationship updates wire requestStatus without network', () {
      const base = FriendSearchUser(
        userId: 'u1',
        username: 'alice',
        requestStatus: 'none',
      );
      final next = base.withRelationship(
        FriendRequestStatus.pendingReceived,
        friendRequestId: '12',
        name: 'Alice',
      );
      expect(next.requestStatus, 'pending_received');
      expect(next.friendRequestId, '12');
      expect(next.name, 'Alice');
      expect(next.relationship, FriendRequestStatus.pendingReceived);
    });
  });
}
