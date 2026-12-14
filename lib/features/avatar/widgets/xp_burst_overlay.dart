import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:logging/logging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/constants/sound_asset_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/utils/app_haptics.dart';
import 'package:noa/features/avatar/constants/avatar_map_layout_constants.dart';
import 'package:noa/features/avatar/providers/xp_burst_provider.dart';
import 'package:noa/features/avatar/services/xp_burst_halo_display.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/services/halo_charging_sleep.dart';
import 'package:noa/services/route_aware_sound_service.dart';
import 'package:noa/services/standby_coordinator.dart';

final _log = Logger('XpBurstOverlay');

/// Small Mario-style "ka-ching": one "+XP" pops just above the player's
/// avatar with a bounce and a few pixel sparkles, then floats up and fades.
/// Never intercepts taps.
class XpBurstOverlay extends ConsumerStatefulWidget {
  const XpBurstOverlay({super.key});

  @override
  ConsumerState<XpBurstOverlay> createState() => _XpBurstOverlayState();
}

class _XpBurstOverlayState extends ConsumerState<XpBurstOverlay>
    with WidgetsBindingObserver {
  /// After an encounter goes away, how long its own close path gets to raise
  /// the burst before an owed one is shown instead.
  static const _owedFlushDelay = Duration(milliseconds: 700);

  /// Longest the Halo coin waits for the glass; later it would be stale.
  static const _haloCoinMaxWait = Duration(seconds: 20);

  /// Longest the coin sound waits for a spoken reply to finish.
  static const _coinSpeechMaxWait = Duration(seconds: 10);

  int _nextId = 0;
  int _lastHandledToken = 0;

  /// A burst that waited for an encounter to end: shown however long it took.
  int _deferredToken = 0;
  ({int id, String text})? _pop;
  Timer? _owedFlushTimer;

  /// Coin sound held until the agent stops speaking (see [_playCoin]).
  ProviderSubscription<bool>? _coinSpeechSub;
  Timer? _coinSpeechTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual(encounterControllerProvider.select((s) => s.encounterId), (
      previous,
      next,
    ) {
      if (previous == null || previous.isEmpty || previous == next) {
        return;
      }
      _owedFlushTimer?.cancel();
      _owedFlushTimer = Timer(_owedFlushDelay, () {
        if (mounted) {
          ref.read(xpBurstProvider.notifier).flushOwed();
        }
      });
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _owedFlushTimer?.cancel();
    _cancelDeferredCoin();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(xpBurstProvider.notifier).restampPending();
    }
  }

  void _consume(XpBurstSignal burst, {required bool show}) {
    _lastHandledToken = burst.token;
    if (!show) {
      _log.info('[XP] ${burst.source.name} burst dropped as stale');
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      if (show) {
        _start(burst);
      }
      ref.read(xpBurstProvider.notifier).clear();
    });
  }

  void _start(XpBurstSignal burst) {
    _log.info('[XP] phone pop ${burst.source.name} "${burst.text}"');
    AppHaptics.reward();
    final encounterId = ref.read(encounterControllerProvider).encounterId;
    final encounterActive = encounterId != null && encounterId.isNotEmpty;
    final standby = ref.read(standbyCoordinatorProvider.notifier);
    if (!encounterActive &&
        standby.isInStandby &&
        !ref.read(haloChargingSleepProvider).isAsleep) {
      unawaited(_showFromStandby(burst.text, standby));
    } else {
      _playCoin();
      unawaited(_showOnHaloWhenFree(burst.text));
    }
    setState(() {
      _pop = (id: _nextId++, text: burst.text);
    });
  }

  /// The Halo coin waits for the glass: speech or a sting holds it, and the
  /// outcome burst fires while its encounter is still closing.
  Future<void> _showOnHaloWhenFree(String text) async {
    final display = ref.read(displayControllerProvider.notifier);
    await display.showWhenGlassFree(
      'XP coin "$text"',
      () => XpBurstHaloDisplay.show(display, text, encounterActive: false),
      waitWhile: () {
        final encounterId = ref.read(encounterControllerProvider).encounterId;
        return encounterId != null && encounterId.isNotEmpty;
      },
      stillWanted: () => mounted,
      drawsOverConversation: true,
      maxWait: _haloCoinMaxWait,
    );
  }

  void _playCoin() {
    // Never over a spoken reply: on Halo the clip would cut into its audio.
    // Hold it until the reply ends instead, up to [_coinSpeechMaxWait].
    if (!ref.read(agentSpeakingProvider)) {
      _cancelDeferredCoin();
      ref.read(routeAwareSoundServiceProvider).play(SoundAssetConstants.xpCoin);
      return;
    }
    if (_coinSpeechSub != null) {
      return;
    }
    _log.info('[XP] coin sound deferred — agent speaking');
    final heldAt = DateTime.now();
    _coinSpeechSub = ref.listenManual<bool>(agentSpeakingProvider, (
      _,
      speaking,
    ) {
      if (speaking || !mounted) {
        return;
      }
      _cancelDeferredCoin();
      _log.info(
        '[XP] coin sound played late '
        '(${DateTime.now().difference(heldAt).inMilliseconds} ms)',
      );
      ref.read(routeAwareSoundServiceProvider).play(SoundAssetConstants.xpCoin);
    });
    _coinSpeechTimer = Timer(_coinSpeechMaxWait, () {
      if (_coinSpeechSub == null) {
        return;
      }
      _cancelDeferredCoin();
      _log.info(
        '[XP] coin sound dropped — agent still speaking after '
        '${_coinSpeechMaxWait.inSeconds}s',
      );
    });
  }

  void _cancelDeferredCoin() {
    _coinSpeechSub?.close();
    _coinSpeechSub = null;
    _coinSpeechTimer?.cancel();
    _coinSpeechTimer = null;
  }

  /// Halo's screen is off in standby: wake it briefly, show the burst, then
  /// the coin, and put it back. Sending the coin first played it choppy into
  /// a sleeping Halo with a blank glass.
  Future<void> _showFromStandby(String text, StandbyCoordinator standby) async {
    final display = ref.read(displayControllerProvider.notifier);
    final wake = await XpBurstHaloDisplay.wakeForBurst(standby);
    if (wake.awake) {
      await XpBurstHaloDisplay.show(display, text, encounterActive: false);
    }
    if (!mounted) {
      return;
    }
    _playCoin();
    if (wake.wokeFromStandby) {
      await Future<void>.delayed(XpBurstHaloDisplay.glanceHold);
      await standby.reenterStandbyAfterGlance();
    }
  }

  void _onPopDone(int id) {
    if (!mounted || _pop?.id != id) {
      return;
    }
    setState(() {
      _pop = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final burst = ref.watch(xpBurstProvider);
    final encounterStatus = ref.watch(
      encounterControllerProvider.select((s) => s.status),
    );

    if (burst.isPending && burst.token != _lastHandledToken) {
      final blockedByEncounter =
          !burst.source.outsideEncounter &&
          encounterStatus != EncounterStatus.idle;
      if (blockedByEncounter) {
        // Another encounter is up: wait for it to end, then show.
        if (_deferredToken != burst.token) {
          _log.info(
            '[XP] ${burst.source.name} burst held — encounter overlay up '
            '($encounterStatus)',
          );
        }
        _deferredToken = burst.token;
      } else {
        final ageMs = DateTime.now().millisecondsSinceEpoch - burst.createdAtMs;
        final stale =
            burst.token != _deferredToken &&
            (burst.createdAtMs == 0 ||
                ageMs > XpBurstController.staleAfter.inMilliseconds);
        _consume(burst, show: !stale);
      }
    }

    final pop = _pop;
    if (pop == null) {
      return const SizedBox.shrink();
    }
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    return Positioned.fill(
      child: IgnorePointer(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // The avatar's feet sit [homeFeetBelowCenter] below centre for
            // both the hero sprite and the native map pin (camera padding),
            // so its head is one avatar height above that.
            final headY =
                constraints.maxHeight / 2 +
                AvatarMapLayoutConstants.homeFeetBelowCenter -
                AvatarMapLayoutConstants.homeAvatarSize;
            return Stack(
              children: [
                _XpPop(
                  key: ValueKey('xp_pop:${pop.id}'),
                  id: pop.id,
                  text: pop.text,
                  anchorY: max(0, headY),
                  reduceMotion: reduceMotion,
                  onDone: _onPopDone,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Pop up with a little overshoot, settle, then drift up and fade.
class _XpPop extends StatefulWidget {
  const _XpPop({
    super.key,
    required this.id,
    required this.text,
    required this.anchorY,
    required this.reduceMotion,
    required this.onDone,
  });

  final int id;
  final String text;

  /// Screen y the label's baseline rests on (just above the avatar's head).
  final double anchorY;
  final bool reduceMotion;
  final ValueChanged<int> onDone;

  @override
  State<_XpPop> createState() => _XpPopState();
}

class _XpPopState extends State<_XpPop> with SingleTickerProviderStateMixin {
  static const _total = Duration(milliseconds: 1200);

  /// Timeline fractions of [_total].
  static const _popEnd = 0.15;
  static const _settleEnd = 0.27;
  static const _fadeStart = 0.55;

  static const _popRise = 22.0;
  static const _floatRise = 34.0;
  static const _labelHeight = 30.0;

  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: _total);
    _c.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onDone(widget.id);
      }
    });
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Vertical offset above [anchorY] and scale for timeline position [t].
  ({double lift, double scale}) _motion(double t) {
    if (widget.reduceMotion) {
      return (lift: 0, scale: 1);
    }
    if (t < _popEnd) {
      final p = Curves.easeOutCubic.transform(t / _popEnd);
      return (lift: _popRise * p, scale: 0.55 + 0.6 * p);
    }
    if (t < _settleEnd) {
      final p = Curves.easeInOut.transform(
        (t - _popEnd) / (_settleEnd - _popEnd),
      );
      return (lift: _popRise - 8 * p, scale: 1.15 - 0.15 * p);
    }
    final p = Curves.easeOut.transform((t - _settleEnd) / (1 - _settleEnd));
    return (lift: _popRise - 8 + _floatRise * p, scale: 1);
  }

  double _opacity(double t) {
    if (t < 0.06) {
      return t / 0.06;
    }
    if (t < _fadeStart) {
      return 1;
    }
    return (1 - (t - _fadeStart) / (1 - _fadeStart)).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final label = _XpLabel(text: widget.text);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = _c.value;
        final m = _motion(t);
        return Positioned(
          left: 0,
          right: 0,
          top: widget.anchorY - _labelHeight - m.lift,
          height: _labelHeight,
          child: Opacity(
            opacity: _opacity(t),
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                if (!widget.reduceMotion) _Sparkles(t: t / _settleEnd),
                Transform.scale(scale: m.scale, child: child),
              ],
            ),
          ),
        );
      },
      child: label,
    );
  }
}

