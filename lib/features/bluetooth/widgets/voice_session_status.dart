import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/services/conversation_coordinator.dart';

/// Compact voice-session label + icon for Halo and glassless connection UI.
typedef VoiceSessionVisual = ({String label, IconData icon, Color color});

/// Trailing icon button on the voice banner: play opens a note, stop ends a
/// note or a conversation.
typedef VoiceSessionAction = ({
  IconData icon,
  String tooltip,
  VoidCallback onTap,
});

const _idleWakeWordLabel = "Say 'Hey Noa'";
const _idleWakeSubtitle =
    "To talk to Noa, say 'Hey Noa'. To capture for memory, tap Halo's button or Capture below.";
const _noteTakingLabel = 'Capturing for memory…';
const _noteTakingSubtitle =
    "Capturing this conversation for memory. Tap Halo's button or stop to finish.";
const _offlineLabel = 'Voice Inactive';

/// Play → start capturing for memory (VAS idle only). Stop → end an open note
/// or the current conversation. Null when nothing is actionable.
VoiceSessionAction? voiceSessionActionFor({
  required ConversationPhase phase,
  required bool agentSpeaking,
  required bool isNoteTakingActive,
  required VoidCallback onStartCapture,
  required VoidCallback onStopCapture,
  required VoidCallback onEndConversation,
  bool isSessionOffline = false,
  @visibleForTesting bool? isVasOverride,
}) {
  if (isSessionOffline) {
    return null;
  }
  final isVas = isVasOverride ?? VasCapability.isSupported();
  if (isNoteTakingActive) {
    return (
      icon: Icons.stop_rounded,
      tooltip: 'Stop capturing for memory',
      onTap: onStopCapture,
    );
  }
  final idle =
      phase == ConversationPhase.idle || phase == ConversationPhase.timedOut;
  if (idle && !agentSpeaking) {
    if (!isVas) {
      return null;
    }
    return (
      icon: Icons.play_arrow_rounded,
      tooltip: 'Start capturing for memory',
      onTap: onStartCapture,
    );
  }
  return (
    icon: Icons.stop_rounded,
    tooltip: 'End conversation',
    onTap: onEndConversation,
  );
}

bool _isIdleWakeCue(VoiceSessionVisual status) {
  return status.label == _idleWakeWordLabel;
}

bool _isNoteTakingCue(VoiceSessionVisual status) {
  return status.label == _noteTakingLabel;
}

bool _isOfflineCue(VoiceSessionVisual status) {
  return status.label == _offlineLabel;
}

VoiceSessionVisual voiceSessionVisualFor({
  required ConversationPhase phase,
  required bool agentSpeaking,
  String? toolActivityLabel,
  bool isNoteTakingActive = false,
  bool isSessionOffline = false,
  @visibleForTesting bool? isVasOverride,
}) {
  if (isSessionOffline) {
    return (
      label: _offlineLabel,
      icon: Icons.mic_off_outlined,
      color: Colors.blueGrey,
    );
  }

  final isVas = isVasOverride ?? VasCapability.isSupported();

  // Soft latency mask from tool_activity / awaiting-reply — never overrides
  // speaking, and never while the user turn is still open (mid-pause UX).
  final toolLabel = toolActivityLabel?.trim();
  final userTurnOpen =
      phase == ConversationPhase.userSpeaking ||
      phase == ConversationPhase.awaitingUserSpeech;
  if (toolLabel != null &&
      toolLabel.isNotEmpty &&
      !agentSpeaking &&
      phase != ConversationPhase.agentSpeaking &&
      !userTurnOpen) {
    return (
      label: toolLabel,
      icon: Icons.hourglass_top_rounded,
      color: Colors.orange,
    );
  }

  if (isVas) {
    if (isNoteTakingActive &&
        (phase == ConversationPhase.idle ||
            phase == ConversationPhase.timedOut)) {
      return (
        label: _noteTakingLabel,
        icon: Icons.auto_awesome,
        color: AppColors.accent,
      );
    }

    return switch (phase) {
      ConversationPhase.idle || ConversationPhase.timedOut => (
        label: _idleWakeWordLabel,
        icon: Icons.hearing,
        color: Colors.blueGrey,
      ),
      ConversationPhase.awaitingUserSpeech => (
        label: 'Listening…',
        icon: Icons.graphic_eq,
        color: Colors.green,
      ),
      ConversationPhase.awaitingAgent => (
        label: 'Noa is thinking…',
        icon: Icons.hourglass_top_rounded,
        color: Colors.orange,
      ),
      // Mid-sentence pauses stay "Listening" — "Heard you" felt like sent/waiting.
      ConversationPhase.userSpeaking => (
        label: 'Listening…',
        icon: Icons.graphic_eq,
        color: Colors.green,
      ),
      ConversationPhase.agentSpeaking => (
        label: 'Noa is speaking…',
        icon: Icons.volume_up_rounded,
        color: Colors.purple,
      ),
      ConversationPhase.postResponse => (
        label: 'Follow-up…',
        icon: Icons.graphic_eq,
        color: Colors.teal,
      ),
    };
  }

  if (agentSpeaking) {
    return (
      label: 'Noa is speaking…',
      icon: Icons.volume_up_rounded,
      color: Colors.purple,
    );
  }
  if (phase == ConversationPhase.awaitingAgent) {
    return (
      label: 'Noa is thinking…',
      icon: Icons.hourglass_top_rounded,
      color: Colors.orange,
    );
  }
  if (phase == ConversationPhase.userSpeaking) {
    return (label: 'Listening…', icon: Icons.graphic_eq, color: Colors.green);
  }
  if (isNoteTakingActive) {
    return (
      label: _noteTakingLabel,
      icon: Icons.auto_awesome,
      color: AppColors.accent,
    );
  }
  return (label: 'Listening…', icon: Icons.mic, color: Colors.green);
}

