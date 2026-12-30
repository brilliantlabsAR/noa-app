import 'package:flutter/foundation.dart';
import 'package:noa/models/friend_search_user.dart';

/// A flow that can wait on the callout over the avatar's head.
enum AvatarEventKind { namePrompt, evolution, chapter, pvp, liveNotes, post }

/// One thing waiting for the player over the avatar: what the callout says
/// when it is the only one, and how its row reads in the centre picker.
@immutable
class AvatarEvent {
  const AvatarEvent({
    required this.kind,
    required this.calloutLabel,
    required this.title,
    required this.subtitle,
    required this.needsPlayer,
    this.isBlue = false,
    this.id = '',
    this.opponent,
  });

  final AvatarEventKind kind;

  /// Tells events of one kind apart (a PvP match: the opponent's user id).
  /// Empty for kinds that only ever have one event.
  final String id;

  /// Picker row avatar (a PvP opponent). Null → text-only row.
  final FriendSearchUser? opponent;

  /// The event's own callout text ("Evolution\nfailed").
  final String calloutLabel;

  /// Picker row: short upper-case name ("EVOLUTION").
  final String title;

  /// Picker row: one line saying what waits.
  final String subtitle;

  /// False for a status that only waits ("Evolving…").
  final bool needsPlayer;

  /// Blue (answer-side) bubble — a finished evolution.
  final bool isBlue;

  @override
  bool operator ==(Object other) {
    return other is AvatarEvent &&
        other.kind == kind &&
        other.calloutLabel == calloutLabel &&
        other.title == title &&
        other.subtitle == subtitle &&
        other.needsPlayer == needsPlayer &&
        other.isBlue == isBlue &&
        other.id == id &&
        other.opponent?.userId == opponent?.userId &&
        other.opponent?.avatarCacheKey == opponent?.avatarCacheKey;
  }

  @override
  int get hashCode => Object.hash(
    kind,
    calloutLabel,
    title,
    subtitle,
    needsPlayer,
    isBlue,
    id,
    opponent?.userId,
  );
}

/// What the callout over the avatar does for a list of events.
@immutable
class AvatarCallout {
  const AvatarCallout.single(AvatarEvent this.event) : choices = const [];
  const AvatarCallout.picker(this.choices) : event = null;

  /// Set when one event owns the callout: its own text, tap opens it.
  final AvatarEvent? event;

  /// Set when the player chooses: general text, tap opens the centre list.
  final List<AvatarEvent> choices;

  bool get isPicker => event == null;
}

/// No events → no callout. Two or more that need the player → the player
/// chooses. Otherwise one event owns the callout: the one that needs the
/// player, else the first status that only waits.
AvatarCallout? avatarCalloutFor(List<AvatarEvent> events) {
  if (events.isEmpty) {
    return null;
  }
  final needPlayer = events.where((e) => e.needsPlayer).toList();
  if (needPlayer.length >= 2) {
    // Statuses that only wait stay reachable from the list, after the rest.
    return AvatarCallout.picker([
      ...needPlayer,
      ...events.where((e) => !e.needsPlayer),
    ]);
  }
  return AvatarCallout.single(
    needPlayer.isNotEmpty ? needPlayer.first : events.first,
  );
}
