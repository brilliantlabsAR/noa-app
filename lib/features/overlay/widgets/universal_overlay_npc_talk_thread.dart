part of 'package:noa/features/overlay/widgets/universal_interaction_overlay.dart';

// A thread under an NPC talk (a post's replies, a DM chat): the same pixel
// bubbles as every talk, oldest at the top. Theirs are white with a small
// face and name; the player's are Genesis' blue answer bubble on the right.
// A run of messages from one person shows the face and name once.
extension on _UniversalInteractionOverlayState {
  static const double _threadFace = 28;

  /// The speaker's name tag, with ⋯ (report / delete) when the message has a
  /// menu.
  Widget _npcTalkNameRow(BuildContext context, NpcTalk talk) {
    final menu = talk.thread?.onMessageMenu;
    final onName = talk.thread?.onSpeakerTap;
    final Widget tag = onName == null
        ? OverlayNameTag(talk.speaker.name)
        : _npcTalkProfileTap(
            label: "${talk.speaker.name}'s profile",
            onTap: onName,
            child: OverlayNameTag(talk.speaker.name),
          );
    if (menu == null) {
      return tag;
    }
    return Row(
      children: [
        Flexible(child: tag),
        const Spacer(),
        _npcTalkMenuButton(context, (at) => menu(context, at)),
      ],
    );
  }

  Widget _npcTalkMenuButton(
    BuildContext context,
    void Function(Offset at) onTap,
  ) {
    final bubble = PixelBubbleTheme.forVariant(context: context, isBlue: false);
    return Semantics(
      button: true,
      label: 'More',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) {
          AppHaptics.tick();
          onTap(d.globalPosition);
        },
        // 44 px target around a small pill.
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: bubble.backgroundColor.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.more_horiz_rounded,
                size: 20,
                color: bubble.textColor.withValues(alpha: 0.75),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// "Older messages" while there are more: scrolling up loads them, and
  /// a tap does too (a short thread that does not scroll).
  Widget _npcTalkThreadEarlierHint(BuildContext context, NpcTalkThread thread) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Center(
        child: Semantics(
          button: true,
          label: 'Load older messages',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: thread.onLoadEarlier,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Center(
                widthFactor: 1,
                child: _npcTalkCaption(context, '↑ Older messages'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _npcTalkThreadEntries(
    BuildContext context,
    NpcTalkThread thread,
  ) {
    final entries = thread.entries;
    if (entries.isEmpty) {
      final text = thread.loading ? 'Loading…' : (thread.emptyText ?? '');
      if (text.isEmpty) {
        return const [];
      }
      return [
        Padding(
          padding: const EdgeInsets.only(left: 4, top: 10),
          child: _npcTalkCaption(context, text),
        ),
      ];
    }
    return [
      const SizedBox(height: 4),
      for (var i = 0; i < entries.length; i++)
        _npcTalkThreadEntry(
          context,
          entries[i],
          // Same person as the message before: no face or name again.
          continued:
              i > 0 &&
              entries[i - 1].mine == entries[i].mine &&
              entries[i - 1].name == entries[i].name,
        ),
    ];
  }

  Widget _npcTalkThreadEntry(
    BuildContext context,
    NpcTalkThreadEntry entry, {
    required bool continued,
  }) {
    final caption = entry.caption?.trim() ?? '';
    final bodyStyle = OverlayTheme.bubbleBody(context, isBlue: entry.mine);
    // Time / "Seen" / post info inside the bubble, bottom right, in the
    // bubble's own ink, muted: readable on any map, like chat apps.
    final metaStyle = bodyStyle.copyWith(
      fontSize: 9,
      color: (bodyStyle.color ?? AppColors.textOnLightIsland).withValues(
        alpha: entry.mine ? 0.75 : 0.5,
      ),
    );
    final meta = caption.isEmpty && !entry.unread
        ? null
        : Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (entry.unread) ...[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppColors.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                  Flexible(child: Text(caption, style: metaStyle)),
                ],
              ),
            ),
          );
    final bubble = PixelBubble(
      isBlue: entry.mine,
      noTail: true,
      minWidth: 0,
      maxWidthFactor: 0.72,
      maxHeight: double.infinity,
      // As wide as the text (or the meta line), the meta on the right.
      child: IntrinsicWidth(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text.rich(
              EmojiTextSpan.build(entry.text, bodyStyle),
              maxLines: entry.maxLines,
              overflow: entry.maxLines == null ? null : TextOverflow.ellipsis,
            ),
            ?meta,
          ],
        ),
      ),
    );
    final Widget body;
    if (entry.mine) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [bubble],
      );
    } else {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: _threadFace,
            child: continued
                ? null
                : _npcTalkProfileTap(
                    label: "${entry.name}'s profile",
                    onTap: entry.onAuthorTap,
                    child: _npcTalkThreadFace(
                      entry.avatarUrl,
                      entry.avatarCacheKey,
                      entry.avatarAsset,
                    ),
                  ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!continued && entry.name.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 2, bottom: 4),
                    child: _npcTalkProfileTap(
                      label: "${entry.name}'s profile",
                      onTap: entry.onAuthorTap,
                      child: _npcTalkCaption(context, entry.name),
                    ),
                  ),
                bubble,
              ],
            ),
          ),
        ],
      );
    }
    final menu = entry.onMenu;
    return Padding(
      key: ValueKey('npc_talk_thread_${entry.id}'),
      padding: EdgeInsets.only(top: continued ? 4 : 10),
      child: Align(
        alignment: entry.mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Semantics(
          label: [
            entry.mine ? 'You' : entry.name,
            entry.text,
            if (caption.isNotEmpty) caption,
          ].join(', '),
          button: entry.onTap != null,
          onLongPressHint: menu == null ? null : 'More',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: entry.onTap,
            onLongPressStart: menu == null
                ? null
                : (d) {
                    AppHaptics.tick();
                    menu(context, d.globalPosition);
                  },
            child: body,
          ),
        ),
      ),
    );
  }

  Widget _npcTalkThreadFace(String? url, String? cacheKey, String? asset) {
    final u = url?.trim() ?? '';
    final key = cacheKey?.trim() ?? '';
    if (u.isEmpty || key.isEmpty) {
      final path = asset?.trim() ?? '';
      if (path.isNotEmpty) {
        return NoaAvatar(
          assetPath: path,
          size: _threadFace,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.none,
        );
      }
      return const SizedBox(width: _threadFace, height: _threadFace);
    }
    return NoaAvatar(
      url: u,
      cacheKey: key,
      size: _threadFace,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.none,
    );
  }

  /// A face or name that opens the person's profile card when [onTap] is
  /// set; otherwise just [child].
  Widget _npcTalkProfileTap({
    required String label,
    required VoidCallback? onTap,
    required Widget child,
  }) {
    if (onTap == null) {
      return child;
    }
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          AppHaptics.tick();
          onTap();
        },
        child: child,
      ),
    );
  }
}
