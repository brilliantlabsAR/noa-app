import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/providers/router_provider.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/features/avatar/genesis/genesis_entry_coordinator.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/home/widgets/home_notification_stack.dart';
import 'package:noa/features/onboarding/gates/onboarding_flow_gates.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';

/// Returns `true` when genesis is complete (caller may proceed).
///
/// If incomplete, navigates home and starts/resumes genesis, then returns
/// `false` so the gated action is skipped.
Future<bool> ensureGenesisCompletedForFeature(Ref ref) async {
  final profile = ref.read(profileProvider).value;
  final completed =
      profile?.isGenesisCompleted == true ||
      OnboardingFlowGates.genesisReadyForHaloAsk(profile) ||
      (profile != null &&
          (profile.level > 0 || profile.avatarName.trim().isNotEmpty));
  if (completed) {
    return true;
  }
  await navigateToHomeForGenesisEntry(ref);
  await ref.read(chatOverlayNotifierProvider.notifier).startOrResumeGenesis();
  return false;
}

/// Widget-side entry point — same behavior as [ensureGenesisCompletedForFeature].
extension GenesisFeatureGateWidgetRef on WidgetRef {
  Future<bool> ensureGenesisCompletedForFeature() async {
    final profile = read(profileProvider).value;
    final completed =
        profile?.isGenesisCompleted == true ||
        OnboardingFlowGates.genesisReadyForHaloAsk(profile) ||
        (profile != null &&
            (profile.level > 0 || profile.avatarName.trim().isNotEmpty));
    if (completed) {
      return true;
    }
    read(goRouterProvider).go(RouteConstants.avatar);
    read(notificationStackExpandedProvider.notifier).collapse();
    await read(chatOverlayNotifierProvider.notifier).startOrResumeGenesis();
    return false;
  }
}