/// Six square pixel sparkles that burst out from the label and fade.
class _Sparkles extends StatelessWidget {
  const _Sparkles({required this.t});

  /// 0 → 1 over the burst; nothing drawn after 1.
  final double t;

  static const _count = 6;
  static const _size = 4.0;

  @override
  Widget build(BuildContext context) {
    if (t >= 1) {
      return const SizedBox.shrink();
    }
    final p = Curves.easeOutCubic.transform(t.clamp(0.0, 1.0));
    final fade = (1 - t).clamp(0.0, 1.0);
    return SizedBox(
      width: 0,
      height: 0,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = 0; i < _count; i++)
            Builder(
              builder: (context) {
                final angle = (i / _count) * pi * 2 - pi / 2;
                final r = 18 + 22 * p;
                return Positioned(
                  left: cos(angle) * r * 1.6 - _size / 2,
                  top: sin(angle) * r - _size / 2,
                  child: Opacity(
                    opacity: fade,
                    child: Container(
                      width: _size,
                      height: _size,
                      color: i.isEven
                          ? AppColors.tertiary
                          : AppColors.textOnPrimary,
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

/// Coin-yellow pixel "+XP" with a hard dark outline, readable on any map.
class _XpLabel extends StatelessWidget {
  const _XpLabel({required this.text});

  final String text;

  static const _outline = AppColors.textPrimaryLight;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontFamily: AppFonts.pixel,
        fontSize: 22,
        height: 1.0,
        fontWeight: FontWeight.w700,
        letterSpacing: 1,
        color: AppColors.tertiary,
        shadows: [
          Shadow(offset: Offset(2, 0), color: _outline),
          Shadow(offset: Offset(-2, 0), color: _outline),
          Shadow(offset: Offset(0, 2), color: _outline),
          Shadow(offset: Offset(0, -2), color: _outline),
          Shadow(offset: Offset(2, 3), color: _outline),
        ],
      ),
    );
  }
}
