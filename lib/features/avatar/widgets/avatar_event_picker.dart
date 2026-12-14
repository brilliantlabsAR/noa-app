import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/app_constants.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/avatar/models/avatar_event.dart';
import 'package:noa/features/avatar/widgets/avatar_callout_bubble.dart';
import 'package:noa/features/world/utils/world_marker_avatar.dart';

/// Centre-of-screen list of bubbles, one per waiting event — the player picks
/// which one to open. Tap outside closes it.
///
/// Rows use the callout's own bubble; the staggered slide-up entrance is the
/// one the old home notification list had.
class AvatarEventPicker extends StatefulWidget {
  const AvatarEventPicker({
    super.key,
    required this.events,
    required this.onPick,
    required this.onDismiss,
  });

  final List<AvatarEvent> events;
  final ValueChanged<AvatarEvent> onPick;
  final VoidCallback onDismiss;

  @override
  State<AvatarEventPicker> createState() => _AvatarEventPickerState();
}

class _AvatarEventPickerState extends State<AvatarEventPicker>
    with SingleTickerProviderStateMixin {
  static const double _maxRowWidth = 360;

  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
  )..forward();

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final events = widget.events;
    return Semantics(
      container: true,
      label: 'Choose what to open',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onDismiss,
        child: ColoredBox(
          color: Colors.black.withValues(alpha: 0.65),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 24,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _maxRowWidth),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < events.length; i++) ...[
                        if (i > 0) const SizedBox(height: 12),
                        _entranceFor(
                          i,
                          _EventRow(
                            event: events[i],
                            onTap: () => widget.onPick(events[i]),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Staggered slide-up + fade-in per row.
  Widget _entranceFor(int index, Widget child) {
    final delay = (index * 0.10).clamp(0.0, 0.40);
    final end = (delay + 0.60).clamp(0.0, 1.0);
    return AnimatedBuilder(
      animation: _entrance,
      builder: (_, child) {
        final t = Interval(
          delay,
          end,
          curve: Curves.easeOutBack,
        ).transform(_entrance.value);
        return Transform.translate(
          offset: Offset(0, 20 * (1 - t)),
          child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
        );
      },
      child: child,
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, required this.onTap});

  final AvatarEvent event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = AvatarCalloutBubble.text(context, isBlue: event.isBlue);
    return Semantics(
      button: true,
      label: '${event.title}: ${event.subtitle}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AvatarCalloutBubble(
          isBlue: event.isBlue,
          showTail: false,
          borderRadius: 14,
          borderWidth: 1,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: _withAvatar(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  event.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.statLabel(context, color: color),
                ),
                const SizedBox(height: 6),
                Text(
                  event.subtitle,
                  style: AppTypography.body(
                    context,
                    fontSize: AppConstants.getResponsiveFontSize(15, context),
                    fontWeight: FontWeight.w500,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// PvP rows: the opponent's avatar on the left.
  Widget _withAvatar(Widget text) {
    final opponent = event.opponent;
    if (opponent == null) {
      return text;
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        WorldDiscoverRowAvatar(
          isGenesisCompleted: opponent.isGenesisCompleted,
          genesisOnboardingStep: opponent.genesisOnboardingStep,
          avatarUrl: opponent.avatar,
          avatarId: opponent.avatarId,
          avatarVersion: opponent.avatarVersion,
          userId: opponent.userId,
          size: 40,
        ),
        const SizedBox(width: 12),
        Flexible(child: text),
      ],
    );
  }
}
