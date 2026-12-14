import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/constants/chat_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/chat/providers/user_send_status_provider.dart';
import 'package:noa/features/chat/theme/chat_theme.dart';

/// Soft status under a user bubble (typed or spoken) while Noa's room is
/// down. Resend appears only once the room is back.
class UserSendStatusHint extends ConsumerWidget {
  const UserSendStatusHint({super.key, required this.messageText});

  /// Trimmed text of the bubble above; the hint shows only for its send.
  final String messageText;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(userSendStatusProvider);
    if (status == null || status.text != messageText) {
      return const SizedBox.shrink();
    }
    final connected = ref.watch(
      liveKitControllerProvider.select(
        (s) => s.roomStatus == RoomConnectionStatus.connected,
      ),
    );
    final style = ChatTheme.thinkingLabel(context)
        .copyWith(color: AppColors.islandTextSecondary(context));

    if (status.state == UserSendState.connecting) {
      return Padding(
        padding: const EdgeInsets.only(top: 6, right: 2),
        child: Text(ChatConstants.userSendConnectingHintLabel, style: style),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 6, right: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            connected
                ? ChatConstants.userSendFailedHintLabel
                : ChatConstants.userSendOfflineHintLabel,
            style: style,
          ),
          if (connected) ...[
            const SizedBox(width: 8),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                final text = status.text;
                final isVoice = status.isVoice;
                ref.read(userSendStatusProvider.notifier).clear();
                ref
                    .read(liveKitControllerProvider.notifier)
                    .sendChatText(text, isVoice: isVoice, reuseBubble: true);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  ChatConstants.userSendResendLabel,
                  style: style.copyWith(
                    color: AppColors.primary,
                    decoration: TextDecoration.underline,
                    decorationColor: AppColors.primary,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
