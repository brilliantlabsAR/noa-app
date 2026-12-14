import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:noa/core/utils/storage_space.dart';
import 'package:noa/widgets/noa_prompt_card.dart';

/// What the user picked on the "not enough space for on-device voice"
/// prompt.
enum LowStorageVoiceChoice {
  /// Use cloud voice until there is room (also Android back).
  cloud,

  /// Android: open the storage screen; Noa checks again on return.
  freeUpSpace,
}

/// Asks before Noa falls back to cloud voice because the on-device voice
/// models do not fit. Android offers its own "free up space" screen; iOS has
/// no public link to iPhone Storage, so it says where to go instead and
/// offers cloud voice only.
Future<LowStorageVoiceChoice> showLowStorageVoiceDialog(
  BuildContext context, {
  required int neededBytes,
}) async {
  final canOpen = StorageSpace.canOpenManageStorage;
  final where = Platform.isIOS
      ? ' Free it up in Settings → General → iPhone Storage.'
      : '';
  final choice = await showDialog<LowStorageVoiceChoice>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.72),
    // A choice is needed: a stray tap outside must not pick one.
    barrierDismissible: false,
    builder: (dialogContext) => Material(
      type: MaterialType.transparency,
      child: SafeArea(
        child: Center(
          child: NoaPromptCard(
            icon: Icons.sd_storage_rounded,
            title: 'Not enough space for on-device voice',
            message:
                'On-device voice needs about '
                '${StorageSpace.format(neededBytes)} free. Use cloud voice '
                'until you free up space?$where',
            primaryLabel: 'Use cloud voice',
            onPrimary: () =>
                Navigator.of(dialogContext).pop(LowStorageVoiceChoice.cloud),
            secondaryLabel: canOpen ? 'Free up space' : null,
            onSecondary: canOpen
                ? () =>
                      Navigator.of(dialogContext)
                          .pop(LowStorageVoiceChoice.freeUpSpace)
                : null,
          ),
        ),
      ),
    ),
  );
  return choice ?? LowStorageVoiceChoice.cloud;
}
