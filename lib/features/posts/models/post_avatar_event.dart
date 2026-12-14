import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/avatar/models/avatar_event.dart';
import 'package:noa/features/posts/models/post_models.dart';

/// Longest post text the callout over the avatar shows before "…".
const int postCalloutMaxChars = 60;

/// The player's own live post in the callout over their avatar, instead of
/// a map bubble that the big home avatar covers.
///
/// Only a status: with exactly one event that needs the player (an unread
/// chapter), that event owns the callout and the post comes back after;
/// with two or more, the post is a row in the picker.
AvatarEvent? myPostAvatarEvent(Post? mine) {
  if (mine == null) {
    return null;
  }
  final text = mine.text.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (text.isEmpty) {
    return null;
  }
  final chars = text.runes.toList();
  final label = chars.length > postCalloutMaxChars
      ? '${String.fromCharCodes(chars.take(postCalloutMaxChars)).trimRight()}…'
      : text;
  return AvatarEvent(
    kind: AvatarEventKind.post,
    id: mine.id,
    calloutLabel: label,
    title: InteractionConstants.myPostEventTitle,
    subtitle: label,
    needsPlayer: false,
    // The player's side, like their post bubble and chat answers.
    isBlue: true,
  );
}
