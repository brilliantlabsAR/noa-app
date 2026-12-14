import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/app_update/constants/app_update_copy.dart';
import 'package:noa/features/app_update/constants/app_update_store_links.dart';
import 'package:noa/features/app_update/providers/app_update_provider.dart';
import 'package:noa/models/api/app_version_check_response.dart';
import 'package:noa/widgets/noa_prompt_card.dart';
import 'package:url_launcher/url_launcher.dart';

/// Full-screen update gate matching [LocationBlockerOverlay] styling.
///
/// Force mode: non-dismissible — user must update.
/// Soft mode: dismissible via Later or tapping the dimmed barrier.
class ForceUpdateOverlay extends ConsumerWidget {
  const ForceUpdateOverlay({required this.isForceUpdate, super.key});

  final bool isForceUpdate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final updateState = ref.watch(appUpdateNotifierProvider);
    final response = updateState.response;
    if (response == null) {
      return const SizedBox.shrink();
    }

    final title = isForceUpdate
        ? AppUpdateCopy.forceTitle
        : AppUpdateCopy.softTitle;
    final message = response.message.trim().isEmpty
        ? AppUpdateCopy.defaultMessage
        : response.message.trim();

    return Positioned.fill(
      child: Material(
        color: Colors.black.withValues(alpha: 0.72),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: isForceUpdate
              ? null
              : () => ref
                    .read(appUpdateNotifierProvider.notifier)
                    .dismissSoftUpdate(),
          child: SafeArea(
            child: Center(
              child: GestureDetector(
                onTap: () {},
                child: NoaPromptCard(
                  icon: Icons.system_update_rounded,
                  title: title,
                  message: message,
                  primaryLabel: AppUpdateCopy.updateNow,
                  onPrimary: () => _openStore(response),
                  secondaryLabel: isForceUpdate ? null : AppUpdateCopy.later,
                  onSecondary: isForceUpdate
                      ? null
                      : () => ref
                            .read(appUpdateNotifierProvider.notifier)
                            .dismissSoftUpdate(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openStore(AppVersionCheckResponse response) async {
    // Backend URL when valid, hardcoded store listing otherwise — the force
    // gate must always have a working way forward.
    final url = AppUpdateStoreLinks.resolveUpdateUrl(response.updateUrl);
    try {
      final launched = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!launched && url != AppUpdateStoreLinks.platformListing) {
        await launchUrl(
          Uri.parse(AppUpdateStoreLinks.platformListing),
          mode: LaunchMode.externalApplication,
        );
      }
    } catch (_) {
      if (url != AppUpdateStoreLinks.platformListing) {
        try {
          await launchUrl(
            Uri.parse(AppUpdateStoreLinks.platformListing),
            mode: LaunchMode.externalApplication,
          );
        } catch (_) {}
      }
    }
  }
}
