import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/services/game/game_mode_gate.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/utils/api_user_message.dart';
import 'package:noa/core/constants/header_brand_constants.dart';
import 'package:noa/core/providers/page_controller_provider.dart';
import 'package:noa/features/avatar/growth_hud_state_provider.dart';
import 'package:noa/core/utils/quota_api_error.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/notifications/services/notification_inbox_ack.dart';
import 'package:noa/features/notifications/services/notification_inbox_id.dart';
import 'package:noa/services/game/game_inbox_payload.dart';
import 'package:noa/features/game/providers/pvp_relations_provider.dart';
import 'package:noa/models/game/pvp_relation.dart';
import 'package:noa/services/game/pvp_session_fields.dart';
import 'package:noa/services/game_gateway_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Step enum
// ─────────────────────────────────────────────────────────────────────────────

/// Every PvP challenge is a quiz: one card, nothing to type (Sam, 2026-10-07).
enum ChallengeWizardStep {
  /// "Challenge X to a trivia battle" card with Send / Cancel.
  confirm,

  /// /challenge/create in flight.
  sending,

  /// Challenge dispatched — show "Challenge sent!" then auto-dismiss.
  sent,
}

// ─────────────────────────────────────────────────────────────────────────────
// Data classes
// ─────────────────────────────────────────────────────────────────────────────

/// Minimal opponent snapshot passed when opening the wizard.
class ChallengeOpponentData {
  final String userId;
  final String name;
  final String? avatarUrl;

