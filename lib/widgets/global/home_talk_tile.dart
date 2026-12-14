import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/home/widgets/home_talk_disc.dart';
import 'package:noa/widgets/global/home_candy_tile.dart';

/// The dock's Talk tile, with the old 👋 disc's states: pink 👋 while idle,
/// black once tapped (👋 while connecting, moving bars while talking, label
/// "Stop"), red when the mic failed, and a spinner while Noa is busy with
/// something else (the tap then does nothing).
class HomeTalkTile extends ConsumerWidget {
  const HomeTalkTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final voice = watchHomeVoice(ref);
    final busy = ref.watch(
      chatOverlayNotifierProvider.select(
        (o) =>
            o.state != ChatOverlayState.hidden &&
            o.cinematicText != null &&
            !o.showingQuestionnaire,
      ),
    );
    final live = voice.conversing || voice.connecting;
    final failed = !live && voice.error;
    final spinning = !live && !failed && busy;
    final Color color;
    final Widget face;
    if (failed) {
      color = AppColors.micError;
      face = const Icon(
        Icons.error_outline_rounded,
        color: Colors.white,
        size: 26,
      );
    } else if (spinning) {
      color = AppColors.candyBlue;
      face = const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2.2,
          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
        ),
      );
    } else if (voice.conversing) {
      color = Colors.black;
      face = const _TalkBars();
    } else {
      color = live ? Colors.black : AppColors.candyPink;
      face = const Text(
        '👋',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 26, height: 1),
      );
    }
    return HomeCandyTile(
      color: color,
      label: voice.conversing ? 'Stop' : 'Talk',
      semanticLabel: voice.conversing ? 'Stop talking to Noa' : 'Talk to Noa',
      haptic: false,
      onTap: () {
        if (spinning) {
          return;
        }
        HapticFeedback.mediumImpact();
        tapHomeVoice(context, ref);
      },
      child: face,
    );
  }
}

/// Four white bars rising and falling while Noa listens or talks; still
/// with Reduce Motion.
class _TalkBars extends StatefulWidget {
  const _TalkBars();

  @override
  State<_TalkBars> createState() => _TalkBarsState();
}

class _TalkBarsState extends State<_TalkBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  static const int _count = 4;
  static const double _barWidth = 3.5;
  static const double _maxHeight = 18;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
      _c.value = 0.25;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The bars animate every frame for the whole conversation; keep their
    // repaints off the dock's layer.
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < _count; i++) ...[
                if (i > 0) const SizedBox(width: 3),
                Container(
                  width: _barWidth,
                  height:
                      _maxHeight *
                      (0.35 +
                          0.65 *
                              math
                                  .sin((_c.value * 2 + i * 0.37) * math.pi)
                                  .abs()),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(_barWidth / 2),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
