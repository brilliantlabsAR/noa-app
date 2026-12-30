import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/features/avatar/models/avatar_event.dart';
import 'package:noa/features/avatar/name_prompt/name_prompt_avatar_event.dart';
import 'package:noa/features/avatar/name_prompt/name_prompt_notifier.dart';
import 'package:noa/features/chat/models/live_notes_avatar_event.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/daily_chapter/models/world_chapter_avatar_event.dart';
import 'package:noa/features/daily_chapter/providers/world_chapter_provider.dart';
import 'package:noa/features/evolution/models/evolution_avatar_event.dart';
import 'package:noa/features/evolution/providers/evolution_notifier.dart';
import 'package:noa/features/game/models/pvp_avatar_event.dart';
import 'package:noa/features/game/providers/pvp_matches_provider.dart';
import 'package:noa/features/posts/models/post_avatar_event.dart';
import 'package:noa/features/posts/providers/post_map_bubbles_provider.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';

final _log = Logger('AvatarEvents');

/// Everything waiting over the avatar's head, in a fixed order. Each feature
/// describes its own event from its own state — no timers, no reads here.
///
/// A new kind of event = one [AvatarEventKind], one line here, one case in
/// [openAvatarEvent]. The callout and the centre picker read only this list.
final avatarEventsProvider = Provider<List<AvatarEvent>>((ref) {
  final namePrompt = ref.watch(namePromptAvatarEventProvider);
  // Game features off: no game events, and their sources are not watched
  // (so the daily chapter is not fetched).
  final gameOn = ref.watch(appStateManagerProvider.select((s) => s.gameMode));
  final evolution = gameOn
      ? ref.watch(evolutionNotifierProvider.select(evolutionAvatarEvent))
      : null;
  // A daily chapter not read yet waits here, like Story Mode's did.
  final chapter = gameOn
      ? worldChapterAvatarEvent(
          ref.watch(worldChapterLatestProvider).value,
          ref.watch(worldChapterSeenProvider),
        )
      : null;
  final pvp = gameOn
      ? pvpAvatarEvents(ref.watch(pvpMatchesProvider))
      : const <AvatarEvent>[];
  final capturing = ref.watch(isNoteTakingActiveProvider);
  // A Noa conversation is live only while the session is conversing. The
  // Noa button, the silence timeout and a switch to capturing all move the
  // session phase back to capturing while the LiveKit room stays connected.
  final conversationActive = ref.watch(
    liveKitControllerProvider.select(
      (s) => s.sessionPhase == SessionPhase.conversing,
    ),
  );
  final liveNotes = ref.watch(
    chatOverlayNotifierProvider.select(
      (chat) => liveTranscriptAvatarEvent(
        chat,
        capturing: capturing,
        conversationActive: conversationActive,
      ),
    ),
  );
  // The player's own live post: a status, so it never hides one that needs
  // them, and is a row in the list with two or more.
  final myPost = myPostAvatarEvent(ref.watch(myLivePostProvider));
  final events = [
    ?namePrompt,
    ?evolution,
    ?chapter,
    ...pvp,
    ?liveNotes,
    ?myPost,
  ];
  if (events.isNotEmpty) {
    _log.info(
      '[AVATAR_EVENTS] ${events.map((e) => '${e.kind.name}'
          '${e.id.isNotEmpty ? '(${e.id})' : ''}'
          ' needsPlayer=${e.needsPlayer}').join(', ')}',
    );
  }
  return events;
});

/// Opens the flow behind an event (callout tap, or a row in the picker).
void openAvatarEvent(WidgetRef ref, AvatarEvent event) {
  switch (event.kind) {
    case AvatarEventKind.namePrompt:
      ref.read(namePromptNotifierProvider.notifier).start();
    case AvatarEventKind.evolution:
      ref.read(evolutionNotifierProvider.notifier).startConversation();
    case AvatarEventKind.chapter:
      unawaited(ref.read(worldChapterProvider.notifier).openLatest());
    case AvatarEventKind.pvp:
      final match = pvpMatchWith(ref.read(pvpMatchesProvider), event.id);
      if (match != null) {
        unawaited(openPvpMatch(ref, match));
      }
    case AvatarEventKind.liveNotes:
      ref.read(chatOverlayNotifierProvider.notifier).openLiveNotes();
    case AvatarEventKind.post:
      ref.read(postMapActionsProvider).openMine(event.id);
  }
}
