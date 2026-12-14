import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/avatar/models/avatar_event.dart';
import 'package:noa/features/daily_chapter/models/world_chapter.dart';

/// The daily chapter's entry in the callout over the avatar, the way Story
/// Mode's chapter waited there: shown while the newest
/// chapter has not been opened on this phone, gone once it is read.
AvatarEvent? worldChapterAvatarEvent(WorldChapter? latest, String? seenId) {
  if (latest == null || latest.chapterId == seenId) {
    return null;
  }
  final title = latest.title.trim();
  return AvatarEvent(
    kind: AvatarEventKind.chapter,
    calloutLabel: InteractionConstants.worldChapterCallout,
    title: InteractionConstants.worldChapterEventTitle,
    subtitle: title.isEmpty ? 'A new chapter of the world' : title,
    needsPlayer: true,
  );
}
