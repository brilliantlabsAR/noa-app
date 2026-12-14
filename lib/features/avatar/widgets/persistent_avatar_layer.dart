import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/features/avatar/avatar.dart';
import 'package:noa/widgets/remote_network_image.dart';
import 'package:noa/features/avatar/widgets/hatch_blast_phase.dart';
import 'package:noa/features/avatar/constants/avatar_map_layout_constants.dart';
import 'package:noa/features/avatar/embryo/embryo_avatar_state.dart';
import 'package:noa/features/avatar/embryo/hatching_state_provider.dart';
import 'package:noa/features/avatar/genesis/genesis_inbox.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/avatar/growth_hud_state_provider.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/onboarding/providers/coach_mark_keys_provider.dart';
import 'package:noa/features/onboarding/providers/genesis_hatch_nudge_provider.dart';
import 'package:noa/core/state/user_info_provider.dart';
import 'package:noa/features/avatar/providers/hatched_avatar_gate_profile.dart';
import 'package:noa/features/avatar/providers/hero_avatar_layer_visibility_provider.dart';
import 'package:noa/widgets/noa_avatar_loader.dart';
import 'package:noa/services/app_overlay_manager.dart';

// ─── Layout & animation constants ────────────────────────────────────────────

/// Hero avatar size on Home (kept for hatching sprites sized to design).
const double _kEmbryoSize = AvatarMapLayoutConstants.homeAvatarSize;

/// Duration for the [AnimatedSwitcher] between embryo stages.
const Duration _kEmbryoSwitchDuration = Duration(milliseconds: 800);

/// Duration of the avatar reveal (scale-pop) animation.
const Duration _kRevealDuration = Duration(milliseconds: 900);

/// Initial scale for the avatar reveal pop. The avatar already faded in
/// full-size under the dissipating blast ([HatchBlastPhase]) — start there.
const double _kRevealScaleStart = 1.0;

/// Overshoot scale for the avatar reveal pop.
const double _kRevealScaleOvershoot = 1.08;

// ─── _EmbryoFallback ─────────────────────────────────────────────────────────

/// Displays the embryo sprite for users who have not completed the Genesis
/// questionnaire.
///
/// Feet-down in the avatar box so map baseline matches hatched sprites.
class _EmbryoFallback extends ConsumerWidget {
  const _EmbryoFallback({required this.size});

  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final displayedStage = ref.watch(chatOverlayDisplayedEmbryoStageProvider);
    final v3State = ref.watch(chatOverlayV3StateProvider);

    // When all questions are complete and the stage counter has reached the name
    // step, lock to the final waiting sprite; otherwise clamp to the valid range.
    final stage =
        (v3State.isComplete && displayedStage >= GenesisV3Steps.nameStep)
        ? EmbryoStage.values[GenesisV3Steps.finalEmbryoStage]
        : EmbryoStage.values[displayedStage.clamp(
            0,
            GenesisV3Steps.maxEmbryoDisplayStage,
          )];

    return AnimatedSwitcher(
      duration: _kEmbryoSwitchDuration,
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(
            begin: 0.9,
            end: 1.0,
          ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOut)),
          child: child,
        ),
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Image.asset(
          'assets/images/embryo/stage_${stage.index}.png',
          key: ValueKey(stage),
          width: size,
          height: size,
          fit: BoxFit.contain,
          isAntiAlias: false,
          filterQuality: FilterQuality.none,
          errorBuilder: (_, _, _) => Image.asset(
            'assets/images/embryo/stage_0.png',
            width: size,
            height: size,
            fit: BoxFit.contain,
            isAntiAlias: false,
            filterQuality: FilterQuality.none,
          ),
        ),
      ),
    );
  }
}

// ─── PersistentAvatarLayer ────────────────────────────────────────────────────

/// A persistent avatar overlay rendered on every screen except login/onboarding.
class PersistentAvatarLayer extends ConsumerStatefulWidget {
  const PersistentAvatarLayer({super.key});

