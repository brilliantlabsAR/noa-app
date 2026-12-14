part of 'package:noa/features/game/providers/encounter_controller.dart';

/// End of combat, the outcome, exit and the encounter pictures on the glasses.
mixin _EncounterOutcomeMixin on Notifier<EncounterState>, _EncounterStateMixin {
  @override
  void _endCombat() {
    // PvP only: [_pendingPvpOutcome] from is_winner + battle_over.
    _log.info('_endCombat called.');
    final EncounterStatus outcome;
    if (_pendingPvpOutcome != null) {
      outcome = _pendingPvpOutcome!;
      _pendingPvpOutcome = null;
    } else {
      _log.warning(
        '_endCombat: PvP missing is_winner outcome — defaulting to defeat',
      );
      outcome = EncounterStatus.defeat;
    }
    _enterOutcome(outcome);
  }

  void _enterOutcome(EncounterStatus outcome) {
    if (outcome != EncounterStatus.victory &&
        outcome != EncounterStatus.defeat) {
      return;
    }

    _outcomeOverlayTimer?.cancel();
    _outcomeOverlayTimer = null;
    _cancelCombatStepTimer();

    final endingLine = _pendingNpcEndingLine;
    _pendingNpcEndingLine = null;
    state = state.copyWith(
      status: outcome,
      showOutcomeOverlay: true,
      clearLastNarrative: true,
      npcEndingLine: endingLine,
      clearNpcEndingLine: endingLine == null,
    );
    // The badge is on screen now: this is when the result counts as seen.
    if (state.isPvp) {
      _markPvpResultSeen(state.pvpChallengeId);
    }
    ref
        .read(xpBurstProvider.notifier)
        .markOwed(state.isPvp ? XpBurstSource.pvp : XpBurstSource.npc);

    // Show win/lose image on glasses (image-only, persists until exitEncounter)
    _sendOutcomeToGlasses(outcome);

    // Collapse chat overlay so it doesn't cover the outcome screen.
    ref.read(chatOverlayNotifierProvider.notifier).collapseOverlay();

    // Show Growth HUD.
    ref.read(growthHudOpenProvider.notifier).open();

    ref.invalidate(profileProvider);
    ref.invalidate(friendsListProvider);

    _outcomeOverlayTimer = Timer(const Duration(minutes: 3), () {
      if (state.status == EncounterStatus.victory ||
          state.status == EncounterStatus.defeat) {
        if (state.isPvp) {
          // PvP: no victory video to show — fully exit to restore conversing mode.
          exitEncounter();
        } else {
          // PvE: keep encounter active for the victory video; just hide overlay.
          state = state.copyWith(showOutcomeOverlay: false);
        }
      }
    });
  }

  /// Sends the win or lose image to the glasses when the encounter ends.
  /// Uses [sendRasterizedEncounter] with empty text so the image persists
  /// until [exitEncounter] calls [clearEncounterDisplay].
  /// Ending on the glasses, from the opponent's side like the phone: their
  /// `win` pose when the viewer lost, `lose` when the viewer won. A tie or
  /// an NPC keeps no pose; without one the WIN / LOSE / TIE badge shows.
  void _sendOutcomeToGlasses(EncounterStatus outcome) {
    final isWin = !state.pvpDraw && outcome == EncounterStatus.victory;
    final opponentWon = !state.pvpDraw && outcome == EncounterStatus.defeat;
    final assetPath = state.pvpDraw
        ? 'assets/images/pvc/itsatie.png'
        : isWin
        ? 'assets/images/pvc/youwin.png'
        : 'assets/images/pvc/youlose.png';
    final opponent = state.data?.opponent;
    final snapshotId = state.encounterId;
    // The ending replaces any portrait still loading for this encounter.
    _glassesSendGen++;
    // No Halo (Phone mode, not connected): nothing to wait for, so the sting
    // is not held back by pose fetches for a glass that does not exist.
    if (!ref.read(displayControllerProvider.notifier).canSendToHaloDisplay) {
      _outcomeGlassesSend = null;
      return;
    }

    _outcomeGlassesSend = Future(() async {
      final display = ref.read(displayControllerProvider.notifier);
      try {
        String? poseUrl;
        if (opponent != null && state.isPvp && !state.pvpDraw) {
          final poses = await _opponentPoses(opponent, wait: _portraitPoseWait);
          poseUrl =
              poses[opponentWon
                  ? EncounterOpponent.poseWin
                  : EncounterOpponent.poseLose];
        }
        if (state.encounterId != snapshotId) {
          return;
        }
        if (poseUrl != null) {
          final poseBytes = await _opponentImageBytes(poseUrl);
          if (state.encounterId != snapshotId) {
            return;
          }
          if (poseBytes != null && poseBytes.isNotEmpty) {
            await display.showEncounterWhenGlassFree(
              poseBytes,
              opponent!.name,
              stillWanted: () => state.encounterId == snapshotId,
            );
            return;
          }
          _log.fine('[HALO] outcome pose unavailable — badge fallback');
        }
        final data = await rootBundle.load(assetPath);
        await display.showImageWhenGlassFree(
          data.buffer.asUint8List(),
          stillWanted: () => state.encounterId == snapshotId,
        );
      } catch (e) {
        _log.fine('_sendOutcomeToGlasses failed: $e');
      }
    });
  }

  /// Leaves encounter mode entirely (returns to idle).
  @override
  void exitEncounter() {
    _log.info(
      '[EC] exitEncounter called — status=${state.status} '
      '(stack: ${StackTrace.current.toString().split("\n").take(4).join(" | ")})',
    );
    final wasNonCombat = state.isNonCombatPve;
    if (wasNonCombat && _pendingNonCombatComplete) {
      // The last answer is already in and only the NPC's closing line is
      // still typing: closing here is finishing, not quitting. Take the same
      // path as the typing-complete callback so the Growth HUD and "+XP"
      // still show.
      _completeNonCombatAndShowXp(
        summaryNarrative: _pendingNonCombatPostFightSummary,
      );
      return;
    }
    if (wasNonCombat) {
      _pendingNonCombatPostFightSummary = null;
    }

    final wasPvp = state.isPvp;
    final hadNonCombatSession =
        wasNonCombat && (state.encounterId?.isNotEmpty ?? false);

    final wasVictory = state.status == EncounterStatus.victory;
    final wasDefeat = state.status == EncounterStatus.defeat;
    final wasOutcome = wasVictory || wasDefeat;

    // PvC/PvP: carryover_text match synopsis; fallback to outcome [narrative].
    final synopsis = _pendingPostFightSynopsis?.trim();
    _pendingPostFightSynopsis = null;
    final postFightNarrative = wasOutcome
        ? (synopsis != null && synopsis.isNotEmpty
              ? synopsis
              : state.lastNarrative?.trim())
        : null;

    _outcomeOverlayTimer?.cancel();
    _outcomeOverlayTimer = null;
    _fcmTimeoutExitTimer?.cancel();
    _fcmTimeoutExitTimer = null;
    _fcmTimeoutExitScheduled = false;
    _moveSubmitFailureCount = 0;
    _cancelCombatStepTimer();
    _cancelChatPhaseTimer();
    _pipelineActive = false;
    _glassesPipelineInFlight = false;
    _introChatSequenceStarted = false;
    _cancelPvpClockTimers();
    _opponentImageBytesCache.clear();
    _opponentPosesFuture = null;

    // Stop any in-flight bubble TTS / outcome sting so audio doesn't continue
    // after the overlay closes.
    ref.read(encounterOutcomeSoundServiceProvider).stop();
    if (VasCapability.isSupported()) {
      ref.read(ttsAudioServiceProvider.notifier).stopSpeaking();
    }

    resetOverlayPromptInput(ref.container, reason: 'exit_encounter');
    ref.read(voiceInteractionCoordinatorProvider.notifier).releaseAll();

    ref.read(chatOverlayNotifierProvider.notifier).collapseOverlayAnimated();

    // Clear glasses display BEFORE resetting state.
    _clearGlassesEncounter();

    // Reset encounter state — the AnimatedSwitcher keeps the old content
    // visible during the 280 ms fade before switching to SizedBox.shrink().
    state = EncounterState();
    if (hadNonCombatSession) {
      _refreshNpcPinsAfterEncounter();
    }

    // If we just exited an outcome state, open the stat card with carryover_text.
    if (wasOutcome) {
      ref.read(growthHudOpenProvider.notifier).open();
      ref
          .read(xpBurstProvider.notifier)
          .trigger(source: wasPvp ? XpBurstSource.pvp : XpBurstSource.npc);
      if (postFightNarrative != null && postFightNarrative.isNotEmpty) {
        ref
            .read(postFightStatProvider.notifier)
            .setNarrative(postFightNarrative);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Glasses display helpers
  /// Puts the opponent's portrait and name on the glasses at accept time.
  ///
  /// Halo skips the phone's player → VS → opponent intro: each step was a
  /// full raster over BLE held to the phone's 3 s / 6 s marks, so the
  /// opponent (the card that matters on the glass) showed up seconds late.
  @override
  void _pipelineGlassesIntro() {
    if (_glassesPipelineInFlight) {
      _log.info(
        '[PIPELINE] already in flight — skipping duplicate glasses intro',
      );
      return;
    }
    _pipelineActive = true;
    _glassesPipelineInFlight = true;
    final displayController = ref.read(displayControllerProvider.notifier);
    displayController.acquireEncounterCinematicHold();

    // Snapshot mutable state before the async closure runs.
    final snapshotId = state.encounterId;
    final opponentName = state.data?.opponent.name ?? '';

    Future(() async {
      try {
        _log.info('[PIPELINE] start opponentName="$opponentName"');
        final opponent = state.data?.opponent;
        final opponentBytes = opponent != null
            ? await _opponentPortraitBytes(opponent)
            : null;
        if (!_pipelineActive || state.encounterId != snapshotId) {
          return;
        }
        if (opponentBytes != null && opponentBytes.isNotEmpty) {
          _log.info(
            '[PIPELINE] sending opponent encounter (${opponentBytes.length}b)',
          );
          await displayController.sendRasterizedEncounter(
            opponentBytes,
            opponentName,
          );
          _log.info('[PIPELINE] opponent encounter sent');
        } else if (opponentName.isNotEmpty) {
          _log.info('[PIPELINE] no opponent bytes, text fallback');
          await displayController.sendPersistentText(opponentName);
        }
        _log.info('pipeline complete');
      } catch (e) {
        _log.warning('_pipelineGlassesIntro failed: $e');
      } finally {
        if (ref.mounted) {
          _glassesPipelineInFlight = false;
          displayController.releaseEncounterCinematicHold();
        }
      }
    });
  }

  /// Opponent portrait for the glasses: `happy_bust` pose when one is known
  /// (inline or fetched within [_portraitPoseWait]), else the standard image
  /// (with its own map-pin fallback). Never blank over a missing pose.
  Future<Uint8List?> _opponentPortraitBytes(EncounterOpponent opponent) async {
    final poses = await _opponentPoses(opponent, wait: _portraitPoseWait);
    final poseUrl = poses[EncounterOpponent.poseHappyBust];
    if (poseUrl != null) {
      final pose = await _opponentImageBytes(poseUrl);
      if (pose != null && pose.isNotEmpty) {
        return pose;
      }
      _log.fine('[HALO] happy_bust unavailable — standard portrait');
    }
    final imageUrl = opponent.imageUrl;
    if (imageUrl == null || imageUrl.isEmpty) {
      return null;
    }
    return _opponentImageBytes(imageUrl);
  }

  /// How long a glasses send waits for the pose fetch before using the
  /// standard image. The fetch keeps running for the ending either way.
  static const Duration _portraitPoseWait = Duration(milliseconds: 1500);

  static const Duration _posesFetchCap = Duration(seconds: 8);

  Future<Map<String, String>>? _opponentPosesFuture;

  /// PvP only: NPCs have a single image. Inline poses win; otherwise the
  /// fetch started by [_preloadOpponentPoses], awaited at most [wait].
  /// Empty on anything else.
  Future<Map<String, String>> _opponentPoses(
    EncounterOpponent opponent, {
    required Duration wait,
  }) async {
    if (!_posesApply) {
      return const {};
    }
    if (opponent.poses.isNotEmpty) {
      return opponent.poses;
    }
    final pending = _opponentPosesFuture;
    if (pending == null) {
      return const {};
    }
    try {
      return await pending.timeout(wait);
    } on TimeoutException {
      return const {};
    } catch (_) {
      return const {};
    }
  }

  bool get _posesApply => (state.pvpOpponentId?.trim() ?? '').isNotEmpty;

  /// Starts fetching the PvP opponent's poses and warms the bytes the match
  /// will need, so the glasses never wait on a download when the state
  /// changes. Fire-and-forget; misses are harmless and every reader falls
  /// back to the standard image.
  @override
  void _preloadOpponentPoses(EncounterOpponent opponent) {
    if (!_posesApply) {
      return;
    }
    if (opponent.poses.isNotEmpty) {
      _warmPoseBytes(opponent.poses);
      return;
    }
    if (_opponentPosesFuture != null) {
      return;
    }
    final entityId = state.pvpOpponentId!.trim();
    final snapshotId = state.encounterId;
    _opponentPosesFuture = () async {
      try {
        final response = await ref
            .read(gameRepositoryProvider)
            .fetchEntityAvatarPoses(entityId: entityId)
            .timeout(_posesFetchCap);
        final poses = <String, String>{
          for (final entry in (response?.avatars ?? const {}).entries)
            if (entry.key != 'base' && entry.value.resolvedMedium != null)
              entry.key: entry.value.resolvedMedium!,
        };
        _log.info(
          '[HALO] opponent poses fetched id=$entityId '
          'keys=${poses.keys.toList()}',
        );
        if (poses.isEmpty || !ref.mounted) {
          return poses;
        }
        _warmPoseBytes(poses);
        final data = state.data;
        if (data != null && state.encounterId == snapshotId) {
          state = state.copyWith(
            data: EncounterPayload(
              userId: data.userId,
              opponent: data.opponent.withPoses(poses),
            ),
          );
        }
        return poses;
      } catch (e) {
        _log.fine('[HALO] opponent poses fetch failed: $e');
        return const <String, String>{};
      }
    }();
  }

  void _warmPoseBytes(Map<String, String> poses) {
    for (final pose in const [
      EncounterOpponent.poseHappyBust,
      EncounterOpponent.poseWin,
      EncounterOpponent.poseLose,
    ]) {
      final url = poses[pose]?.trim();
      if (url != null && url.isNotEmpty) {
        _opponentImageBytes(url).ignore();
      }
    }
  }

  /// Sends the opponent portrait to the glasses with [text] above it (the
  /// opponent name unless given). Stays up until the ending or exit.
  @override
  void _sendEncounterToGlasses(EncounterPayload encounter, {String? text}) {
    final imageUrl = encounter.opponent.imageUrl;
    final opponentName = text ?? encounter.opponent.name;
    final u = imageUrl;
    final urlPreview = u?.substring(0, math.min(u.length, 60));
    _log.info(
      '[GLASSES] _sendEncounterToGlasses: '
      'imageUrl=$urlPreview '
      'opponentName=$opponentName poses=${encounter.opponent.poses.keys}',
    );
    _preloadOpponentPoses(encounter.opponent);
    if ((imageUrl == null || imageUrl.isEmpty) &&
        encounter.opponent.poseUrl(EncounterOpponent.poseHappyBust) == null) {
      _log.warning('[GLASSES] No opponent image — aborting display send');
      return;
    }

    final gen = ++_glassesSendGen;
    Future(() async {
      try {
        final bytes = await _opponentPortraitBytes(encounter.opponent);
        _log.info(
          '[GLASSES] Image bytes: ${bytes?.length ?? 0}b (null=${bytes == null})',
        );
        if (!ref.mounted ||
            gen != _glassesSendGen ||
            state.status == EncounterStatus.idle) {
          _log.info(
            '[GLASSES] Portrait send dropped — encounter closed or a newer '
            'send replaced it',
          );
          return;
        }
        if (bytes != null && bytes.isNotEmpty) {
          _log.info('[GLASSES] Calling sendRasterizedEncounter...');
          await ref
              .read(displayControllerProvider.notifier)
              .sendRasterizedEncounter(bytes, opponentName);
          _log.info('[GLASSES] sendRasterizedEncounter completed');
        } else {
          _log.warning('[GLASSES] Image bytes null/empty — nothing sent');
        }
      } catch (e) {
        _log.warning('[GLASSES] _sendEncounterToGlasses failed: $e');
      }
    });
  }

  /// Fetches opponent avatar bytes from [imageUrl], with per-URL in-flight dedup.
  @override
  Future<Uint8List?> _opponentImageBytes(String imageUrl) {
    final trimmed = imageUrl.trim();
    if (trimmed.isEmpty) {
      return Future<Uint8List?>.value(null);
    }
    // NPC art re-signed per payload keys on its path (imageCacheKey).
    return _opponentImageBytesCache.putIfAbsent(
      imageCacheKey(trimmed),
      () => _loadOpponentImageBytes(trimmed),
    );
  }

  Future<Uint8List?> _loadOpponentImageBytes(String imageUrl) async {
    final bytes = await loadPvcNpcAvatarBytes(imageUrl);
    if (bytes != null && bytes.isNotEmpty) {
      return bytes;
    }
    _log.warning(
      '[ENCOUNTER] Opponent image load failed for '
      '${imageUrl.substring(0, imageUrl.length.clamp(0, 80))}',
    );
    // NPC: same portrait the phone falls back to (the map pin).
    final fallback = state.data?.opponent.fallbackImageUrl?.trim() ?? '';
    if (fallback.isNotEmpty && fallback != imageUrl) {
      final fallbackBytes = await loadPvcNpcAvatarBytes(fallback);
      if (fallbackBytes != null && fallbackBytes.isNotEmpty) {
        return fallbackBytes;
      }
    }
    return null;
  }

  /// Clears encounter sprites and restores Halo to the same mode LiveKit uses
  /// after overlay exit: capturing + listening hint (hybrid/full listening
  /// pipeline).
  ///
  /// Routed by [LiveKitState.voiceSessionMode] (resolved at join) so display
  /// restore + listening reset match an active voice session — same routing as
  /// [LiveKitController.resumeNoaPipelineAfterOverlay].
  @override
  void _clearGlassesEncounter() {
    _glassesSendGen++;
    // [ref.container.read] avoids LiveKit ↔ Encounter Ref cycle during teardown
    // (LiveKit already reads Encounter for overlay guards).
    final mode = ref.container.read(liveKitControllerProvider).voiceSessionMode;
    // Models never loaded → restore the plain conversing chrome instead.
    var vasCapturing = true;
    try {
      final registry = ref.container.read(modelRegistryProvider);
      final includeVision = !ref.container.read(glasslessModeNotifierProvider);
      if (!SessionConnectModelGate.isVoicePipelineReady(
        registry,
        mode,
        includeVision: includeVision,
      )) {
        vasCapturing = false;
      }
    } catch (_) {
      vasCapturing = false;
    }
    ref
        .read(displayControllerProvider.notifier)
        .restoreAfterEncounterExit(vasCapturingMode: vasCapturing)
        .then((_) {
          if (!ref.mounted) {
            return;
          }
          if (vasCapturing) {
            try {
              unawaited(
                ref
                    .read(voiceActivityServiceProvider.notifier)
                    .resetListeningPipeline(),
              );
            } catch (_) {}
          }
        })
        .catchError((Object e) {
          _log.warning('restoreAfterEncounterExit failed: $e');
          return null;
        });
  }

  /// Returns the pre-generated story for the current outcome (victory or defeat).
  String getOutcomeStory() {
    return state.lastNarrative?.trim() ?? '';
  }
}
