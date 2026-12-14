import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/permissions/providers/permission_consent_provider.dart';
import 'package:noa/features/permissions/widgets/permission_consent_sheet.dart';

/// Mounts the permission consent sheet above the navigation shell overlay stack.
class PermissionConsentOverlayHost extends ConsumerWidget {
  const PermissionConsentOverlayHost({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showSheet = ref.watch(
      permissionConsentNotifierProvider.select((s) => s.showSheet),
    );
    if (!showSheet) {
      return const SizedBox.shrink();
    }
    return const PermissionConsentSheet();
  }
}
