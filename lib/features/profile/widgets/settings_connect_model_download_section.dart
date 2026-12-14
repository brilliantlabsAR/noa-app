import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/bluetooth/widgets/connect_model_checklist_panel.dart';

/// Download-only block that replaces the connection panel after LiveKit connects.
///
/// Halo fullOnDevice includes vision in the checklist and combined %.
/// Phone stays voice-only. Shared chrome with Halo modal.
class SettingsConnectModelDownloadSection extends ConsumerWidget {
  const SettingsConnectModelDownloadSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: 10),
        ConnectModelChecklistPanel(downloadPhase: true),
      ],
    );
  }
}
