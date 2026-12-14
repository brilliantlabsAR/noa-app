import 'dart:convert';

/// One message on a connection (`my_message` / `their_message`).
class ConnectionMessage {
  const ConnectionMessage({
    required this.id,
    required this.text,
    this.createdAt,
    this.channel,
  });

  final String id;
  final String text;
  final DateTime? createdAt;

  /// `app` (typed) or `voice` (said to Noa).
  final String? channel;

  static ConnectionMessage? fromJson(Object? json) {
    if (json is! Map) {
      return null;
    }
    final text = _str(json['text']);
    if (text == null) {
      return null;
    }
    return ConnectionMessage(
      id: _str(json['id']) ?? '',
      text: text,
      createdAt: DateTime.tryParse(_str(json['created_at']) ?? ''),
      channel: _str(json['channel']),
    );
  }
}

/// The freed NPC that brings a connection (`npc` on the push / row): the
/// player's own freed shadow, else the other player's, else the newest any
/// player freed. [lat]/[long] are null once its pin is retired.
class ConnectionNpc {
  const ConnectionNpc({
    required this.name,
    this.npcId,
    this.slug,
    this.imageUrl,
    this.lat,
    this.long,
  });

  final String name;
  final String? npcId;
  final String? slug;
  final String? imageUrl;
  final double? lat;
  final double? long;

  static ConnectionNpc? fromJson(Object? raw) {
    final json = _map(raw);
    final name = json == null ? null : _str(json['name']);
    if (json == null || name == null) {
      return null;
    }
    return ConnectionNpc(
      name: name,
      npcId: _str(json['npc_id']),
      slug: _str(json['slug']),
      imageUrl: _str(json['image_url']),
      lat: _double(json['lat']),
      long: _double(json['long']),
    );
  }
}

/// Where the other player is (`other_location`), as precisely as the map
/// shows them to this player: their stored spot for a friend sharing
/// location, else the centre of the ~5 km cell the Global map uses. Null
/// (sharing off, no position, a block) hides "See on map".
class ConnectionLocation {
  const ConnectionLocation({
    required this.exact,
    required this.lat,
    required this.long,
    this.cityName,
  });

  /// `kind: exact`; false is `city`.
  final bool exact;
  final double lat;
  final double long;

  /// From their address; null when unknown or far from their position.
  final String? cityName;

  static ConnectionLocation? fromJson(Object? raw) {
    final json = _map(raw);
    final lat = json == null ? null : _double(json['lat']);
    final long = json == null ? null : _double(json['long']);
    if (lat == null || long == null) {
      return null;
    }
    return ConnectionLocation(
      exact: _str(json!['kind']) == 'exact',
      lat: lat,
      long: long,
      cityName: _str(json['city_name']),
    );
  }
}

/// What brought a connection (`kind`).
enum ConnectionKind {
  /// The daily match over a shared thing.
  connection,

  /// Meet in person: both near each other now (`player_nearby`).
  nearby,

  /// Same place, same time: both at one named place (`same_place`).
  samePlace;

  static ConnectionKind fromRaw(String? raw) => switch (raw) {
    'nearby' => nearby,
    'same_place' => samePlace,
    _ => connection,
  };
}

/// A connection from `GET /api/game/connections/<id>/` or the
/// `story_connection` push: what two players share, the line a freed NPC
/// tells this player, and the one message each way.
class StoryConnection {
  const StoryConnection({
    required this.connectionId,
    this.title,
    this.connection,
    this.message,
    this.otherUserId,
    this.otherAvatarName,
    this.myMessage,
    this.theirMessage,
    this.canMessage = false,
    this.messageClosesAt,
    this.npc,
    this.npcLine,
    this.otherAvatarId,
    this.otherLocation,
    this.others = 0,
    this.otherAvatarUrl,
    this.read = false,
    this.kind = ConnectionKind.connection,
    this.thing,
    this.placeName,
    this.text,
    this.hello,
  });

  final String connectionId;
  final String? title;

  /// What the two players share.
  final String? connection;

  /// Noa's opening for this player.
  final String? message;
  final String? otherUserId;
  final String? otherAvatarName;
  final ConnectionMessage? myMessage;
  final ConnectionMessage? theirMessage;

  /// Show the text box only while true (read, not yet sent, open, no block).
  final bool canMessage;
  final DateTime? messageClosesAt;

