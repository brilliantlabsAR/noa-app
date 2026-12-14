import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:noa/core/utils/power_save_state.dart';
import 'package:noa/widgets/noa_prompt_card.dart';

/// What the user picked on the Low Power Mode / Battery Saver prompt.
enum LowPowerVoiceChoice {
  /// Run with power saving on (also tapping outside the card).
  keepGoing,

  /// Turn it off: Android opened Battery Saver settings; iOS was told where.
  turnOff,

  /// Closed with no choice (the screen under it was replaced). Nothing is
  /// saved.
  dismissed,
}

/// Asks whether to keep going with power saving on or turn it off. Android
/// opens its Battery Saver screen; iOS has no public link to Low Power Mode,
/// so it says where the switch is instead.
Future<LowPowerVoiceChoice> showLowPowerVoiceDialog(
  BuildContext context,
) async {
  final ios = Platform.isIOS;
  final name = ios ? 'Low Power Mode' : 'Battery Saver';
  final where = ios
      ? ' Turn it off in Control Center or Settings → Battery.'
      : '';
  final choice = await showDialog<LowPowerVoiceChoice>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.72),
    // A tap outside the card is "Keep going"; handled here so a dialog
    // closed by navigation is not taken as that choice.
    barrierDismissible: false,
    builder: (dialogContext) => Material(
      type: MaterialType.transparency,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // Screen readers use the Keep going button.
        excludeFromSemantics: true,
        onTap: () =>
            Navigator.of(dialogContext).pop(LowPowerVoiceChoice.keepGoing),
        child: SafeArea(
          child: Center(
            // Taps on the card itself are not "outside".
            child: GestureDetector(
              onTap: () {},
              excludeFromSemantics: true,
              child: NoaPromptCard(
                icon: Icons.battery_saver_rounded,
                title: '$name is on',
                message:
                    "Noa's voice runs on your phone, and power saving slows it "
                    'down, so replies may be slow or choppy.$where',
                primaryLabel: ios ? "I'll turn it off" : 'Turn off',
                onPrimary: () {
                  Navigator.of(dialogContext).pop(LowPowerVoiceChoice.turnOff);
                  if (PowerSaveState.canOpenSettings) {
                    PowerSaveState.openSettings();
                  }
                },
                secondaryLabel: 'Keep going',
                onSecondary: () =>
                    Navigator.of(dialogContext)
                        .pop(LowPowerVoiceChoice.keepGoing),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return choice ?? LowPowerVoiceChoice.dismissed;
}
