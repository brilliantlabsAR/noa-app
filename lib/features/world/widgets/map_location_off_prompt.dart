import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/retro_animations.dart';
import 'package:noa/features/avatar/constants/avatar_map_layout_constants.dart';
import 'package:noa/features/onboarding/providers/location_gate_provider.dart';
import 'package:noa/features/world/providers/map_location_off_tap_provider.dart';
import 'package:noa/features/world/theme/world_theme.dart';

/// Pill under the hero avatar's feet while location is off (denied,
/// services off, or the player chose "Not now"). The map itself stays a
/// plain surface; everything that does not need location keeps working. Tap
/// asks the OS once more, or opens Settings when only Settings can turn it on.
///
/// Never shows on its own: only a tap on the empty map
/// ([mapLocationOffTapProvider]) shows it, for [_showFor], then it fades
/// away. An automatic note after the player turned location down reads as
/// asking them to reconsider.
class MapLocationOffPrompt extends ConsumerStatefulWidget {
  const MapLocationOffPrompt({super.key});

  @override
  ConsumerState<MapLocationOffPrompt> createState() =>
      _MapLocationOffPromptState();
}

class _MapLocationOffPromptState extends ConsumerState<MapLocationOffPrompt> {
  static const String _title = 'Location is off';
  static const String _message =
      'Turn it on to see yourself, friends, and encounters on the map.';
  static const String _action = 'Turn on';

  /// Gap between the avatar's feet and the pill.
  static const double _gapBelowFeet = 12;

  static const Duration _showFor = Duration(seconds: 3);

  Timer? _hideTimer;
  bool _shown = false;

  void _showBriefly() {
    _hideTimer?.cancel();
    _shown = true;
    _hideTimer = Timer(_showFor, () {
      if (mounted) {
        setState(() => _shown = false);
      }
    });
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Only a tap on the empty map shows the note (the player tried to use
    // the map).
    ref.listen<int>(mapLocationOffTapProvider, (_, _) {
      if (mounted) {
        setState(_showBriefly);
      }
    });
    final visible = ref.watch(
      locationGateProvider.select((g) => g.isOff && !g.showsGateUi),
    );
    if (!visible) {
      _hideTimer?.cancel();
      _hideTimer = null;
      _shown = false;
      return const SizedBox.shrink();
    }
    final requesting = ref.watch(
      locationGateProvider.select((g) => g.requesting),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        // Hero avatar feet sit at centre + homeFeetBelowCenter — keep the
        // pill clear of the sprite on every screen height.
        final top =
            constraints.maxHeight / 2 +
            AvatarMapLayoutConstants.homeFeetBelowCenter +
            _gapBelowFeet;
        return Stack(
          children: [
            Positioned(
              top: top,
              left: 0,
              right: 0,
              child: IgnorePointer(
                ignoring: !_shown,
                child: AnimatedOpacity(
                  opacity: _shown ? 1 : 0,
                  duration: RetroAnimationConfig.quickDuration,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Material(
                          color: WorldTheme.motionBannerBackground,
                          elevation: 6,
                          shadowColor: Colors.black54,
                          borderRadius: BorderRadius.circular(16),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: requesting
                                ? null
                                : () => ref
                                      .read(locationGateProvider.notifier)
                                      .turnOn(),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.location_off_rounded,
                                        color: WorldTheme.motionBannerHeart,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 8),
                                      // Wraps instead of pushing "Turn on"
                                      // off the pill on narrow phones.
                                      Flexible(
                                        child: Text(
                                          _title,
                                          style: WorldTheme.motionBannerMessage(
                                            context,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Text(
                                        _action,
                                        style:
                                            WorldTheme.motionBannerTitle(
                                              context,
                                            ).copyWith(
                                              color:
                                                  WorldTheme.motionBannerHeart,
                                            ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _message,
                                    style: WorldTheme.motionBannerMessage(
                                      context,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