  /// The freed NPC telling it; null when none exists (the push title is then
  /// "A shadow").
  final ConnectionNpc? npc;

  /// What the NPC says, read aloud with on-device TTS (no audio is sent).
  final String? npcLine;
  final String? otherAvatarId;

  /// "See Mia on map"; null hides it.
  final ConnectionLocation? otherLocation;

  /// How many more players share [title] (0 when nobody else does).
  final int others;

  /// The other player's picture, signed (~1 h); cache by [otherAvatarId].
  final String? otherAvatarUrl;

  /// Opened or heard at least once (`read_at` or `voiced_at` set), the
  /// same rule the server uses.
  final bool read;

  final ConnectionKind kind;

  /// The shared thing behind a nearby / same-place one ("Kuala Lumpur").
  final String? thing;

  /// Same place only: where both were ("Bukit Jalil National Stadium").
  final String? placeName;

  /// Same place only: its short chapter.
  final String? text;

  /// The one-tap hello for a nearby / same-place one, sent as the message.
  final String? hello;

  /// Waiting on the player: never opened, or their message came in and
  /// the player can still answer it. Drives the dot on 👾.
  bool get needsPlayer =>
      !read || (theirMessage != null && myMessage == null && canMessage);

  String get otherName => otherAvatarName ?? 'another player';

  StoryConnection withMyMessage(ConnectionMessage sent) {
    return StoryConnection(
      connectionId: connectionId,
      title: title,
      connection: connection,
      message: message,
      otherUserId: otherUserId,
      otherAvatarName: otherAvatarName,
      myMessage: sent,
      theirMessage: theirMessage,
      canMessage: false,
      messageClosesAt: messageClosesAt,
      npc: npc,
      npcLine: npcLine,
      otherAvatarId: otherAvatarId,
      otherLocation: otherLocation,
      others: others,
      otherAvatarUrl: otherAvatarUrl,
      read: read,
      kind: kind,
      thing: thing,
      placeName: placeName,
      text: text,
      hello: hello,
    );
  }

  /// `GET connections/{id}/`: the row itself, or wrapped in an object under
  /// `connection`. On the row, `connection` is the sentence, not a wrapper.
  static StoryConnection? fromDetailJson(Map<String, dynamic> data) {
    final wrapped = data['connection'];
    return fromJson(wrapped is Map ? wrapped : data);
  }

  static StoryConnection? fromJson(Object? json) {
    if (json is! Map) {
      return null;
    }
    final id = _str(json['connection_id']);
    if (id == null) {
      return null;
    }
    return StoryConnection(
      connectionId: id,
      title: _str(json['title']),
      connection: _str(json['connection']),
      message: _str(json['message']),
      otherUserId: _str(json['other_user_id']),
      otherAvatarName: _str(json['other_avatar_name']),
      myMessage: ConnectionMessage.fromJson(json['my_message']),
      theirMessage: ConnectionMessage.fromJson(json['their_message']),
      canMessage: json['can_message'] == true,
      messageClosesAt: DateTime.tryParse(_str(json['message_closes_at']) ?? ''),
      npc: ConnectionNpc.fromJson(json['npc']),
      npcLine: _str(json['npc_line']),
      otherAvatarId: _str(json['other_avatar_id']),
      otherLocation: ConnectionLocation.fromJson(json['other_location']),
      others: _double(json['others'])?.toInt() ?? 0,
      otherAvatarUrl: _str(json['other_avatar_url']),
      read: _str(json['read_at']) != null || _str(json['voiced_at']) != null,
      kind: ConnectionKind.fromRaw(_str(json['kind'])),
      thing: _str(json['thing']),
      placeName: _str(json['place_name']),
      text: _str(json['text']),
      hello: _str(json['hello']),
    );
  }
}

/// An object field, or the JSON string the phone push delivers it as.
Map<String, dynamic>? _map(Object? raw) {
  Object? value = raw;
  if (value is String && value.trim().startsWith('{')) {
    try {
      value = jsonDecode(value);
    } catch (_) {
      return null;
    }
  }
  return value is Map ? value.cast<String, dynamic>() : null;
}

double? _double(Object? v) {
  if (v is num) {
    return v.toDouble();
  }
  return double.tryParse(v?.toString() ?? '');
}

String? _str(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}