/// Shared Voice status chip for settings Halo / Phone connection panels.
class VoiceSessionStatusBanner extends StatelessWidget {
  const VoiceSessionStatusBanner({
    super.key,
    required this.status,
    this.action,
  });

  final VoiceSessionVisual status;

  /// Optional play/stop button on the right (see [voiceSessionActionFor]).
  final VoiceSessionAction? action;

  @override
  Widget build(BuildContext context) {
    if (_isOfflineCue(status)) {
      return _OfflineVoiceBanner(status: status);
    }
    if (_isNoteTakingCue(status)) {
      return _NoteTakingActiveBanner(action: action);
    }
    if (_isIdleWakeCue(status)) {
      return _IdleWakeWordBanner(action: action);
    }
    return _ActiveVoiceBanner(status: status, action: action);
  }
}

/// Icon-only play / stop control at the trailing edge of a voice banner.
class _VoiceActionButton extends StatelessWidget {
  const _VoiceActionButton({required this.action, required this.color});

  final VoiceSessionAction action;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: IconButton(
        onPressed: action.onTap,
        tooltip: action.tooltip,
        icon: Icon(action.icon, color: color, size: 22),
        visualDensity: VisualDensity.compact,
        style: IconButton.styleFrom(
          backgroundColor: color.withValues(alpha: 0.12),
          shape: const CircleBorder(),
          minimumSize: const Size(36, 36),
        ),
      ),
    );
  }
}

class _ActiveVoiceBanner extends StatelessWidget {
  const _ActiveVoiceBanner({required this.status, this.action});

  final VoiceSessionVisual status;
  final VoiceSessionAction? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: status.color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: status.color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(status.icon, color: status.color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Voice',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                  ),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  layoutBuilder: (currentChild, previousChildren) {
                    return Stack(
                      alignment: Alignment.centerLeft,
                      children: <Widget>[
                        ...previousChildren.where(
                          (child) => child.key != currentChild?.key,
                        ),
                        ?currentChild,
                      ],
                    );
                  },
                  child: Text(
                    status.label,
                    key: ValueKey('${status.label}_${status.icon.codePoint}'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: status.color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (action != null)
            _VoiceActionButton(action: action!, color: status.color),
        ],
      ),
    );
  }
}

/// Offline banner: clean, non-pulsing status when session is disconnected or off.
class _OfflineVoiceBanner extends StatelessWidget {
  const _OfflineVoiceBanner({required this.status});

  final VoiceSessionVisual status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      // Settings cards: no outline, a thin shadow on a light surface.
      decoration: BoxDecoration(
        color: AppColors.islandSurface(context),
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(
            status.icon,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Voice',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  status.label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Idle how-to: wake-word line + attractive static sparkle badge (Halo and Phone Settings).
class _IdleWakeWordBanner extends StatelessWidget {
  const _IdleWakeWordBanner({this.action});

  final VoiceSessionAction? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.accent.withValues(alpha: 0.15),
            ),
            child: const Icon(
              Icons.auto_awesome,
              color: AppColors.accent,
              size: 14,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Voice',
                  style: AppTypography.caption(context, fontSize: 10).copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary(context),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _idleWakeWordLabel,
                  style: AppTypography.body(
                    context,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _idleWakeSubtitle,
                  style: AppTypography.caption(context)
                      .copyWith(color: AppColors.textSecondary(context)),
                ),
                if (action != null) ...[
                  const SizedBox(height: 10),
                  _CaptureActionChip(action: action!),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Labelled capture control under the wake-word copy, kept apart from the
/// "Say 'Hey Noa'" line so it does not read as "start a conversation".
class _CaptureActionChip extends StatelessWidget {
  const _CaptureActionChip({required this.action});

  final VoiceSessionAction action;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Semantics(
        button: true,
        label: action.tooltip,
        child: Material(
          color: AppColors.accent.withValues(alpha: 0.12),
          shape: StadiumBorder(
            side: BorderSide(color: AppColors.accent.withValues(alpha: 0.4)),
          ),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: action.onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 14, 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(action.icon, color: AppColors.accent, size: 18),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Capture for memory',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                      style: AppTypography.body(
                        context,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Active Note-Taking: live pulsing dot indicating ambient notes are being recorded.
class _NoteTakingActiveBanner extends StatelessWidget {
  const _NoteTakingActiveBanner({this.action});

  final VoiceSessionAction? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          const _WakeWordPulseDot(),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Voice',
                  style: AppTypography.caption(context, fontSize: 10).copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _noteTakingLabel,
                  style: AppTypography.body(
                    context,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _noteTakingSubtitle,
                  style: AppTypography.caption(context)
                      .copyWith(color: AppColors.textSecondary(context)),
                ),
              ],
            ),
          ),
          if (action != null)
            _VoiceActionButton(action: action!, color: AppColors.accent),
        ],
      ),
    );
  }
}

class _WakeWordPulseDot extends StatefulWidget {
  const _WakeWordPulseDot();

  @override
  State<_WakeWordPulseDot> createState() => _WakeWordPulseDotState();
}

class _WakeWordPulseDotState extends State<_WakeWordPulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = (1 - math.cos(_controller.value * 2 * math.pi)) * 0.5;
          return Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.accent.withValues(alpha: 0.28 + 0.72 * t),
              boxShadow: [
                BoxShadow(
                  color: AppColors.accent.withValues(alpha: 0.18 + 0.32 * t),
                  blurRadius: 6 + 4 * t,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
