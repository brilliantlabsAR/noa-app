import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/storage/auth_session_store.dart';
import 'package:noa/features/advice/models/advice_pending.dart';
import 'package:noa/features/advice/services/advice_repository.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/features/world/providers/home_settled_provider.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/realtime/realtime_connection_service.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

final _log = Logger('AdviceApproval');

/// The owner approves an advice ask first: their freed shadow says it wants
/// to ask other players, the question sits in the reply box to edit, and
/// Approve sends it out (with the edit, if any) while Don't ask drops it.
/// Ignored for 48 h, it never goes out.
class AdviceApprovalNotifier extends Notifier<void> {
  AdvicePending? _open;
  String? _error;
  bool _sending = false;

  /// Asks already shown this run (a launch / reconnect check opens each once).
  final Set<String> _shownIds = {};

  static const _talkPrefix = 'advice_approval:';

  @override
  void build() {
    // A missed `advice_approval` push: look once the socket is up and on
    // every reconnect (`container.listen`: the realtime service reads the
    // message router, which reads this notifier).
    final socketSub = ref.container.listen<bool>(
      realtimeConnectionServiceProvider.select((s) => s.isConnected),
      (previous, connected) {
        if (connected && previous != true) {
          unawaited(checkMissed());
        }
      },
    );
    ref.onDispose(socketSub.close);
    // One overlay at a time: an ask held back by another one opens when
    // the screen is free again.
    final freeSub = ref.container.listen<ActiveOverlayKind>(
      activeOverlayKindProvider,
      (previous, kind) {
        if (kind == ActiveOverlayKind.none &&
            previous != ActiveOverlayKind.none) {
          unawaited(checkMissed());
        }
      },
    );
    ref.onDispose(freeSub.close);
    // A launch check held back while Home was still drawing runs once it
    // has settled.
    final settledSub = ref.container.listen<bool>(homeSettledProvider, (
      previous,
      settled,
    ) {
      if (settled && previous != true) {
        unawaited(checkMissed());
      }
    });
    ref.onDispose(settledSub.close);
  }

  /// Launch / resume / reconnect: open a waiting ask not shown this run.
  /// At launch it waits for Home to settle first.
  Future<void> checkMissed() async {
    // Game features off: no advice asks (and no read for one).
    if (!AuthSessionStore.isLoggedIn ||
        !ref.container.read(appStateManagerProvider).gameMode ||
        !_screenFree() ||
        !ref.container.read(homeSettledProvider)) {
      return;
    }
    final pending = await _read();
    // Re-checked after the read: a shadow may have opened meanwhile.
    if (!ref.mounted || !_screenFree()) {
      return;
    }
    if (pending != null && !_shownIds.contains(pending.challengeId)) {
      _show(pending);
    }
  }

  /// Nothing else on screen: an unasked-for open never covers another
  /// overlay (it waits for [activeOverlayKindProvider] to clear).
  bool _screenFree() =>
      ref.container.read(activeOverlayKindProvider) == ActiveOverlayKind.none;

  /// `advice_approval` push tap: the server's current ask (fresh links).
  Future<void> openFromTap(Map<String, dynamic> flat) async {
    final pending = await _read() ?? AdvicePending.fromJson(flat);
    if (!ref.mounted) {
      return;
    }
    if (pending == null) {
      LocalNotification.showInfo('That question is no longer waiting.');
      return;
    }
    _show(pending);
  }

  Future<AdvicePending?> _read() async {
    try {
      return await ref.read(adviceRepositoryProvider).fetchPending();
    } catch (e) {
      _log.fine('advice/pending failed: $e');
      return null;
    }
  }

  void _show(AdvicePending pending) {
    _shownIds.add(pending.challengeId);
    _open = pending;
    _error = null;
    _sending = false;
    ref.read(npcTalkProvider.notifier).open(_talk(pending));
  }

  NpcTalk _talk(AdvicePending p) {
    final shadow = p.shadow;
    return NpcTalk(
      id: '$_talkPrefix${p.challengeId}',
      speaker: NpcTalkSpeaker(
        name: shadow?.name ?? 'Your shadow',
        imageUrl: shadow?.imageUrl,
        cacheKey: shadow?.npcId,
      ),
      message:
          "Now it's my turn to help you… I have the power to access the "
          'wisdom of the crowd and let you know any insights which might be '
          'helpful. All anonymous, of course.',
      // No Approve / Don't ask buttons: sending the question is the
      // approval; the X is "don't ask".
      onClose: () => unawaited(_decline()),
      reply: NpcTalkReply(
        hint: 'The question…',
        initialText: p.question,
        sending: _sending,
        error: _error,
        // Send in the box = Approve with what is in it.
        onSend: _approve,
      ),
    );
  }

  Future<bool> _approve(String text) async {
    final p = _open;
    if (p == null || _sending) {
      return false;
    }
    final edited = text.trim();
    final question = edited.isEmpty || edited == p.question ? null : edited;
    // The server's limit, refused before it reaches the shadow.
    if (question != null && question.length > 300) {
      _error = 'Keep it between 10 and 300 characters.';
      _render();
      return false;
    }
    _sending = true;
    _error = null;
    _render();
    try {
      await ref
          .read(adviceRepositoryProvider)
          .approve(challengeId: p.challengeId, question: question);
      _close();
      LocalNotification.showSuccess(
        '${p.shadow?.name ?? 'Your shadow'} is asking around.',
      );
      return true;
    } on ApiException catch (e) {
      _log.info('advice approve refused code=${e.errorCode}');
      if (e.errorCode == 'not_pending') {
        LocalNotification.showInfo('That question is no longer waiting.');
        _close();
        return false;
      }
      _error = e.message.trim().isEmpty
          ? "Couldn't send it. Try again."
          : e.message.trim();
      return false;
    } catch (e) {
      _log.warning('advice approve failed: $e');
      _error = "Couldn't send it. Try again.";
      return false;
    } finally {
      _sending = false;
      if (ref.mounted) {
        _render();
      }
    }
  }

  Future<void> _decline() async {
    final p = _open;
    if (p == null || _sending) {
      return;
    }
    // Blocks a second tap (and Approve) while it goes out.
    _sending = true;
    _render();
    try {
      await ref
          .read(adviceRepositoryProvider)
          .decline(challengeId: p.challengeId);
    } catch (e) {
      // Ignored, it expires in 48 h and never goes out anyway.
      _log.info('advice decline failed: $e');
    }
    _sending = false;
    if (!ref.mounted) {
      return;
    }
    _close();
  }

  void _render() {
    final p = _open;
    if (p != null) {
      ref.read(npcTalkProvider.notifier).update(_talk(p));
    }
  }

  void _close() {
    final p = _open;
    _open = null;
    if (p != null &&
        ref.read(npcTalkProvider).talk?.id == '$_talkPrefix${p.challengeId}') {
      ref.read(npcTalkProvider.notifier).dismiss();
    }
  }
}

final adviceApprovalProvider = NotifierProvider<AdviceApprovalNotifier, void>(
  AdviceApprovalNotifier.new,
);
