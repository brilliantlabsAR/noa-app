import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/daily_chapter/models/world_chapter.dart';
import 'package:noa/features/daily_chapter/services/world_chapter_repository.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/widgets/local_notification_overlay.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/utils/shell_tab_navigation.dart';

final _log = Logger('WorldChapter');

/// How a chapter is read in the shared overlay, like old Story Mode's
/// reading: the scene picture, the title, the text fading in line by line
/// and read aloud (header mute). Nothing to answer.
NpcTalk worldChapterTalk(
  WorldChapter chapter, {
  List<WorldChapter> earlier = const [],
}) {
  return NpcTalk(
    id: 'world_chapter:${chapter.chapterId}',
    speaker: NpcTalkSpeaker(name: chapter.title),
    message: chapter.text,
    // Above the picture: each chapter reads as one group under its heading.
    header: _heading(chapter),
    // Past chapters above, oldest first: scroll up to reread, as in Story
    // Mode.
    earlier: [
      for (final past in earlier.reversed)
        NpcTalkEarlier(
          title: past.title,
          text: past.text,
          header: _heading(past),
        ),
    ],
    // Today's goal, so the teaser is something to do, not only a mood line.
    footer: worldChapterGoal(chapter),
    pictureUrl: chapter.imageUrl,
    pictureCacheKey: 'world_chapter:${chapter.chapterId}',
    lineFade: true,
    // Nothing to answer: end on a button, not only the X.
    doneLabel: 'Got it',
  );
}

/// "Today's goal: free a shadow" from the teaser's goal; null without one.
String? worldChapterGoal(WorldChapter chapter) {
  final goal = switch (chapter.teaserGoal) {
    'shadow_freed' => 'free a shadow',
    'advice_given' => 'help someone with advice',
    'connection' => 'meet someone new',
    _ => null,
  };
  if (goal == null) {
    return null;
  }
  return chapter.teaserRewardFirst
      ? "Today's goal: $goal · the first one is remembered"
      : "Today's goal: $goal";
}

/// The chapter's date only: no number, so a new player never feels they
/// missed most of the story.
String? _heading(WorldChapter chapter) {
  final raw = chapter.date?.trim() ?? '';
  if (raw.isEmpty) {
    return null;
  }
  // The server's `YYYY-MM-DD` as "Sunday, 8 Nov"; anything else as sent.
  final day = DateTime.tryParse(raw);
  return day == null ? raw : DateFormat('EEEE, d MMM').format(day);
}

/// The newest chapter (null: none yet), for the callout over the avatar
/// while it has not been read.
final worldChapterLatestProvider = FutureProvider.autoDispose<WorldChapter?>(
  (ref) => ref.watch(worldChapterRepositoryProvider).fetchLatest(),
);

/// The newest chapter id the player has opened on this phone (null: none).
class WorldChapterSeenNotifier extends Notifier<String?> {
  @override
  String? build() {
    try {
      return AppStorage.instance.getString(StorageKeys.worldChapterSeenId);
    } catch (_) {
      return null;
    }
  }

  void markSeen(String chapterId) {
    if (state == chapterId) {
      return;
    }
    state = chapterId;
    try {
      unawaited(
        AppStorage.instance.setString(
          StorageKeys.worldChapterSeenId,
          chapterId,
        ),
      );
    } catch (_) {
      // Storage not ready: the dot may come back once.
    }
  }
}

final worldChapterSeenProvider =
    NotifierProvider<WorldChapterSeenNotifier, String?>(
      WorldChapterSeenNotifier.new,
    );

/// Opens the daily world chapter from its `world_chapter` push, or from the
/// callout over the avatar when the push was missed.
class WorldChapterNotifier extends Notifier<void> {
  int _tapGen = 0;

  @override
  void build() {}

  /// The callout over the avatar: the newest chapter, earlier ones above it.
  /// The callout already holds the chapter, so it opens at once (a tap that
  /// waited on the reads did nothing for seconds); earlier ones are added
  /// when they load.
  Future<void> openLatest() async {
    final cached = ref.read(worldChapterLatestProvider).value;
    if (cached == null) {
      return openFromTap(const {});
    }
    final tap = ++_tapGen;
    final talk = ref.read(npcTalkProvider.notifier);
    talk.open(worldChapterTalk(cached));
    ref.read(worldChapterSeenProvider.notifier).markSeen(cached.chapterId);
    try {
      final recent = await ref
          .read(worldChapterRepositoryProvider)
          .fetchRecent();
      if (!ref.mounted || tap != _tapGen) {
        return;
      }
      final earlier = [
        for (final past in recent)
          if (past.chapterId != cached.chapterId) past,
      ];
      if (earlier.isNotEmpty) {
        // Ignored once the player has closed it.
        talk.update(worldChapterTalk(cached, earlier: earlier));
      }
    } catch (e) {
      _log.fine('world/chapters failed: $e');
    }
  }

  /// Push tap: read the latest from the route (the push's image link may
  /// have expired); the push data is the fallback.
  Future<void> openFromTap(Map<String, dynamic> flat) async {
    final metadata = flat['metadata'];
    final data = metadata is Map
        ? {...flat, ...metadata.cast<String, dynamic>()}
        : flat;
    final fromPush = WorldChapter.fromJson(data);
    // A newer tap, or the player moving on (another talk, a close, an
    // encounter) while the reads are out, makes this one stale.
    final tap = ++_tapGen;
    final before = ref.read(npcTalkProvider);
    bool stale() {
      final now = ref.read(npcTalkProvider);
      return !ref.mounted ||
          tap != _tapGen ||
          now.tick != before.tick ||
          !identical(now.talk, before.talk) ||
          ref.read(encounterControllerProvider).status !=
              EncounterStatus.idle ||
          // Left Home while it loaded (MiniApps): never open over it.
          !isShellTabShown(ref.read, ShellTab.home);
    }

    WorldChapter? chapter;
    try {
      chapter = await ref.read(worldChapterRepositoryProvider).fetchLatest();
    } catch (e) {
      _log.info('world/chapters/latest failed: $e');
    }
    if (stale()) {
      return;
    }
    // A tap on an older chapter's push keeps that chapter (without its
    // possibly expired picture).
    if (chapter == null ||
        (fromPush != null && fromPush.chapterId != chapter.chapterId)) {
      chapter = fromPush == null
          ? chapter
          : WorldChapter(
              chapterId: fromPush.chapterId,
              title: fromPush.title,
              text: fromPush.text,
              number: fromPush.number,
              date: fromPush.date,
            );
    }
    if (chapter == null) {
      LocalNotification.showInfo("Today's chapter isn't ready yet.");
      return;
    }
    final shown = chapter;
    var earlier = const <WorldChapter>[];
    try {
      final recent = await ref
          .read(worldChapterRepositoryProvider)
          .fetchRecent();
      earlier = [
        for (final past in recent)
          if (past.chapterId != shown.chapterId) past,
      ];
    } catch (e) {
      _log.fine('world/chapters failed: $e');
    }
    if (stale()) {
      return;
    }
    ref
        .read(npcTalkProvider.notifier)
        .open(worldChapterTalk(shown, earlier: earlier));
    ref.read(worldChapterSeenProvider.notifier).markSeen(shown.chapterId);
  }
}

final worldChapterProvider = NotifierProvider<WorldChapterNotifier, void>(
  WorldChapterNotifier.new,
);
