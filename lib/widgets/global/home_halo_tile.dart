import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/onboarding/providers/coach_mark_keys_provider.dart';
import 'package:noa/features/onboarding/providers/noa_tutorial_provider.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:noa/widgets/global/home_candy_tile.dart';

/// Home dock tile that opens Settings (Halo, voice, account): the one way
/// in, setup tutorial included. Settings close by swiping the sheet down.
class HomeHaloTile extends ConsumerWidget {
  const HomeHaloTile({super.key});

  /// Opens Settings as a tap on the tile does. Also what the tile's setup
  /// spotlight runs, since the spotlight eats the tap.
  static void openSettings(WidgetRef ref, BuildContext context) {
    final tutorial = ref.read(noaTutorialProvider);
    // The spotlight owns the tap on a plain coach-mark step.
    if (tutorial.isCoachMarkStep) {
      return;
    }
    // "Open Settings" steps advance on the tap itself, without waiting for
    // the bubble's typewriter.
    if (tutorial.spotlightsHaloTile) {
      ref.read(noaTutorialProvider.notifier).forceAdvance();
    }
    // Setup runs on the full sheet (Scan / enroll spotlights are measured
    // on it); other tutorial steps keep Noa's bubble above the sheet.
    final keepBubbleVisible =
        tutorial.isActive &&
        !tutorial.spotlightsHaloTile &&
        !tutorial.isHaloCoachBlocking;
    ref
        .read(settingsOverlayOpenProvider.notifier)
        .openWithTargetPx(
          keepBubbleVisible ? MediaQuery.sizeOf(context).height - 220 : 2000,
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return HomeCandyTile(
      key: ref.watch(coachMarkKeysProvider).haloTileKey,
      color: AppColors.candyPurple,
      glyph: '👓',
      label: 'Halo',
      semanticLabel: 'Halo and settings',
      onTap: () => openSettings(ref, context),
    );
  }
}
