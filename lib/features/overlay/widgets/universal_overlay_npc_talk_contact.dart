part of 'package:noa/features/overlay/widgets/universal_interaction_overlay.dart';

// The player an NPC talk introduces (picture, name, actions) and the
// talk's action buttons.
extension on _UniversalInteractionOverlayState {
  /// The player the NPC introduces, in the wizard's card: picture + name
  /// (tap = their card), then the actions as the wizard's buttons.
  Widget _npcTalkContactCard(BuildContext context, NpcTalkContact contact) {
    final avatarUrl = contact.avatarUrl?.trim() ?? '';
    // One action (e.g. See on map) sits beside the name: a single short row
    // instead of a tall card that was mostly empty space over the speaker.
    final inline = contact.actions.length == 1;
    final who = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: contact.onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // No picture: no empty gap before the name.
          if (avatarUrl.isNotEmpty) ...[
            SizedBox(
              width: 40,
              height: 40,
              child: (contact.avatarCacheKey?.isNotEmpty ?? false)
                  ? NoaAvatar(
                      url: avatarUrl,
                      cacheKey: contact.avatarCacheKey,
                      size: 40,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.none,
                    )
                  : EncounterOpponentAvatar(
                      avatarUrl: avatarUrl,
                      width: 40,
                      height: 40,
                    ),
            ),
            const SizedBox(width: 10),
          ],
          Flexible(
            child: Text(
              contact.name,
              style: OverlayTheme.opponentName(context),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
    return PixelBubble(
      noTail: true,
      maxWidthFactor: 1.0,
      child: inline
          ? LayoutBuilder(
              builder: (context, box) => Row(
                children: [
                  // Only the picture + name open the player's card, not the
                  // empty width beside them.
                  Expanded(
                    child: Align(alignment: Alignment.centerLeft, child: who),
                  ),
                  const SizedBox(width: 12),
                  // A long label ("See Blue fox on map") never pushes the
                  // name off the card: it shortens with "…" instead.
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: box.maxWidth * 0.6),
                    child: _npcTalkActionButton(
                      context,
                      contact.actions.single,
                      compact: true,
                    ),
                  ),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                who,
                if (contact.actions.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  // Same height for both buttons when one label wraps.
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < contact.actions.length; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          Expanded(
                            child: _npcTalkActionButton(
                              context,
                              contact.actions[i],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  /// [compact]: sized to its label and always filled, for a button beside
  /// a name (a white button inside a white card did not read as a button).
  Widget _npcTalkActionButton(
    BuildContext context,
    NpcTalkAction action, {
    bool compact = false,
  }) {
    final filled = action.primary || compact;
    final text = Text(
      action.label,
      textAlign: TextAlign.center,
      // Beside a name: one line, shortened. Two side by side: may wrap.
      maxLines: compact ? 1 : 2,
      overflow: TextOverflow.ellipsis,
      style: filled
          ? OverlayTheme.wizardActionPrimary(context)
          : OverlayTheme.wizardActionSecondary(context),
    );
    // Candy buttons: primary = blue, secondary = cream (the Done button's
    // and the dock's look).
    return CandyButton(
      color: filled ? OverlayTheme.wizardActionFill(context) : CandyStyle.cream,
      faceHeight: 44,
      semanticLabel: action.label,
      onTap: () {
        final withReply = action.onTapWithReply;
        if (withReply != null) {
          withReply(_npcTalkReplyController.text);
        } else {
          action.onTap?.call();
        }
      },
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 8),
        child: text,
      ),
    );
  }
}
