import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:noa/core/constants/app_constants.dart';
import 'package:noa/core/constants/chat_constants.dart';
import 'package:noa/core/theme/chat_bubble_theme.dart';
import 'package:noa/core/theme/retro_animations.dart';
import 'package:noa/features/chat/models/chat_message.dart';
import 'package:noa/features/chat/widgets/chat_image_viewer.dart';
import 'package:noa/features/chat/widgets/floating_chat_bubble.dart';
import 'package:noa/widgets/noa_avatar_loader.dart';
import 'package:noa/widgets/remote_network_image.dart';
import 'package:url_launcher/url_launcher.dart';

/// A picture Noa sent, in the transcript on Noa's side. Same island bubble
/// as Noa's text replies; tap opens it full screen.
class ChatImageMessageRow extends StatelessWidget {
  const ChatImageMessageRow({
    super.key,
    required this.message,
    required this.screenWidth,
  });

  final ChatMessage message;
  final double screenWidth;

  /// Tall enough to read a photo, short enough to keep the reply in view.
  static const double _maxImageHeight = 220;
  static const double _placeholderHeight = 140;

  /// Height / width of the placeholder when the picture's size is unknown.
  static const double _defaultAspect = 3 / 4;

  @override
  Widget build(BuildContext context) {
    final url = message.imageUrl;
    if (url == null || url.isEmpty) {
      return const SizedBox.shrink();
    }
    final caption = message.content.trim();
    final title = message.imageTitle?.trim() ?? '';
    final source = message.imageSource?.trim() ?? '';
    final sourceUri = Uri.tryParse(message.imageSourceUrl ?? '');
    final sourceLink =
        sourceUri != null &&
            (sourceUri.scheme == 'https' || sourceUri.scheme == 'http')
        ? sourceUri
        : null;
    final overlayTheme = ChatBubbleTheme.forOverlay(context);
    final fontSize = AppConstants.getResponsiveFontSize(12.0, context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final pending = message.isImagePending;
    // The picture's own shape when the sender gave its size, else 4:3 (both
    // capped like the picture), so it usually lands without the bubble
    // changing height.
    final aspect = message.imageAspectRatio ?? _defaultAspect;
    final placeholderBox = LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        height: !constraints.hasBoundedWidth
            ? _placeholderHeight
            : (constraints.maxWidth * aspect).clamp(0.0, _maxImageHeight),
        width: double.infinity,
        child: ColoredBox(color: overlayTheme.aiText.withValues(alpha: 0.06)),
      ),
    );
    // Still downloading: the same spinner as other loading pictures (NPC
    // sheet, avatars), so the row reads as a picture on its way.
    final pendingBox = Stack(
      children: [
        placeholderBox,
        const Positioned.fill(child: NoaAvatarLoader()),
      ],
    );

    Widget openHint(Widget child) => Semantics(
      button: true,
      image: true,
      label: title.isNotEmpty
          ? title
          : caption.isNotEmpty
          ? caption
          : 'Picture from Noa',
      hint: pending ? 'Loading' : 'Opens full screen',
      excludeSemantics: true,
      child: child,
    );

    final bubble = FloatingChatBubble(
      message: caption,
      minHeight: 0,
      onTap: pending
          ? () {}
          : () => showChatImageViewer(context, url: url, caption: caption),
      // The whole bubble takes the tap; nothing passes to the avatar below.
      absorbPointerHits: true,
      isOpen: true,
      fontSize: fontSize,
      showBadge: false,
      showTail: false,
      wrapIntrinsicHeight: false,
      contentPadding: const EdgeInsets.all(10),
      backgroundColor: overlayTheme.aiBackground,
      textColor: overlayTheme.aiText,
      borderColor: overlayTheme.border,
      customMessageBuilder: (style) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: _maxImageHeight),
              // The row sits under the reply, so growing from the placeholder
              // to the picture moves nothing being read.
              child: AnimatedSize(
                duration: reduceMotion ? Duration.zero : 250.ms,
                curve: Curves.easeOut,
                alignment: Alignment.topCenter,
                child: pending
                    ? pendingBox
                    : RemoteNetworkImage(
                        url: url,
                        // Decode at bubble width (capped at 1024 px), never
                        // at the original's 4096 px: ~1–4 MB of pixels
                        // instead of ~64 MB.
                        width:
                            screenWidth *
                            ChatConstants.overlayAgentBubbleMaxWidthFraction,
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.medium,
                        placeholder: placeholderBox,
                        // A picture that fails to load shows nothing, never a
                        // broken-image icon.
                        fallback: const SizedBox.shrink(),
                      ),
              ),
            ),
          ),
          if (caption.isNotEmpty) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(caption, style: style),
            ),
          ],
          // Credit under a search picture; taps open the page it came from.
          if (source.isNotEmpty) ...[
            const SizedBox(height: 6),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: sourceLink == null
                  ? null
                  : () => unawaited(
                      launchUrl(
                        sourceLink,
                        mode: LaunchMode.externalApplication,
                      ).catchError((Object _) => false),
                    ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  source,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style.copyWith(
                    fontSize: (style.fontSize ?? fontSize) * 0.8,
                    color: overlayTheme.aiText.withValues(alpha: 0.6),
                    decoration: sourceLink == null
                        ? null
                        : TextDecoration.underline,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    final row = Padding(
      padding: const EdgeInsets.only(bottom: ChatConstants.overlayMessageGap),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth:
                screenWidth * ChatConstants.overlayAgentBubbleMaxWidthFraction,
          ),
          child: openHint(bubble),
        ),
      ),
    );
    if (reduceMotion) {
      return row;
    }
    return row.retro(RetroAnimationStyle.fadePixel, duration: 300.ms);
  }
}
