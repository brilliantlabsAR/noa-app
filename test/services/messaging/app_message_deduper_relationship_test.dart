import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/services/messaging/app_message.dart';
import 'package:noa/services/messaging/app_message_deduper.dart';
import 'package:noa/services/messaging/app_message_parser.dart';

/// Same envelope as noaapi users/services.py `_send_relationship_event`:
/// WS only, silent, no request id — only the other user's row.
AppMessage _relationship(String type, String otherUserId) {
  return AppMessageParser.parseFromWebSocket({
    'userId': '42',
    'type': type,
    'category': 'social',
    'silent': true,
    'data': {
      'event': type,
      'user': {'userId': otherUserId, 'requestStatus': 'none'},
    },
  })!;
}

void main() {
  test('friend_removed / user_blocked for different users all apply', () {
    final deduper = AppMessageDeduper();
    expect(
      deduper.shouldProcess(_relationship(InboxFcmTypes.friendRemoved, 'a')),
      isTrue,
    );
    expect(
      deduper.shouldProcess(_relationship(InboxFcmTypes.friendRemoved, 'b')),
      isTrue,
    );
    expect(
      deduper.shouldProcess(_relationship(InboxFcmTypes.userBlocked, 'a')),
      isTrue,
    );
    // Re-friended, then removed again: still a new event.
    expect(
      deduper.shouldProcess(_relationship(InboxFcmTypes.friendRemoved, 'a')),
      isTrue,
    );
  });

  test('every map.users.changed nudge applies (no id to tell them apart)', () {
    final deduper = AppMessageDeduper();
    AppMessage nudge() => AppMessageParser.parseFromWebSocket({
      'type': 'map.users.changed',
      'data': {'map': 'local'},
    })!;
    final first = nudge();
    expect(first.flat['map'], 'local');
    expect(deduper.shouldProcess(first), isTrue);
    expect(deduper.shouldProcess(nudge()), isTrue);
  });
}
