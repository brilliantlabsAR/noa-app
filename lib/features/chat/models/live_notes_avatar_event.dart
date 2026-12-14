import 'package:noa/core/constants/chat_constants.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/avatar/models/avatar_event.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';

/// "Live transcripts" over the avatar: the way back to a transcript that is
/// still live but closed with the header X — a note being captured, or a
/// Noa conversation whose session is still up. In memory only: once the
/// note or the session ends, the event goes with it and nothing is kept.
AvatarEvent? liveTranscriptAvatarEvent(
  ChatOverlayData chat, {
  required bool capturing,
  required bool conversationActive,
}) {
  if (chat.state == ChatOverlayState.expanded) {
    return null;
  }
  // The key marks a capture row even when the speaker is unknown (null). A
  // clip still streaming has only the streaming flag: closing during the
  // first clip must still leave the way back (no bubble, 2026-10-10).
  final hasNoteRows = chat.messages.any((m) {
    final meta = m.metadata;
    if (meta == null) {
      return false;
    }
    return meta.containsKey(ChatConstants.captureSpeakerKey) ||
        meta.containsKey(ChatConstants.userTranscriptStreamingKey);
  });
  final liveNote = capturing && hasNoteRows;
  final liveConversation =
      !capturing && conversationActive && chat.messages.isNotEmpty;
  if (!liveNote && !liveConversation) {
    return null;
  }
  return AvatarEvent(
    kind: AvatarEventKind.liveNotes,
    calloutLabel: InteractionConstants.liveTranscriptCallout,
    title: InteractionConstants.liveTranscriptTitle,
    subtitle: liveNote
        ? InteractionConstants.liveTranscriptSubtitleNote
        : InteractionConstants.liveTranscriptSubtitleConversation,
    needsPlayer: true,
  );
}
