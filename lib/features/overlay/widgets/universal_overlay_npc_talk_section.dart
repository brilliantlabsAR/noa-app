part of 'package:noa/features/overlay/widgets/universal_interaction_overlay.dart';

// An NPC talking to the player (advice summary, connections; next shadow):
// the encounter look — the NPC in the avatar slot, its name tag over the
// bubble, the same typewriter; a player it introduces in the wizard's card
// and buttons; replies in Genesis' answer bubble and the shared input bar.
// Close and mute sit in the page header.
extension on _UniversalInteractionOverlayState {
  Widget _buildNpcTalk(
    BuildContext context,
    NpcTalkState talkState,
    double headerBottom,
  ) {
    final talk = talkState.talk!;
    final tick = talkState.tick;
    // Like Story: a long text fades in line by line only when no voice
    // reads it; read aloud, it types in step with the voice.
    if (_npcTalkFadeTick != tick) {
      _npcTalkFadeTick = tick;
      _npcTalkFade =
          talk.lineFade && !ref.read(npcTalkProvider.notifier).willSpeak(talk);
    }
    final fade = _npcTalkFade;
    // A DM chat has no opening line: only its thread shows.
    final thread = talk.thread;
    final noBubble = thread != null && talk.message.trim().isEmpty;
    if ((fade || noBubble) && _npcTalkTypedTick != tick) {
      // Line fade has no "done": its footer and buttons show with it.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _onNpcTalkTyped(tick),
      );
    }
    final typed = _npcTalkTypedTick == tick;
    final media = MediaQuery.of(context);
    final avatarBounds = _computeAvatarSlotBounds(context, headerBottom);
    final portrait = _npcTalkPortrait(talk.speaker);
    final footer = talk.footer?.trim() ?? '';
    final bodyStyle = OverlayTheme.wizardPrompt(context);
    final reply = talk.reply;
    final showInput = typed && reply != null && reply.canSend;
    // Nothing to answer: the reply box's place holds the one way out, so
    // the bottom is always "your turn" and it never covers the speaker.
    final doneLabel = talk.doneLabel?.trim() ?? '';
    final showDone = typed && !showInput && doneLabel.isNotEmpty;
    final inputBottom = media.padding.bottom + 16 + media.viewInsets.bottom;
    // A DM chat's name stays put above the avatar's head instead of
    // scrolling with the messages.
    final pinnedHeader = noBubble ? (talk.header?.trim() ?? '') : '';

