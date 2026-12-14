import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/avatar/constants/growth_hud_layout_constants.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/world/theme/world_theme.dart';
import 'package:noa/services/realtime/realtime_connection_service.dart';
import 'package:noa/widgets/global/home_action_capsule.dart';

/// Small pill above the chat bar when the realtime socket (live map, friend
/// and game events) has been down for a while in the foreground. Voice, NPCs
/// and PvP use other connections and keep working, so the copy talks about
/// live updates, not Noa. The map keeps painting its MMKV cache. Walking
/// drops the socket for a few seconds at a time; those never show it.
///
/// The socket retries on its own, so the pill only informs: once per outage,
/// for [_visibleFor], then it gets out of the way until the next outage.
class MapOfflineBanner extends ConsumerStatefulWidget {
  const MapOfflineBanner({super.key});

  static const Duration _showAfter = Duration(seconds: 20);
  static const Duration _visibleFor = Duration(seconds: 5);

  @override
  ConsumerState<MapOfflineBanner> createState() => _MapOfflineBannerState();
}

class _MapOfflineBannerState extends ConsumerState<MapOfflineBanner> {
  Timer? _showTimer;
  Timer? _hideTimer;
  bool _visible = false;
  bool _retrying = false;

  /// Shown already for the current outage.
  bool _shownThisOutage = false;

  @override
  void dispose() {
    _showTimer?.cancel();
    _hideTimer?.cancel();
    super.dispose();
  }

  void _syncVisibility({required bool connected, required bool foreground}) {
    final down = !connected && foreground;
    if (!down) {
      _showTimer?.cancel();
      _showTimer = null;
      _hideTimer?.cancel();
      _hideTimer = null;
      if (connected) {
        _shownThisOutage = false;
      }
      if (_visible) {
        // Deferred: build() must not setState synchronously.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _visible) {
            setState(() {
              _visible = false;
              _retrying = false;
            });
          }
        });
      }
      return;
    }
    if (_visible || _showTimer != null || _shownThisOutage) {
      return;
    }
    _showTimer = Timer(MapOfflineBanner._showAfter, () {
      _showTimer = null;
      if (!mounted) {
        return;
      }
      _shownThisOutage = true;
      setState(() => _visible = true);
      _hideTimer = Timer(MapOfflineBanner._visibleFor, () {
        _hideTimer = null;
        if (mounted && _visible && !_retrying) {
          setState(() => _visible = false);
        }
      });
    });
  }

  Future<void> _retry() async {
    if (_retrying) {
      return;
    }
    setState(() => _retrying = true);
    try {
      await ref.read(realtimeConnectionServiceProvider.notifier).reconnectNow();
      await ref.read(profileProvider.notifier).reload();
    } catch (_) {
      // The pill stays up; the socket keeps retrying on its own.
    } finally {
      if (mounted) {
        setState(() {
          _retrying = false;
          _visible = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final connected = ref.watch(
      realtimeConnectionServiceProvider.select((s) => s.isConnected),
    );
    final foreground = ref.watch(
      appStateManagerProvider.select((s) => s.isForeground),
    );
    _syncVisibility(connected: connected, foreground: foreground);
    if (!_visible) {
      return const SizedBox.shrink();
    }

    final media = MediaQuery.of(context);
    final bottomPad =
        media.padding.bottom +
        GrowthHudLayoutConstants.chatInputBottomMargin +
        GrowthHudLayoutConstants.chatInputBarHeight +
        12 +
        // Above the 👾 / 🛠️ capsule, so "Tap to retry" is never covered.
        HomeActionCapsule.homeReserve;

    return Positioned(
      left: 20,
      right: 20,
      bottom: bottomPad + media.viewInsets.bottom,
      child: Material(
        color: WorldTheme.motionBannerBackground,
        elevation: 6,
        shadowColor: Colors.black54,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _retrying ? null : _retry,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: Row(
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  color: WorldTheme.motionBannerHeart,
                  size: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Live updates paused',
                        style: WorldTheme.motionBannerTitle(context),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _retrying
                            ? 'Reconnecting…'
                            : 'The map may be out of date. Tap to retry.',
                        style: WorldTheme.motionBannerMessage(context),
                      ),
                    ],
                  ),
                ),
                if (_retrying)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: WorldTheme.motionBannerHeart,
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
