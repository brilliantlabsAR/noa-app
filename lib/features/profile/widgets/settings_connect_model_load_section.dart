import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/bluetooth/widgets/connect_model_checklist_panel.dart';

/// Load-only block that replaces the connection panel after downloads finish.
///
/// Halo connect includes VLM warm so the user waits before speak.
/// Phone/glassless stays voice-only. Shared chrome with Halo modal.
class SettingsConnectModelLoadSection extends ConsumerWidget {
  const SettingsConnectModelLoadSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: 10),
        ConnectModelChecklistPanel(downloadPhase: false),
      ],
    );
  }
}
