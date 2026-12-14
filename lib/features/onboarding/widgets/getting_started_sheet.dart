import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/header_brand_constants.dart';
import 'package:noa/core/providers/page_controller_provider.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/game/providers/play_hub_open_request_provider.dart';
import 'package:noa/features/library/providers/pending_program_create_provider.dart';
import 'package:noa/features/onboarding/models/getting_started_models.dart';
import 'package:noa/features/onboarding/providers/getting_started_provider.dart';
import 'package:noa/widgets/global/overlay_sheet_chrome.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

/// Opens the checklist. Actions run through the app's [ProviderContainer],
/// which outlives the sheet and the Home chip (the chip hides itself when the
/// chat expands, so its own ref may be gone by the time a row is tapped).
Future<void> showGettingStartedSheet(BuildContext context) {
  final container = ProviderScope.containerOf(context, listen: false);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => GettingStartedSheet(
      onItem: (item) => _runItem(sheetContext, container, item),
      onHide: () {
        container.read(gettingStartedProvider.notifier).dismiss();
        Navigator.of(sheetContext).pop();
      },
    ),
  );
}

/// What a row does. Rows that are just a place to go close the sheet so the
/// user can do it on Home.
void _runItem(
  BuildContext sheetContext,
  ProviderContainer container,
  GettingStartedItem item,
) {
  // startStory is never shown (kept only for saved ticks).
  if (item == GettingStartedItem.hatchAvatar ||
      item == GettingStartedItem.startStory) {
    return;
  }
  Navigator.of(sheetContext).pop();
  switch (item) {
    case GettingStartedItem.battleFriend:
      container.read(playHubOpenRequestProvider.notifier).request();
    case GettingStartedItem.makeMiniApp:
      // Straight into the new-app form, not just the MiniApps page.
      container.read(pendingProgramCreateProvider.notifier).request();
      container
          .read(pageControllerNavigatorProvider.notifier)
          .animateToPage(HeaderBrandConstants.miniAppPageIndex);
    // Retired rows, never shown.
    case GettingStartedItem.startStory:
    case GettingStartedItem.meetCharacter:
      break;
    // Nothing to open: say where to do it once the sheet is out of the way.
    case GettingStartedItem.talkToNoa:
      LocalNotification.showInfo(
        'Tap 👋 below and talk, or swipe up on 👋 to type.',
      );
    case GettingStartedItem.exploreWorld:
      LocalNotification.showInfo(
        'Pinch out on the map with two fingers to see the whole world.',
      );
    case GettingStartedItem.checkStats:
      LocalNotification.showInfo(
        'Tap your avatar on the map to see its stats.',
      );
    case GettingStartedItem.hatchAvatar:
      break;
  }
}

class GettingStartedSheet extends ConsumerWidget {
  const GettingStartedSheet({
    super.key,
    required this.onItem,
    required this.onHide,
  });

  final ValueChanged<GettingStartedItem> onItem;
  final VoidCallback onHide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(gettingStartedProvider);
    const textColor = AppColors.textOnLightIsland;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.8;

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: OverlaySheetChrome(
          shrinkWrap: true,
          child: Material(
            color: Colors.transparent,
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Getting started',
                      style: AppTypography.sectionTitle(
                        context,
                        fontSize: 16,
                      ).copyWith(color: textColor),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${state.doneCount} of ${state.total} done',
                      style: AppTypography.bodySmall(
                        context,
                        fontSize: 12,
                        color: AppColors.textSecondaryLight,
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final item in GettingStartedItem.displayOrder) ...[
                      _ItemRow(
                        item: item,
                        done: state.done.contains(item),
                        onTap: () => onItem(item),
                      ),
                      const SizedBox(height: 8),
                    ],
                    TextButton(
                      onPressed: onHide,
                      child: Text(
                        'Hide this list',
                        style: AppTypography.bodySmall(
                          context,
                          fontSize: 12,
                          color: AppColors.textSecondaryLight,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item, required this.done, required this.onTap});

  final GettingStartedItem item;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const textColor = AppColors.textOnLightIsland;
    final hint = item.hint;
    final status = done ? 'done' : 'to do';
    return Semantics(
      button: true,
      label: '${item.title}, $status. $hint',
      excludeSemantics: true,
      child: Material(
        color: AppColors.surfaceCardLight,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                _StatusBox(done: done),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style:
                            AppTypography.body(
                              context,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: textColor,
                            ).copyWith(
                              decoration: done
                                  ? TextDecoration.lineThrough
                                  : TextDecoration.none,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hint,
                        style: AppTypography.bodySmall(
                          context,
                          fontSize: 11,
                          color: AppColors.textSecondaryLight,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  item.pillar,
                  style: AppTypography.statLabel(
                    context,
                    fontSize: 10,
                    color: AppColors.textSecondaryLight,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusBox extends StatelessWidget {
  const _StatusBox({required this.done});

  final bool done;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: done ? AppColors.success : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: done ? AppColors.success : AppColors.textSecondaryLight,
          width: 2,
        ),
      ),
      child: Center(
        child: done
            ? const Icon(Icons.check, size: 16, color: AppColors.textOnPrimary)
            : null,
      ),
    );
  }
}
