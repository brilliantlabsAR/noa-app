import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/utils/app_haptics.dart';
import 'package:noa/features/world/services/user_wave_repository.dart';
import 'package:noa/features/world/theme/world_theme.dart';
import 'package:noa/models/user_wave.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

/// 👋 on a player's card, friend or not: one tap and they get
/// "`name` says 👋". After a wave it reads "Waved 👋" until the server
/// allows the next one.
class ProfileWaveButton extends ConsumerStatefulWidget {
  const ProfileWaveButton({
    super.key,
    required this.userId,
    required this.wave,
    required this.fontSize,
  });

  final String userId;

  /// From the player's profile; a fresh read replaces it.
  final UserWaveState wave;
  final double fontSize;

  @override
  ConsumerState<ProfileWaveButton> createState() => _ProfileWaveButtonState();
}

class _ProfileWaveButtonState extends ConsumerState<ProfileWaveButton> {
  late UserWaveState _wave = widget.wave;
  bool _sending = false;

  /// Fires when the wait ends, so "Waved" turns back into "Wave" while the
  /// card stays open.
  Timer? _waitTimer;

  @override
  void initState() {
    super.initState();
    _armWaitTimer();
  }

  @override
  void dispose() {
    _waitTimer?.cancel();
    super.dispose();
  }

  void _armWaitTimer() {
    _waitTimer?.cancel();
    _waitTimer = null;
    final next = _wave.nextAllowedAt;
    if (_wave.canWave || next == null) {
      return;
    }
    final wait = next.difference(DateTime.now().toUtc());
    if (wait <= Duration.zero) {
      return;
    }
    _waitTimer = Timer(wait, () {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void didUpdateWidget(ProfileWaveButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A newer profile read wins, except over a wave being sent right now.
    if (!identical(oldWidget.wave, widget.wave) && !_sending) {
      _wave = widget.wave;
      _armWaitTimer();
    }
  }

  Future<void> _send() async {
    if (_sending) {
      return;
    }
    setState(() => _sending = true);
    try {
      final next = await ref
          .read(userWaveRepositoryProvider)
          .wave(widget.userId);
      AppHaptics.notify();
      if (mounted) {
        setState(() => _wave = next);
        _armWaitTimer();
      }
    } on ApiException catch (e) {
      if (!mounted) {
        return;
      }
      if (e.statusCode == 429) {
        // Already waved (another device, or a second tap): same end state.
        setState(() => _wave = const UserWaveState(canWave: false));
        _armWaitTimer();
      } else if (e.statusCode == 403) {
        LocalNotification.showError("You can't wave at this player.");
      } else {
        LocalNotification.showError("Couldn't wave. Please try again.");
      }
    } catch (_) {
      if (mounted) {
        LocalNotification.showError("Couldn't wave. Please try again.");
      }
    } finally {
      if (mounted) {
        setState(() => _sending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final canWave = _wave.canWaveAt(DateTime.now());
    final enabled = canWave && !_sending;
    return Semantics(
      button: true,
      enabled: enabled,
      label: canWave ? 'Wave' : 'Waved',
      // The label already says it; do not read the button's words too.
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? _send : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          // 44 px tall hit area around a compact pill.
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.center,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: canWave
                  ? WorldTheme.profileButtonPrimary
                  : WorldTheme.profileButtonPrimary.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(18),
            ),
            child: _sending
                ? SizedBox(
                    width: widget.fontSize + 4,
                    height: widget.fontSize + 4,
                    child: const CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : Text(
                    canWave ? '👋 Wave' : 'Waved 👋',
                    maxLines: 1,
                    style: WorldTheme.friendProfileButtonLabel(
                      context,
                      fontSize: widget.fontSize,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