    return Stack(
      fit: StackFit.expand,
      children: [
        // Drawn before the bubble so a long line sits on top of it. A new
        // picture (a shadow taking its form) cross-fades in.
        if (portrait != null)
          Positioned(
            top: avatarBounds['top']!,
            left: 0,
            right: 0,
            bottom: avatarBounds['bottom']!,
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 600),
                child: portrait,
              ),
            ),
          ),
        if (pinnedHeader.isNotEmpty)
          Positioned(
            top: headerBottom + 16,
            left: 16,
            right: 16,
            child: Center(child: _npcTalkCaption(context, pinnedHeader)),
          ),
        Positioned(
          top: headerBottom + 16 + (pinnedHeader.isNotEmpty ? 40 : 0),
          left: 16,
          right: 16,
          bottom: showInput || showDone
              ? inputBottom + 64
              : media.padding.bottom + 16,
          child: NotificationListener<ScrollNotification>(
            // Reversed: the top is the far end; near it, load older
            // messages of the thread.
            onNotification: (n) {
              // depth 0: the page scroll, not a long bubble's own one.
              if (thread != null &&
                  thread.hasEarlier &&
                  n.depth == 0 &&
                  n.metrics.extentAfter < 240) {
                thread.onLoadEarlier?.call();
              }
              return false;
            },
            child: SingleChildScrollView(
              // With earlier pages (or a thread) it opens at the newest
              // (bottom); scroll up to reread.
              reverse: talk.earlier.isNotEmpty || thread != null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final page in talk.earlier) ...[
                    if (page.header?.isNotEmpty ?? false)
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 8),
                        child: _npcTalkCaption(context, page.header!),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 6),
                      child: OverlayNameTag(page.title),
                    ),
                    PixelBubble(
                      maxWidthFactor: 0.9,
                      maxHeight: double.infinity,
                      noTail: true,
                      child: Text(page.text, style: bodyStyle),
                    ),
                    if (page.footer?.isNotEmpty ?? false)
                      Padding(
                        padding: const EdgeInsets.only(left: 4, top: 6),
                        child: _npcTalkCaption(context, page.footer!),
                      ),
                    const SizedBox(height: 20),
                  ],
                  if (pinnedHeader.isEmpty &&
                      (talk.header?.isNotEmpty ?? false))
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 8),
                      child: _npcTalkCaption(context, talk.header!),
                    ),
                  if ((talk.pictureUrl?.isNotEmpty ?? false) &&
                      (talk.pictureCacheKey?.isNotEmpty ?? false))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: AspectRatio(
                          aspectRatio: 16 / 10,
                          child: NoaAvatar(
                            url: talk.pictureUrl,
                            cacheKey: talk.pictureCacheKey,
                            fit: BoxFit.cover,
                            filterQuality: FilterQuality.none,
                          ),
                        ),
                      ),
                    ),
                  if (thread != null && thread.hasEarlier)
                    _npcTalkThreadEarlierHint(context, thread),
                  // No name (a shadow before it is drawn): no tag, bubble moves up.
                  if (!noBubble && talk.speaker.name.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 6),
                      child: _npcTalkNameRow(context, talk),
                    ),
                  if (!noBubble)
                    GestureDetector(
                      onLongPressStart: thread?.onMessageMenu == null
                          ? null
                          : (d) => thread!.onMessageMenu!(
                              context,
                              d.globalPosition,
                            ),
                      child: PixelBubble(
                        key: ValueKey('npc_talk_$tick'),
                        // A long text (a chapter) grows with the page scroll, as
                        // Story's did, instead of a 280 px inner scroller.
                        maxWidthFactor: talk.lineFade ? 0.9 : 0.82,
                        maxHeight: talk.lineFade ? double.infinity : 280,
                        noTail: talk.lineFade,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (fade)
                              LineFadeInText(
                                key: ValueKey('npc_talk_text_$tick'),
                                text: talk.message,
                                style: bodyStyle,
                              )
                            else
                              EncounterCinematicText(
                                key: ValueKey('npc_talk_text_$tick'),
                                text: talk.message,
                                typingSyncDuration:
                                    EncounterCinematicText.estimateTtsSyncWindow(
                                      talk.message,
                                    ),
                                onTypingComplete: () => _onNpcTalkTyped(tick),
                                style: bodyStyle,
                              ),
                            if (typed)
                              for (final point in talk.points)
                                Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Text('•  $point', style: bodyStyle),
                                ),
                          ],
                        ),
                      ),
                    ),
                  if (typed && thread != null)
                    ..._npcTalkThreadEntries(context, thread),
                  if (typed && talk.answers != null) ...[
                    const SizedBox(height: 10),
                    // The quiz buttons the NPC challenge and PvP quiz use:
                    // green / red once judged.
                    EncounterAnswerOptions(
                      options: talk.answers!.options,
                      selectedIndex: talk.answers!.selectedIndex,
                      correctIndex: talk.answers!.correctIndex,
                      maxWidthFactor: 1,
                      onSelected: talk.answers!.onSelected,
                    ),
                  ],
                  if (typed && talk.actions.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (var i = 0; i < talk.actions.length; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          Expanded(
                            child: _npcTalkActionButton(
                              context,
                              talk.actions[i],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                  if (typed && footer.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 4, top: 6),
                      child: _npcTalkCaption(context, footer),
                    ),
                  if (typed && talk.contact != null) ...[
                    const SizedBox(height: 10),
                    _npcTalkContactCard(context, talk.contact!),
                  ],
                  if (typed && reply != null)
                    ..._npcTalkReplies(context, reply),
                ],
              ),
            ),
          ),
        ),
        if (showInput)
          Positioned(
            left: 16,
            right: 16,
            bottom: inputBottom,
            child: NoaChatInputBar(
              controller: _npcTalkReplyController,
              // Same as the home input: a prefilled question (advice) is
              // readable and editable in full.
              maxLines: 5,
              isSending: reply.sending,
              hintText: reply.hint,
              onSend: (text) async {
                final trimmed = text.trim();
                if (trimmed.isEmpty || reply.sending) {
                  return;
                }
                final sent = await reply.onSend(trimmed);
                if (sent && mounted) {
                  _npcTalkReplyController.clear();
                }
              },
            ),
          ),
        if (showDone)
          Positioned(
            left: 16,
            right: 16,
            bottom: inputBottom,
            child: _npcTalkDoneButton(context, doneLabel),
          ),
      ],
    );
  }
}
