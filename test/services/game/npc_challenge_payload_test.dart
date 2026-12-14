import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/services/map_ws_requests.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/services/game/npc_challenge_payload.dart';

InboxNotification _row(Map<String, dynamic>? payload) {
  return InboxNotification(
    id: 'n1',
    userId: 'u1',
    title: 'Binky',
    body: 'challenges you. Answer from where you are',
    payload: payload == null ? null : jsonEncode(payload),
    createdAt: '2026-10-04T10:00:00Z',
    updatedAt: '2026-10-04T10:00:00Z',
  );
}

void main() {
  group('isNpcChallengePayload', () {
    test('accepts native bool (socket / inbox)', () {
      expect(isNpcChallengePayload({'challenge': true}), isTrue);
    });

    test('accepts FCM string in any case', () {
      expect(isNpcChallengePayload({'challenge': 'true'}), isTrue);
      expect(isNpcChallengePayload({'challenge': 'True'}), isTrue);
    });

    test('plain map invite is not a challenge', () {
      expect(isNpcChallengePayload({'profile_slug': 'binky'}), isFalse);
      expect(isNpcChallengePayload({'challenge': 'false'}), isFalse);
    });
  });

  group('isNpcChallengeRow', () {
    test('challenge row is a challenge', () {
      expect(isNpcChallengeRow(_row({'challenge': true})), isTrue);
    });

    test('saved walk-past invite is not (needs reach)', () {
      expect(isNpcChallengeRow(_row({'profile_slug': 'binky'})), isFalse);
    });

    test('missing or bad payload is not', () {
      expect(isNpcChallengeRow(_row(null)), isFalse);
      expect(
        isNpcChallengeRow(_row({'challenge': true}).copyWith(payload: '{')),
        isFalse,
      );
    });
  });

  group('npcChallengeExpiresAt', () {
    test('parses server isoformat with microseconds and +00:00', () {
      final at = npcChallengeExpiresAt({
        'challenge': 'true',
        'expires_at': '2026-10-04T10:31:12.345678+00:00',
      });
      expect(at, isNotNull);
      expect(at!.toUtc(), DateTime.utc(2026, 10, 4, 10, 31, 12, 345, 678));
    });

    test('ignores expires_at on a non-challenge payload', () {
      expect(
        npcChallengeExpiresAt({'expires_at': '2026-10-04T10:31:12+00:00'}),
        isNull,
      );
    });

    test('bad or missing expires_at is null', () {
      expect(npcChallengeExpiresAt({'challenge': true}), isNull);
      expect(
        npcChallengeExpiresAt({'challenge': true, 'expires_at': 'soon'}),
        isNull,
      );
    });
  });

  group('withNpcChallengeExpiry', () {
    test('past expires_at makes the row expired and inactive', () {
      final past = DateTime.now().toUtc().subtract(const Duration(minutes: 1));
      final n = withNpcChallengeExpiry(
        _row({'challenge': true, 'expires_at': past.toIso8601String()}),
      );
      expect(n.isExpired, isTrue);
      expect(n.isActive, isFalse);
    });

    test('future expires_at keeps the row active', () {
      final future = DateTime.now().toUtc().add(const Duration(minutes: 30));
      final n = withNpcChallengeExpiry(
        _row({'challenge': 'true', 'expires_at': future.toIso8601String()}),
      );
      expect(n.isExpired, isFalse);
      expect(n.isActive, isTrue);
    });

    test('map invite and malformed payloads are unchanged', () {
      final invite = _row({'profile_slug': 'binky'});
      expect(withNpcChallengeExpiry(invite), same(invite));
      final none = _row(null);
      expect(withNpcChallengeExpiry(none), same(none));
      final bad = _row(null).copyWith(payload: '{not json');
      expect(withNpcChallengeExpiry(bad), same(bad));
    });
  });

  group('MapWsRequests.activityFinished', () {
    test('socket payload carries type, trigger, location and id', () {
      final p = MapWsRequests.activityFinished(
        trigger: 'capture',
        clientRequestId: 'act_1',
        latitude: 28.5,
        longitude: 77.2,
      );
      expect(p['type'], 'activity.finished');
      expect(p['event'], 'activity.finished');
      expect(p['trigger'], 'capture');
      expect(p['location'], {'latitude': 28.5, 'longitude': 77.2});
      expect(p['clientRequestId'], 'act_1');
    });

    test('no fix omits location; HTTP body drops type and event', () {
      final p = MapWsRequests.activityFinished(
        trigger: 'conversation',
        clientRequestId: 'act_2',
      );
      expect(p.containsKey('location'), isFalse);
      final body = MapWsRequests.httpEnqueueBody(p);
      expect(body.containsKey('type'), isFalse);
      expect(body.containsKey('event'), isFalse);
      expect(body['trigger'], 'conversation');
    });
  });
}
