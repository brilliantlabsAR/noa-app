part of 'package:noa/features/overlay/widgets/universal_interaction_overlay.dart';

// Small pieces of an NPC talk: the done button in the reply box's place,
// the caption pill and the speaker's portrait.
extension on _UniversalInteractionOverlayState {
  /// The reply box's shape (height, pill, outline) filled with the send
  /// disc's blue: the same place and look as answering, just one tap.
  Widget _npcTalkDoneButton(BuildContext context, String label) {
    return CandyButton(
      color: OverlayTheme.wizardActionFill(context),
      faceHeight: 50,
      semanticLabel: label,
      haptic: false,
      onTap: () {
        AppHaptics.tick();
        ref.read(npcTalkProvider.notifier).dismiss();
      },
      // "Got it" is drawn as a check mark; screen readers still hear the
      // words (the button's label).
      child: label.toLowerCase() == 'got it'
          ? Icon(
              Icons.check_rounded,
              size: 30,
              color: OverlayTheme.wizardActionPrimary(context).color,
            )
          : Text(
              label.toUpperCase(),
              style: OverlayTheme.wizardActionPrimary(context)
                  .copyWith(fontSize: 15, letterSpacing: 2),
            ),
    );
  }

  /// A small muted line over the map (a chapter's date, "Taking shape…",
  /// "From 3 players"): on a bubble-coloured pill, as grey text straight on
  /// the light map was unreadable.
  /// [style] replaces the muted text (e.g. a refusal in the error colour).
  Widget _npcTalkCaption(
    BuildContext context,
    String text, {
    TextStyle? style,
  }) {
    final bubble = PixelBubbleTheme.forVariant(context: context, isBlue: false);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bubble.backgroundColor.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style:
            style ??
            OverlayTheme.hintMuted(context)
                .copyWith(color: bubble.textColor.withValues(alpha: 0.7)),
      ),
    );
  }

  /// The speaker's picture: a network image keyed by [NpcTalkSpeaker.cacheKey]
  /// when it has one (signed links change hourly), else the bundled asset.
  Widget? _npcTalkPortrait(NpcTalkSpeaker speaker) {
    final url = speaker.imageUrl?.trim() ?? '';
    final key = speaker.cacheKey?.trim() ?? '';
    if (url.isNotEmpty && key.isNotEmpty) {
      // The encounter portrait's rule (EncounterOpponentAvatar): take the
      // slot's full width, so a small file (a post author's 128 px) scales
      // up like a PvP opponent instead of showing at its own size.
      return SizedBox(
        key: ValueKey('npc_talk_portrait_$key'),
        width: double.infinity,
        child: NoaAvatar(
          url: url,
          cacheKey: key,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.none,
        ),
      );
    }
    if (url.isNotEmpty) {
      return EncounterOpponentAvatar(
        key: ValueKey('npc_talk_portrait_$url'),
        avatarUrl: url,
        isNpc: true,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none,
      );
    }
    final asset = speaker.assetPath?.trim() ?? '';
    if (asset.isNotEmpty) {
      return Image.asset(
        asset,
        key: ValueKey('npc_talk_portrait_$asset'),
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none,
      );
    }
    return null;
  }
}
