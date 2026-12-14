part of 'package:noa/features/overlay/widgets/universal_interaction_overlay.dart';

// What was said under an NPC talk: the NPC's reply, the player's answer
// and any refusal or note pill under them.
extension on _UniversalInteractionOverlayState {
  /// What was said either way: theirs in a white bubble, the player's in
  /// Genesis' answer bubble, then a refusal reason if any.
  List<Widget> _npcTalkReplies(BuildContext context, NpcTalkReply reply) {
    final received = reply.received?.trim() ?? '';
    final sent = reply.sent?.trim() ?? '';
    final error = reply.error?.trim() ?? '';
    final note = reply.note?.trim() ?? '';
    final theirs = <Widget>[
      if (received.isNotEmpty) ...[
        const SizedBox(height: 10),
        PixelBubble(
          isBlue: false,
          noTail: true,
          child: Text(
            received,
            style: OverlayTheme.bubbleBody(context, isBlue: false),
          ),
        ),
      ],
    ];
    final mine = <Widget>[
      if (sent.isNotEmpty) _buildGenesisPlayerAnswerBubble(sent),
    ];
    return [
      // Oldest on top, like a chat.
      if (reply.sentFirst) ...mine,
      ...theirs,
      if (!reply.sentFirst) ...mine,
      // On the caption pill: red text straight on the map was unreadable.
      if (error.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(left: 4, top: 6),
          child: _npcTalkCaption(
            context,
            error,
            style: OverlayTheme.errorLabel(context),
          ),
        ),
      if (note.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(left: 4, top: 6),
          child: _npcTalkCaption(context, note),
        ),
    ];
  }
}
