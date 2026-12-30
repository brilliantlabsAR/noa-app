import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/constants/settings_ui_constants.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/display_pan/display_pan_widget.dart';
import 'package:noa/features/onboarding/providers/noa_tutorial_provider.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';
import 'package:noa/features/profile/widgets/halo_setup_video_button.dart';
import 'package:noa/features/profile/widgets/settings_battery_exemption_tile.dart';
import 'package:noa/features/profile/widgets/settings_expandable_subsection.dart';
import 'package:noa/features/profile/widgets/settings_halo_guide_topics.dart';
import 'package:noa/features/profile/widgets/settings_halo_conversation_captions_tile.dart';
import 'package:noa/features/profile/widgets/settings_halo_hud_font_tile.dart';
import 'package:noa/services/bluetooth_pairing_reset_dialog.dart';
import 'package:noa/widgets/collapsible_container.dart';
import 'package:noa/widgets/theme/shared_widget_theme.dart';

/// Everything Halo below the connection panel: setup video, display, guide
/// and troubleshooting (collapsed by default).
///
/// Phone-only mode keeps just the setup video. Display needs a saved or
/// connected Halo; troubleshooting needs a saved pairing.
class SettingsHaloSection extends ConsumerWidget {
  const SettingsHaloSection({super.key, this.attachCoachMarkKey = false});

  /// Passed to [HaloSetupVideoButton]; true only on the overlay instance.
  final bool attachCoachMarkKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final glassless = ref.watch(glasslessModeNotifierProvider);
    final hasSavedDevice =
        !glassless &&
        ref.watch(
          bluetoothControllerProvider.select(
            (s) => s.pairedDeviceId.isNotEmpty,
          ),
        );
    final connectedDevice = glassless
        ? null
        : ref.watch(connectedBluetoothDeviceProvider);
    final showDisplay = hasSavedDevice || connectedDevice != null;
    // The setup tour spotlights Watch Video; the overlay is rebuilt on each
    // open, so starting expanded during the tutorial gives it a target.
    final expandForTour =
        attachCoachMarkKey &&
        ref.watch(noaTutorialProvider.select((s) => s.isActive));

    // Same row + divider rhythm as the About section.
    final divider = Divider(
      height: 1,
      color: Theme.of(context).dividerColor.withValues(alpha: 0.4),
    );

    return CollapsibleContainer(
      title: SettingsUiConstants.haloTitle,
      initiallyExpanded: expandForTour,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HaloSetupVideoButton(attachCoachMarkKey: attachCoachMarkKey),
          if (showDisplay) ...[
            divider,
            SettingsExpandableSubsection(
              title: 'Display',
              child: _HaloDisplay(showPan: connectedDevice != null),
            ),
          ],
          if (!glassless) ...[
            divider,
            const SettingsExpandableSubsection(
              title: 'Guide',
              child: SettingsHaloGuideTopics(),
            ),
          ],
          if (hasSavedDevice) ...[
            divider,
            const SettingsExpandableSubsection(
              title: 'Troubleshooting',
              child: _HaloTroubleshooting(),
            ),
          ],
        ],
      ),
    );
  }
}

/// HUD font, plus text position while a Halo is connected.
class _HaloDisplay extends StatelessWidget {
  const _HaloDisplay({required this.showPan});

  final bool showPan;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SettingsHaloHudFontTile(),
        SettingsTheme.sectionDivider(context),
        const SettingsHaloConversationCaptionsTile(),
        if (showPan) ...[
          SettingsTheme.sectionDivider(context),
          const DisplayPanWidget(embedInCollapsible: true),
        ],
      ],
    );
  }
}

class _HaloTroubleshooting extends ConsumerWidget {
  const _HaloTroubleshooting();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final diagnostics = ref
        .read(bluetoothControllerProvider.notifier)
        .getPairingDiagnostics();
    final hasHybridConflict = diagnostics['has_hybrid_conflict'] == true;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasHybridConflict) ...[
          const _AndroidPairingDiagnosticsBanner(),
          const SizedBox(height: 8),
        ],
        SharedWidgetTheme.listTileSurface(
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
            leading: const Icon(Icons.bluetooth_disabled_outlined, size: 20),
            title: const Text('Reset Bluetooth pairing'),
            subtitle: Text(
              'Clears saved Halo pairing if connections fail repeatedly',
              style: SettingsTheme.captionSmall(context)
                  .copyWith(color: AppColors.textColorGrey),
            ),
            onTap: () => showBluetoothPairingResetDialog(context, ref),
          ),
        ),
        // Android-only: renders SizedBox.shrink on iOS.
        const SizedBox(height: 8),
        const SettingsBatteryExemptionTile(),
      ],
    );
  }
}

class _AndroidPairingDiagnosticsBanner extends StatelessWidget {
  const _AndroidPairingDiagnosticsBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: Colors.orange,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Conflicting pairing methods detected. Use Reset Bluetooth pairing below.',
              style: SettingsTheme.warningBody(context),
            ),
          ),
        ],
      ),
    );
  }
}
