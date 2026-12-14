import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/notifications/services/foreground_user_alert_banner.dart';
import 'package:noa/features/notifications/services/notification_parser.dart';
import 'package:noa/services/messaging/app_message.dart';
import 'package:noa/services/messaging/app_message_deduper.dart';
import 'package:noa/services/messaging/app_message_parser.dart';
import 'package:noa/services/messaging/app_message_router.dart';
import 'package:noa/services/messaging/friend_activity_alert.dart';

/// Push data: every value is a string, flat at the top level.
Map<String, dynamic> _push(String type, String id, [Map<String, String>? x]) {
  return {
    'type': type,
    'category': FriendActivityFcmTypes.category,
    'id': id,
    'actor_user_id': 'sara',
    'actor_name': 'Sara',
    'title': 'Sara leveled up!',
    'body': 'Sara reached level 7.',
    ...?x,
  };
}

/// Socket envelope with the same data nested under `data` (real types).
AppMessage _socket(String type, String id, [Map<String, dynamic>? x]) {
  return AppMessageParser.parseFromWebSocket({
    'type': type,
    'title': 'Sara leveled up!',
    'body': 'Sara reached level 7.',
    'data': {
      'type': type,
      'category': FriendActivityFcmTypes.category,
      'id': id,
      'actor_user_id': 'sara',
      'new_level': 7,
      ...?x,
    },
  })!;
}

void main() {
  group('FriendActivityAlert', () {
    test('level-up opens the actor card', () {
      final alert = FriendActivityAlert.fromFlat(
        _push(FriendActivityFcmTypes.levelUp, 'a1'),
      )!;
      expect(alert.id, 'a1');
      expect(alert.cardUserId, 'sara');
    });

    test('PvP result opens the winner card', () {
      final alert = FriendActivityAlert.fromFlat(
        _push(FriendActivityFcmTypes.pvpResult, 'a2', {
          'winner_id': 'alex',
          'loser_id': 'uma',
        }),
      )!;
      expect(alert.cardUserId, 'alex');
    });

    test('leaderboard rank change is retired: dropped, no toast', () {
      final push = AppMessageParser.parseFromFcm(
        _push(FriendActivityFcmTypes.leaderboardRankChange, 'a3', {
          'board': 'global',
        }),
        messageId: 'fcm-lb',
      )!;
      expect(isRetiredAppMessage(push), isTrue);
      expect(
        isRetiredAppMessage(
          _socket(FriendActivityFcmTypes.leaderboardRankChange, 'a3b'),
        ),
        isTrue,
      );
      expect(
        shouldShowUserFacingAlertBanner(
          FriendActivityFcmTypes.leaderboardRankChange,
        ),
        isFalse,
      );
    });

    test('live friend activity types are not retired', () {
      expect(
        isRetiredAppMessage(_socket(FriendActivityFcmTypes.levelUp, 'a5')),
        isFalse,
      );
      expect(
        isRetiredAppMessage(_socket(FriendActivityFcmTypes.pvpResult, 'a6')),
        isFalse,
      );
    });

    test('reads the nested socket data', () {
      final alert = FriendActivityAlert.fromFlat(
        _socket(FriendActivityFcmTypes.levelUp, 'a4').flat,
      )!;
      expect(alert.id, 'a4');
      expect(alert.cardUserId, 'sara');
    });

    test('no id or another type is not an alert', () {
      final noId = _push(FriendActivityFcmTypes.levelUp, '')..remove('id');
      expect(FriendActivityAlert.fromFlat(noId), isNull);
      expect(
        FriendActivityAlert.fromFlat({'type': 'friend_request', 'id': 'x'}),
        isNull,
      );
    });
  });

  group('friend activity dedupe', () {
    test('push and socket of one alert route once', () {
      final deduper = AppMessageDeduper();
      final push = AppMessageParser.parseFromFcm(
        _push(FriendActivityFcmTypes.levelUp, 'same'),
        messageId: 'fcm-1',
      )!;
      final socket = _socket(FriendActivityFcmTypes.levelUp, 'same');
      expect(deduper.shouldProcess(socket), isTrue);
      expect(deduper.shouldProcess(push), isFalse);
    });

    test('two alerts of the same type both route', () {
      final deduper = AppMessageDeduper();
      expect(
        deduper.shouldProcess(_socket(FriendActivityFcmTypes.levelUp, 'one')),
        isTrue,
      );
      expect(
        deduper.shouldProcess(_socket(FriendActivityFcmTypes.levelUp, 'two')),
        isTrue,
      );
    });

    test('toast key differs per alert id', () {
      final a = userAlertBannerDedupeKey(
        type: FriendActivityFcmTypes.levelUp,
        flat: _push(FriendActivityFcmTypes.levelUp, 'one'),
      );
      final b = userAlertBannerDedupeKey(
        type: FriendActivityFcmTypes.levelUp,
        flat: _push(FriendActivityFcmTypes.levelUp, 'two'),
      );
      expect(a, isNot(b));
    });
  });

  test('level-up and PvP result toast from the socket', () {
    for (final type in [
      FriendActivityFcmTypes.levelUp,
      FriendActivityFcmTypes.pvpResult,
    ]) {
      expect(shouldShowUserFacingAlertBanner(type), isTrue, reason: type);
    }
  });

  test('never an inbox row', () {
    for (final type in FriendActivityFcmTypes.all) {
      expect(
        shouldUpsertInboxFromFcm(_push(type, 'id-$type')),
        isFalse,
        reason: type,
      );
    }
  });
}