  @override
  ConsumerState<PersistentAvatarLayer> createState() =>
      _PersistentAvatarLayerState();
}

class _PersistentAvatarLayerState extends ConsumerState<PersistentAvatarLayer> {
  /// One-shot per missing-bytes episode — a per-frame invalidate here would
  /// storm rebuilds (invalidate → async rebuild → parent rebuild → invalidate).
  /// Periodic retry during blast/reveal is owned by [HatchBlastPhase.onPrefetch].
  bool _bytesRefreshRequested = false;

  /// Last avatar bytes shown, and whose. A new picture loading by URL keeps
  /// this one on screen (same person only) instead of the loader.
  Uint8List? _lastShownBytes;
  String? _lastShownUserId;

  void _postFrame(VoidCallback callback) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) callback();
    });
  }

  void _requestBytesRefreshOnce() {
    if (_bytesRefreshRequested) {
      return;
    }
    _bytesRefreshRequested = true;
    _postFrame(() {
      ref.invalidate(cachedAvatarBytesProvider);
    });
  }

  @override
  Widget build(BuildContext context) {
    // Hide avatar during encounter VS / opponent reveal / combat phases so the
    // EncounterChatOverlay can occupy the avatar slot instead.
    final encounterSlice = ref.watch(
      encounterControllerProvider.select(
        (s) => (status: s.status, chatPhase: s.chatPhase),
      ),
    );
    if (_shouldHideForEncounter(
      encounterSlice.status,
      encounterSlice.chatPhase,
    )) {
      return const SizedBox.shrink();
    }

    // Use .value to keep previous bytes while a new fetch is in-flight, which
    // avoids an embryo flash during background avatar refreshes.
    final cachedBytesAsync = ref.watch(cachedAvatarBytesProvider);
    final avatarBytes = cachedBytesAsync.value;
    final hasBytes = avatarBytes != null && avatarBytes.isNotEmpty;
    // Another account (or signed out): forget the last picture at once.
    final userId = ref.watch(currentUserIdProvider);
    if (userId != _lastShownUserId) {
      _lastShownBytes = null;
      _lastShownUserId = userId;
    }
    // Only a finished load for this account, never a value kept from before.
    if (hasBytes && userId != null && !cachedBytesAsync.isLoading) {
      _lastShownBytes = avatarBytes;
    }
    final previousBytes = userId != null ? _lastShownBytes : null;

    final v3State = ref.watch(chatOverlayV3StateProvider);
    final genesisIsNotStarted = v3State == GenesisV3State.notStarted;

    final hatchingPhase = ref.watch(hatchingStateProvider);

    final profile = ref.watch(hatchedGateProfileProvider);
    final expectAvatarBytes = ref.watch(exposeHatchedAvatarBytesProvider);

    // Prefer bytes; fall back to CDN URL so we never stick on embryo+loader
    // when the profile already has an avatar URL (same idea as Growth HUD).
    final avatarUrl =
        ref.watch(currentUserAvatarUrlProvider) ?? profile?.resolvedAvatarUrl;
    final avatarCacheKey =
        ref.watch(currentUserAvatarCacheKeyProvider) ??
        profile?.resolvedAvatarCacheKey;
    final hasUrl =
        expectAvatarBytes && avatarUrl != null && avatarUrl.isNotEmpty;
    final bool hasAvatar = hasBytes || hasUrl;
    if (hasAvatar) {
      // Bytes/URL arrived — allow a future missing-bytes episode to refresh.
      _bytesRefreshRequested = false;
    }
    final AvatarSource? avatarSource;
    if (hasBytes) {
      avatarSource = AvatarSource.bytes(avatarBytes);
    } else if (hasUrl) {
      avatarSource = AvatarSource.url(avatarUrl);
    } else {
      avatarSource = null;
    }
    // Never fall back to embryo during/after hatch — that feels like a
    // regression. Prefer local bytes / CDN cache; silent empty only while
    // first-time fetch races the blast loop.
    const fallbackBehavior = AvatarFallbackBehavior.none;

    // Paint-ready = decoded/cached pixels available this frame (not merely a URL).
    final paintReady =
        hasBytes ||
        (avatarUrl != null &&
            hasUrl &&
            RemoteNetworkImage.cachedBytes(avatarUrl) != null);

    // Returning hatched users remounting must not cancel a live first-hatch
    // blast. Profile sync can look named before the ceremony plays.
    final returningHatched = profileGenesisNamingComplete(profile);

    final isGrowthHudOpen = ref.watch(growthHudOpenProvider);
    final showHatchNudge = ref.watch(genesisHatchNudgeProvider);

    // Hero box only for pre-hatch / first-hatch blast — see provider.
    if (!ref.watch(heroAvatarLayerVisibleProvider)) {
      return const SizedBox.shrink();
    }
    // Game encounters (PvP / PvE / challenge) draw both avatars themselves;
    // an NPC talking takes the avatar slot for its own portrait.
    final overlayKind = ref.watch(activeOverlayKindProvider);
    // A talk with no portrait (Noa speaking) leaves the slot to the player.
    final encounterOverlay =
        overlayKind == ActiveOverlayKind.encounter ||
        (overlayKind == ActiveOverlayKind.npcTalk &&
            ref.watch(npcTalkHasPortraitProvider));
    if (encounterOverlay && !hatchingPhase.locksHeroLayout) {
      return const SizedBox.shrink();
    }

    final hatchingLocksLayout = hatchingPhase.locksHeroLayout;

    // When Growth HUD opens, this layer fades/slides up while [GrowthHudTopSlot]
    // continues the same avatar into the Attributes view.
    final media = MediaQuery.of(context);

    return MediaQuery(
      data: media.copyWith(viewInsets: EdgeInsets.zero),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxH = constraints.maxHeight;
          final maxW = constraints.maxWidth;
          if (!maxH.isFinite || maxH <= 0 || !maxW.isFinite || maxW <= 0) {
            return const SizedBox.shrink();
          }

          // Hero layout only — the map's self pin is native (see gate above).
          const avatarSize = AvatarMapLayoutConstants.homeAvatarSize;
          final feetY = maxH / 2 + AvatarMapLayoutConstants.homeFeetBelowCenter;
          final avatarLeft = (maxW - avatarSize) / 2;
          final layoutDuration = hatchingLocksLayout
              ? Duration.zero
              : AvatarMapLayoutConstants.layoutAnimation;

          return AnimatedOpacity(
            duration: isGrowthHudOpen
                ? const Duration(milliseconds: 120)
                : const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            opacity: isGrowthHudOpen ? 0.0 : 1.0,
            child: AnimatedSlide(
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
              offset: isGrowthHudOpen ? const Offset(0, -0.28) : Offset.zero,
              child: IgnorePointer(
                ignoring: isGrowthHudOpen,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AnimatedPositioned(
                      duration: layoutDuration,
                      curve: Curves.easeOutCubic,
                      left: avatarLeft,
                      width: avatarSize,
                      top: feetY - avatarSize,
                      height: avatarSize,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned(
                            left: 0,
                            right: 0,
                            top: -36,
                            child: IgnorePointer(
                              child: AnimatedOpacity(
                                duration: const Duration(milliseconds: 220),
                                opacity: showHatchNudge && !isGrowthHudOpen
                                    ? 1
                                    : 0,
                                child: const Text(
                                  'Tap to meet your avatar',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    shadows: [
                                      Shadow(
                                        color: Colors.black54,
                                        blurRadius: 8,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned.fill(
                            child: KeyedSubtree(
                              key: ref.read(coachMarkKeysProvider).avatarKey,
                              child: _buildHatchingContent(
                                context: context,
                                hatchingPhase: hatchingPhase,
                                hasAvatar: hasAvatar,
                                expectAvatarBytes: expectAvatarBytes,
                                avatarSource: avatarSource,
                                fallbackBehavior: fallbackBehavior,
                                genesisIsNotStarted: genesisIsNotStarted,
                                v3State: v3State,
                                returningHatched: returningHatched,
                                avatarSize: avatarSize,
                                paintReady: paintReady,
                                avatarUrl: hasUrl ? avatarUrl : null,
                                avatarCacheKey: avatarCacheKey,
                                previousBytes: previousBytes,
                              ),
                            ),
                          ),
                          // Body-only hit target (matches overlay Attributes tap).
                          Positioned(
                            left:
                                avatarSize *
                                (1 -
                                    AvatarMapLayoutConstants
                                        .attributesHitWidthFraction) /
                                2,
                            bottom: 0,
                            width:
                                avatarSize *
                                AvatarMapLayoutConstants
                                    .attributesHitWidthFraction,
                            height:
                                avatarSize *
                                AvatarMapLayoutConstants
                                    .attributesHitHeightFraction,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                FocusScope.of(context).unfocus();
                                final nudge = ref.read(
                                  genesisHatchNudgeProvider,
                                );
                                if (nudge) {
                                  ref
                                      .read(genesisHatchNudgeProvider.notifier)
                                      .hide();
                                  unawaited(
                                    ref
                                        .read(
                                          chatOverlayNotifierProvider.notifier,
                                        )
                                        .startQueuedGenesisHatchIfReady(),
                                  );
                                  return;
                                }
                                ref
                                    .read(growthHudOpenProvider.notifier)
                                    .toggle();
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  static bool _shouldHideForEncounter(
    EncounterStatus status,
    EncounterChatPhase? chatPhase,
  ) =>
      (status == EncounterStatus.introPrompt &&
          chatPhase != EncounterChatPhase.challengePrompt &&
          chatPhase != EncounterChatPhase.declined) ||
      status == EncounterStatus.combat ||
      status == EncounterStatus.victory ||
      status == EncounterStatus.defeat;

  Widget _buildAvatarDisplay({
    required AvatarSource? source,
    required AvatarFallbackBehavior fallbackBehavior,
    String? cacheKey,
    Uint8List? previousBytes,
  }) => AvatarDisplay(
    reservedTop: 0,
    reservedBottom: 0,
    alignment: AvatarAlignment.bottom,
    heightFraction: 1.0,
    bottomBaselinePadding: 0,
    source: source,
    cacheKey: cacheKey,
    fallbackBehavior: fallbackBehavior,
    ignorePointers: true,
    previousBytes: previousBytes,
  );

  Widget _buildHatchingContent({
    required BuildContext context,
    required HatchingPhase hatchingPhase,
    required bool hasAvatar,
    required bool expectAvatarBytes,
    required AvatarSource? avatarSource,
    required AvatarFallbackBehavior fallbackBehavior,
    required bool genesisIsNotStarted,
    required GenesisV3State v3State,
    required bool returningHatched,
    required bool paintReady,
    required String? avatarUrl,
    String? avatarCacheKey,
    Uint8List? previousBytes,
    double avatarSize = _kEmbryoSize,
  }) {
    final embryo = _EmbryoFallback(size: avatarSize);

    switch (hatchingPhase) {
      case HatchingPhase.idle:
        // Gate closed → embryo. Named returning users never take this branch.
        if (!expectAvatarBytes) {
          return embryo;
        }

        if (!hasAvatar) {
          // Refresh the bytes pipeline once (not CurrentUserAvatarNotifier —
          // that no-ops when a URL already exists).
          _requestBytesRefreshOnce();
          // Already have avatar + name (cache / identity) — loader, not embryo.
          // Held back a moment: on a normal launch the bytes arrive first.
          return DelayedNoaAvatarLoader(width: avatarSize, height: avatarSize);
        }

        // Outcome case is now handled higher up in build() so AnimatedSwitcher
        // persists in the widget tree. This branch is only reached in non-outcome.
        return _buildAvatarDisplay(
          source: avatarSource,
          fallbackBehavior: fallbackBehavior,
          cacheKey: avatarCacheKey,
          previousBytes: previousBytes,
        );

      case HatchingPhase.waitingForAvatar:
        // Returning / cached: leave hatch ceremony; show avatar without blast.
        if (returningHatched && hasAvatar) {
          _postFrame(() {
            if (ref.read(hatchingStateProvider) != HatchingPhase.idle) {
              ref.read(hatchingStateProvider.notifier).complete();
            }
          });
          return _buildAvatarDisplay(
            source: avatarSource,
            fallbackBehavior: fallbackBehavior,
            cacheKey: avatarCacheKey,
          );
        }
        // First hatch: skip stuck loader and go into blast → reveal.
        if (hasAvatar) {
          _postFrame(() {
            if (ref.read(hatchingStateProvider) ==
                HatchingPhase.waitingForAvatar) {
              ref.read(hatchingStateProvider.notifier).startBlast();
            }
          });
          return embryo;
        }
        return _EmbryoWithLoader(embryo: embryo);

      case HatchingPhase.blasting:
        return HatchBlastPhase(
          size: avatarSize,
          paintReady: paintReady,
          avatar: hasAvatar
              ? _buildAvatarDisplay(
                  source: avatarSource,
                  fallbackBehavior: fallbackBehavior,
                  cacheKey: avatarCacheKey,
                )
              : null,
          avatarUrl: avatarUrl,
          onPrefetch: () {
            ref.invalidate(cachedAvatarBytesProvider);
          },
          onReveal: ref.read(hatchingStateProvider.notifier).startReveal,
        );

      case HatchingPhase.revealingAvatar:
        // Hold on blast loop until paint-ready — never snap back to embryo.
        // HatchBlastPhase.onPrefetch retries per loop; no per-frame invalidate.
        if (!paintReady) {
          _requestBytesRefreshOnce();
          return HatchBlastPhase(
            size: avatarSize,
            paintReady: paintReady,
            avatar: hasAvatar
                ? _buildAvatarDisplay(
                    source: avatarSource,
                    fallbackBehavior: fallbackBehavior,
                    cacheKey: avatarCacheKey,
                  )
                : null,
            avatarUrl: avatarUrl,
            onPrefetch: () {
              ref.invalidate(cachedAvatarBytesProvider);
            },
            // Bytes/LRU may land mid-loop → parent rebuilds into reveal.
            // If we hit the loop cap, settle idle rather than trap the UI.
            onReveal: ref.read(hatchingStateProvider.notifier).complete,
            loopUntilReady: true,
          );
        }
        return _AvatarRevealAnimation(
          onComplete: ref.read(hatchingStateProvider.notifier).complete,
          child: _buildAvatarDisplay(
            source: avatarSource,
            fallbackBehavior: fallbackBehavior,
            cacheKey: avatarCacheKey,
          ),
        );
    }
  }
}

class _EmbryoWithLoader extends StatelessWidget {
  const _EmbryoWithLoader({required this.embryo});

  final Widget embryo;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [embryo, const CircularProgressIndicator()],
  );
}

// ─── _AvatarRevealAnimation ───────────────────────────────────────────────────

/// Scale-pop + fade entrance animation used when the avatar is first revealed.
class _AvatarRevealAnimation extends StatefulWidget {
  const _AvatarRevealAnimation({required this.onComplete, required this.child});

  final VoidCallback onComplete;
  final Widget child;

  @override
  State<_AvatarRevealAnimation> createState() => _AvatarRevealAnimationState();
}

class _AvatarRevealAnimationState extends State<_AvatarRevealAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(vsync: this, duration: _kRevealDuration);

    _scale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: _kRevealScaleStart,
          end: _kRevealScaleOvershoot,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 60,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: _kRevealScaleOvershoot,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 40,
      ),
    ]).animate(_controller);

    _controller.forward().then((_) {
      if (mounted) {
        widget.onComplete();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (_, child) => Transform.scale(scale: _scale.value, child: child),
    child: widget.child,
  );
}