  const ChallengeOpponentData({
    required this.userId,
    required this.name,
    this.avatarUrl,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// State
// ─────────────────────────────────────────────────────────────────────────────

class ChallengeWizardState {
  final bool isActive;
  final ChallengeWizardStep step;
  final ChallengeOpponentData? opponent;
  final String? errorMessage;

  const ChallengeWizardState({
    this.isActive = false,
    this.step = ChallengeWizardStep.confirm,
    this.opponent,
    this.errorMessage,
  });

  ChallengeWizardState copyWith({
    ChallengeWizardStep? step,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ChallengeWizardState(
      isActive: isActive,
      step: step ?? this.step,
      opponent: opponent,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Notifier
// ─────────────────────────────────────────────────────────────────────────────

class ChallengeWizardNotifier extends Notifier<ChallengeWizardState> {
  static final _log = Logger('ChallengeWizardNotifier');

  /// Persisted inbox row from create-challenge FCM / API (cleared after ack).
  String? _createInboxAckId;

  @override
  ChallengeWizardState build() => const ChallengeWizardState();

  // ── Lifecycle ──────────────────────────────────────────────────────────────

  void start(ChallengeOpponentData opponent) {
    if (!ensureGameModeForFeature(ref.read)) {
      return;
    }
    _createInboxAckId = null;
    state = ChallengeWizardState(isActive: true, opponent: opponent);
    // Dismiss Genesis — only one interaction at a time. collapseOverlay()
    // sets showingQuestionnaire=false so it can't resurface.
    ref.read(chatOverlayNotifierProvider.notifier).collapseOverlay();
    ref.read(growthHudOpenProvider.notifier).close();
    // Navigate to Home tab so the overlay renders over the main view.
    ref
        .read(pageControllerNavigatorProvider.notifier)
        .animateToPage(HeaderBrandConstants.homePageIndex);
    _log.info('ChallengeWizard started for: ${opponent.name}');
  }

  /// Sends the quiz challenge: create with only the defender — the server
  /// writes the invite.
  Future<void> sendChallenge() async {
    final opponent = state.opponent;
    if (opponent == null || state.step != ChallengeWizardStep.confirm) {
      return;
    }
    state = state.copyWith(step: ChallengeWizardStep.sending, clearError: true);
    await _createChallenge(opponent);
  }

  void dismiss() {
    // Every encounter start calls this as a sibling guard; only a real
    // dismissal is worth a log line.
    if (state.isActive) {
      _log.info('ChallengeWizard dismissed at step: ${state.step.name}');
    }
    // Snapshot before clearing — pending create-inbox ack must not be dropped
    // if auto-dismiss races with FCM mirroring.
    final pendingAckId = _createInboxAckId;
    _createInboxAckId = null;
    _createGen++;
    state = const ChallengeWizardState();
    if (pendingAckId != null && pendingAckId.isNotEmpty) {
      unawaited(acknowledgeInboxById(ref, pendingAckId));
    }
  }

  /// Called when FCM mirrors an inbox row while sending / after challenge sent.
  void onCreateChallengeInboxFcm(Map<String, dynamic> data) {
    if (state.step != ChallengeWizardStep.sending &&
        state.step != ChallengeWizardStep.sent) {
      return;
    }
    final flat = flattenNotificationFcmData(data);
    final id = inboxNotificationIdFromPayload(flat);
    if (!isNumericInboxRowId(id)) {
      return;
    }
    _createInboxAckId = id;
    if (state.step == ChallengeWizardStep.sent) {
      unawaited(_ackPendingCreateInbox());
    }
  }

  Future<void> _ackPendingCreateInbox() async {
    for (var attempt = 0; attempt < 25; attempt++) {
      if (!ref.mounted) {
        return;
      }
      final id = _createInboxAckId;
      if (id != null) {
        _createInboxAckId = null;
        await acknowledgeInboxById(ref, id);
        return;
      }
      // Wizard may already be dismissed; keep waiting briefly for FCM id only
      // while create settled on `sent` (or until attempts exhaust).
      if (!state.isActive && state.step != ChallengeWizardStep.sent) {
        return;
      }
      if (state.isActive && state.step != ChallengeWizardStep.sent) {
        return;
      }
      await Future.delayed(const Duration(milliseconds: 200));
    }
  }

  /// Bumped by [dismiss] and every create: a create that finishes after its
  /// wizard was dismissed must not mark a later wizard "sent".
  int _createGen = 0;

  /// `pvp/challenge/create`, then "sent". A failure returns to the card.
  Future<void> _createChallenge(ChallengeOpponentData opponent) async {
    final gen = ++_createGen;
    try {
      final createResult = await ref
          .read(gameGatewayServiceProvider)
          .createPvpChallenge(defenderId: opponent.userId);

      if (!ref.mounted || gen != _createGen || !state.isActive) {
        _log.info('Challenge create finished after dismiss — ignored');
        return;
      }

      final fromApi = inboxNotificationIdFromPayload(
        Map<String, dynamic>.from(createResult),
      );
      if (isNumericInboxRowId(fromApi)) {
        _createInboxAckId = fromApi;
      }

      final createdId = pvpString(
        Map<String, dynamic>.from(createResult),
        'challenge_id',
      );

      // The hub / friend rows read this; the accept or decline event
      // replaces it. Without it the row stayed on "Challenge" until a
      // friends list reload.
      applyPvpRelation(
        ref.read(pvpRelationsProvider.notifier),
        PvpRelation(
          opponentId: opponent.userId,
          state: PvpRelationState.challengeSent,
          challengeId: createdId,
        ),
      );
      state = state.copyWith(step: ChallengeWizardStep.sent);
      _log.info('Challenge sent to ${opponent.name}');
      unawaited(_ackPendingCreateInbox());

      Future.delayed(const Duration(seconds: 3), () {
        if (ref.mounted) {
          dismiss();
        }
      });
    } catch (e) {
      _log.warning('createPvpChallenge failed: $e');
      if (ref.mounted) {
        if (showGameQuotaErrorIfNeeded(e, ref)) {
          state = state.copyWith(
            step: ChallengeWizardStep.confirm,
            errorMessage: quotaExceededMessage(e),
          );
          return;
        }
        // The server's reason when it has one ("There is already an active
        // challenge between you two", "You cannot challenge this player").
        state = state.copyWith(
          step: ChallengeWizardStep.confirm,
          errorMessage: userFacingApiMessage(
            e,
            options: const ApiUserMessageOptions(
              fallback: InteractionConstants.wizardSendError,
            ),
          ),
        );
      }
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Provider
// ─────────────────────────────────────────────────────────────────────────────

final challengeWizardProvider =
    NotifierProvider<ChallengeWizardNotifier, ChallengeWizardState>(
      ChallengeWizardNotifier.new,
    );
