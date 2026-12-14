import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/app_constants.dart';
import 'package:noa/core/constants/header_brand_constants.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/providers/page_controller_provider.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/core/theme/retro_animations.dart';
import 'package:noa/features/avatar/constants/avatar_map_layout_constants.dart';
import 'package:noa/features/avatar/models/avatar_event.dart';
import 'package:noa/features/avatar/providers/avatar_events_provider.dart';
import 'package:noa/features/avatar/providers/hero_avatar_layer_visibility_provider.dart';
import 'package:noa/features/avatar/widgets/avatar_callout_bubble.dart';
import 'package:noa/features/avatar/widgets/avatar_event_picker.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/features/overlay/providers/modal_layer_provider.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/providers/map_marker_ui_provider.dart';
import 'package:noa/features/world/providers/map_self_pin_providers.dart';
import 'package:noa/features/world/providers/map_zoom_level_provider.dart';
import 'package:noa/services/app_overlay_manager.dart';

/// Speech bubble centred above the hero avatar's head — the one callout for
/// everything that waits for the player there (evolution, Story Mode, …).
///
/// It reads only [avatarEventsProvider]. No events: no callout. One event owns
/// the callout: its own text, and a tap opens that flow. Two or more need the
/// player: a general line, and a tap opens [AvatarEventPicker] in the centre
/// of the screen so the player chooses.
///
/// Mounted once in the shell next to [PersistentAvatarLayer]; uses the same
/// [AvatarMapLayoutConstants] feet-anchored math so it tracks the sprite on
/// small and large phones. Hidden off the Home tab, on Global zoom, while a
/// modal or interactive overlay is open, while a map marker is focused, and
/// when the hero layer is hidden (unless the native self pin owns the hatched
/// avatar).
class AvatarEventCalloutLayer extends ConsumerStatefulWidget {
  const AvatarEventCalloutLayer({super.key});

  @override
  ConsumerState<AvatarEventCalloutLayer> createState() =>
      _AvatarEventCalloutLayerState();
}

class _AvatarEventCalloutLayerState
    extends ConsumerState<AvatarEventCalloutLayer> {
  /// Fraction of the sprite box the tail tip dips below its top edge.
  static const double _headOverlap = 0.10;

  bool _pickerOpen = false;

  /// Hidden callout = closed picker, so it never reappears on its own later.
  Widget _hidden() {
    _pickerOpen = false;
    return const SizedBox.shrink();
  }

  void _open(AvatarEvent event) {
    setState(() => _pickerOpen = false);
    openAvatarEvent(ref, event);
  }

  @override
  Widget build(BuildContext context) {
    final callout = avatarCalloutFor(ref.watch(avatarEventsProvider));
    if (callout == null) {
      return _hidden();
    }
    final heroVisible = ref.watch(heroAvatarLayerVisibleProvider);
    final hatchedExposed = ref.watch(exposeHatchedAvatarBytesProvider);
    if (!heroVisible && !hatchedExposed) {
      return _hidden();
    }
    final zoom = ref.watch(mapZoomLevelNotifierProvider);
    final homeChrome = ref.watch(mapHomeChromeProvider);
    final hasModal = ref.watch(
      modalLayerProvider.select((s) => s.hasActiveModal),
    );
    if (zoom == MapZoomLevel.global || !homeChrome || hasModal) {
      return _hidden();
    }
    // Games / Q&A / mini-app own the screen; NPC or friend focus pans the
    // camera off the hero — bubble returns once both clear.
    // Challenge prompt: no "Hey, lets talk" over the challenged player.
    final overlayActive =
        ref.watch(appOverlayManagerProvider) ||
        ref.watch(challengeWizardProvider.select((w) => w.isActive));
    final mapFocusedAway = ref.watch(mapPinSelfOnMapProvider);
    final hasMarkerSelection = ref.watch(
      mapMarkerUiProvider.select(
        (s) => s.selectedUserId != null || s.openProfile != null,
      ),
    );
    if (overlayActive || mapFocusedAway || hasMarkerSelection) {
      return _hidden();
    }
    if (!callout.isPicker) {
      _pickerOpen = false;
    }
    if (_pickerOpen) {
      return Positioned.fill(
        child: AvatarEventPicker(
          events: callout.choices,
          onPick: _open,
          onDismiss: () => setState(() => _pickerOpen = false),
        ),
      );
    }
    final single = callout.event;
    final tabPageController = ref.read(pageControllerProvider);
    return Positioned.fill(
      child: AnimatedBuilder(
        animation: tabPageController,
        builder: (context, child) {
          final page = HeaderBrandConstants.pageValue(tabPageController);
          final opacity = HeaderBrandConstants.sharedMapOpacity(page);
          final onHome =
              opacity > 0.9 &&
              (page - HeaderBrandConstants.homePageIndex).abs() < 0.02;
          return IgnorePointer(
            ignoring: !onHome,
            child: AnimatedOpacity(
              duration: RetroAnimationConfig.quickDuration,
              opacity: onHome ? 1.0 : 0.0,
              child: child,
            ),
          );
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxH = constraints.maxHeight;
            final maxW = constraints.maxWidth;
            if (!maxH.isFinite || maxH <= 0 || !maxW.isFinite || maxW <= 0) {
              return const SizedBox.shrink();
            }
            const avatarSize = AvatarMapLayoutConstants.homeAvatarSize;
            final feetY =
                maxH / 2 + AvatarMapLayoutConstants.homeFeetBelowCenter;
            final avatarTop = feetY - avatarSize;
            // Sprites carry transparent headroom: drop the tail tip into the
            // box so it touches the ears like the home chat bubble.
            final bottom = maxH - avatarTop - avatarSize * _headOverlap;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                // Same inset both sides so the bubble (and its centred tail)
                // stays over the avatar, also when a long post fills it.
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: bottom + 12,
                  child: Center(
                    child: _CalloutBadge(
                      label:
                          single?.calloutLabel ??
                          InteractionConstants.avatarCalloutChoose,
                      isBlue: single?.isBlue ?? false,
                      onTap: single == null
                          ? () => setState(() => _pickerOpen = true)
                          : () => _open(single),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CalloutBadge extends StatelessWidget {
  const _CalloutBadge({
    required this.label,
    required this.isBlue,
    required this.onTap,
  });

  final String label;
  final bool isBlue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Avatar: ${label.replaceAll('\n', ' ')}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AvatarCalloutBubble(
          isBlue: isBlue,
          tailCentered: true,
          borderRadius: 14,
          borderWidth: 1,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: AppTypography.body(
              context,
              fontSize: AppConstants.getResponsiveFontSize(15, context),
              fontWeight: FontWeight.w500,
              color: AvatarCalloutBubble.text(context, isBlue: isBlue),
            ),
          ),
        ),
      ),
    );
  }
}
