import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/notifications/services/foreground_user_alert_banner.dart';
import 'package:noa/widgets/components/base_button.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

/// Dev Tools: fire the foreground user-alert path with a sample push, so the
/// in-app toast (what replaces the OS banner while Noa is in front) can be
/// seen without waiting for a real PvP turn. Goes through the real
/// [ForegroundUserAlertBanner] rules (the sample ids never match an open
/// encounter, so the toast shows even mid-match).
class ForegroundAlertTestPanel extends ConsumerWidget {
  const ForegroundAlertTestPanel({super.key});

  Future<void> _fire(
    WidgetRef ref, {
    required String type,
    required String title,
    required String body,
    required String idKey,
  }) async {
    // Fresh id per tap — the dedupe key would otherwise block a repeat.
    final id = 'devtools-${DateTime.now().millisecondsSinceEpoch}';
    await ForegroundUserAlertBanner.maybeShowFromFcm(
      title: title,
      body: body,
      data: {'type': type, idKey: id},
      overlay: OverlayAlertContext.read(ref.read),
      onTap: () => LocalNotification.showSuccess(
        'Toast tap works — a real one opens the event',
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        const Text(
          'Foreground alert preview',
          style: TextStyle(
            fontFamily: AppFonts.pixel,
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: AppColors.textColorBlack,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Same path a push takes while the app is open: a toast, unless '
          'the open overlay is about that same event. Tap it to check the tap.',
          style: TextStyle(fontSize: 11, color: AppColors.textColorGrey),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            return Column(
              children: [
                BaseButton(
                  width: constraints.maxWidth,
                  height: 40,
                  text: 'PVP SUDDEN DEATH TOAST',
                  onPressed: () => _fire(
                    ref,
                    type: 'challenge_turn',
                    title: 'Sudden Death',
                    body:
                        'You and @MonkeyTron 4000b are level. '
                        'One more question decides it.',
                    idKey: 'challenge_id',
                  ),
                ),
                const SizedBox(height: 8),
                BaseButton(
                  width: constraints.maxWidth,
                  height: 40,
                  text: 'FRIEND REQUEST TOAST',
                  onPressed: () => _fire(
                    ref,
                    type: InboxFcmTypes.friendRequest,
                    title: 'Noa',
                    body: 'Sam wants to be your friend',
                    idKey: 'request_id',
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}
