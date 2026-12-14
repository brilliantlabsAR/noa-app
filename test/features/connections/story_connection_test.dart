import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/connections/models/story_connection.dart';
import 'package:noa/features/connections/providers/story_connection_provider.dart';
import 'package:noa/features/notifications/services/foreground_user_alert_banner.dart';

Map<String, dynamic> _row({
  Map<String, dynamic>? mine,
  Map<String, dynamic>? theirs,
  bool canMessage = true,
}) => {
  'connection_id': 'c0877b68',
  'title': 'Planning family celebrations',
  'connection': 'Both players are planning family celebrations.',
  'message': 'Hello! I was just reflecting…',
  'other_user_id': '695125de',
  'other_avatar_name': 'A little blue man',
  'my_message': mine,
  'their_message': theirs,
  'can_message': canMessage,
  'message_closes_at': '2026-11-11T09:00:00Z',
};

void main() {
  test('detail row: the connection sentence is not taken as a wrapper', () {
    final c = StoryConnection.fromDetailJson(_row());
    expect(c, isNotNull);
    expect(c!.connectionId, 'c0877b68');
    expect(c.connection, 'Both players are planning family celebrations.');
  });

  test('detail wrapped under connection still parses', () {
    final c = StoryConnection.fromDetailJson({'connection': _row()});
    expect(c?.connectionId, 'c0877b68');
  });

  test('parses the card and both messages', () {
    final c = StoryConnection.fromJson(
      _row(
        theirs: {
          'id': 'm1',
          'text': 'Good luck with the celebrations this week!',
          'created_at': '2026-11-04T09:15:07Z',
        },
      ),
    )!;
    expect(c.connectionId, 'c0877b68');
    expect(c.otherName, 'A little blue man');
    expect(c.theirMessage!.text, startsWith('Good luck'));
    expect(c.myMessage, isNull);
    expect(c.canMessage, isTrue);
    expect(StoryConnection.fromJson({'title': 'x'}), isNull);
  });

  test('heard by voice counts as read, like on the server', () {
    expect(StoryConnection.fromJson(_row())!.read, isFalse);
    expect(
      StoryConnection.fromJson({
        ..._row(),
        'voiced_at': '2026-11-12T08:00:00Z',
      })!.read,
      isTrue,
    );
    expect(
      StoryConnection.fromJson({..._row(), 'read_at': '2026-11-12T08:00:00Z'})!
          .read,
      isTrue,
    );
  });

  test('a sent message closes the box', () {
    final c = StoryConnection.fromJson(_row())!;
    final after = c.withMyMessage(
      const ConnectionMessage(id: 'm2', text: 'Thanks!', channel: 'app'),
    );
    expect(after.canMessage, isFalse);
    expect(after.myMessage!.text, 'Thanks!');
  });

  test('connection id comes from the push data or its metadata', () {
    expect(
      StoryConnectionsNotifier.connectionIdFrom({'connection_id': 'a'}),
      'a',
    );
    expect(
      StoryConnectionsNotifier.connectionIdFrom({
        'metadata': {'connection_id': 'b'},
      }),
      'b',
    );
    expect(StoryConnectionsNotifier.connectionIdFrom({}), isNull);
  });

  test('both connection pushes toast in the foreground', () {
    for (final t in StoryConnectionFcmTypes.all) {
      expect(shouldShowUserFacingAlertBanner(t), isTrue, reason: t);
      expect(StoryConnectionFcmTypes.matches(t), isTrue);
    }
    expect(StoryConnectionFcmTypes.matches('story_mode'), isFalse);
  });

  test('push fields: the NPC, its line and the other player\'s pin', () {
    final c = StoryConnection.fromJson({
      ..._row(),
      'delivery': 'npc',
      'npc_line':
          'I found someone for you: Mack. You both keep coming back '
          'to Boxing.',
      'other_avatar_id': 'u/695125de/avatar.png',
      // The phone push sends these two as JSON strings.
      'npc':
          '{"npc_id":"n1","slug":"ember","name":"Ember",'
          '"image_url":"https://x/ember.png","lat":28.5,"long":77.2}',
      'other_location':
          '{"kind":"exact","lat":12.97,"long":77.59,"city_name":"Bengaluru"}',
    })!;
    expect(c.npc!.name, 'Ember');
    expect(c.npc!.imageUrl, 'https://x/ember.png');
    expect(c.npcLine, startsWith('I found someone for you'));
    expect(c.otherAvatarId, 'u/695125de/avatar.png');
    expect(c.otherLocation!.exact, isTrue);
    expect(c.otherLocation!.lat, 12.97);
    expect(c.otherLocation!.cityName, 'Bengaluru');
    expect(c.kind, ConnectionKind.connection);
    expect(c.others, 0);
    expect(
      StoryConnection.fromJson({
        ..._row(),
        'other_avatar_url': 'https://x/mack.png',
      })!.otherAvatarUrl,
      'https://x/mack.png',
    );
    expect(StoryConnection.fromJson({..._row(), 'others': 3})!.others, 3);
  });

  test(
    'routes send npc / other_location as objects; missing ones are null',
    () {
      final c = StoryConnection.fromJson({
        ..._row(),
        'npc': {'npc_id': 'n1', 'name': 'Ember', 'lat': null, 'long': null},
        'other_location': null,
      })!;
      expect(c.npc!.name, 'Ember');
      expect(c.npc!.lat, isNull);
      expect(c.otherLocation, isNull);
      // A sent message keeps the NPC, its line and the pin.
      final after = c.withMyMessage(
        const ConnectionMessage(id: 'm2', text: 'Hi', channel: 'app'),
      );
      expect(after.npc!.name, 'Ember');
    },
  );

  test('city location: no exact spot, city name may be missing', () {
    final c = StoryConnection.fromJson({
      ..._row(),
      'other_location': {'kind': 'city', 'lat': 3.13, 'long': 101.7},
    })!;
    expect(c.otherLocation!.exact, isFalse);
    expect(c.otherLocation!.cityName, isNull);
  });

  test('nearby and same place: kind, thing, place, chapter and hello', () {
    final nearby = StoryConnection.fromJson({
      ..._row(),
      'kind': 'nearby',
      'thing': 'Kuala Lumpur',
      'hello': 'Hi Mia! I am nearby too.',
    })!;
    expect(nearby.kind, ConnectionKind.nearby);
    expect(nearby.thing, 'Kuala Lumpur');
    expect(nearby.hello, startsWith('Hi Mia'));
    final same = StoryConnection.fromJson({
      ..._row(),
      'kind': 'same_place',
      'place_name': 'Bukit Jalil National Stadium',
      'text': 'Today at the stadium…',
    })!;
    expect(same.kind, ConnectionKind.samePlace);
    expect(same.placeName, 'Bukit Jalil National Stadium');
    expect(same.text, 'Today at the stadium…');
    // A sent hello keeps what brought it.
    final after = same.withMyMessage(
      const ConnectionMessage(id: 'm3', text: 'Hi', channel: 'app'),
    );
    expect(after.kind, ConnectionKind.samePlace);
    expect(after.placeName, 'Bukit Jalil National Stadium');
  });
}
