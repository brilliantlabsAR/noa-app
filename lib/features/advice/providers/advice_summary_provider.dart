import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/advice/models/advice_summary.dart';
import 'package:noa/features/advice/services/advice_repository.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

final _log = Logger('AdviceSummary');

/// How the summary is told in the overlay: by the player's own freed shadow
/// (Noa on older payloads without `shadow`), read aloud. [onThanks] adds
/// "Say thanks" (helpers get an anonymous thank-you); once [thanked] the
/// footer says so instead.
NpcTalk adviceSummaryTalk(
  AdviceSummary summary, {
  VoidCallback? onThanks,
  bool thanked = false,
  bool thanking = false,
}) {
  final shadow = summary.shadow;
  final count = summary.count;
  final from = count <= 0
      ? null
      : (count == 1 ? 'From 1 player' : 'From $count players');
  final footer = [?from, if (thanked) 'You said thanks'].join(' · ');
  return NpcTalk(
    id: 'advice_summary:${summary.challengeId}',
    speaker: NpcTalkSpeaker(
      name: shadow?.name ?? 'Noa',
      imageUrl: shadow?.imageUrl,
      cacheKey: shadow?.npcId,
    ),
    message: summary.message,
    points: summary.tips,
    footer: footer.isEmpty ? null : footer,
    actions: [
      if (onThanks != null && !thanked && count > 0)
        NpcTalkAction(
          label: thanking ? 'Sending…' : 'Say thanks',
          primary: true,
          onTap: thanking ? () {} : onThanks,
        ),
    ],
    // Nothing to answer: end on a button, not only the X.
    doneLabel: 'Got it',
  );
}

/// The newest summaries for the Play hub (a missed push can be reopened),
/// read on every open of the hub.
final adviceSummaryListProvider =
    FutureProvider.autoDispose<List<AdviceSummary>>(
      (ref) => ref.watch(adviceRepositoryProvider).fetchSummaries(),
    );

/// Opens the advice summary from an `advice_summary` push tap (the push
/// data carries the whole summary, so no extra read) or from the Play hub.
class AdviceSummaryNotifier extends Notifier<void> {
  /// Summaries thanked this run (a push has no `thanked`; the list does).
  final Set<String> _thanked = {};
  String? _thanking;

  /// The server refused with `disabled` (thanks is off on this server):
  /// no button for the rest of the run.
  bool _thanksOff = false;

  @override
  void build() {}

  void openFromTap(Map<String, dynamic> flat) {
    final metadata = flat['metadata'];
    final data = metadata is Map
        ? {...flat, ...metadata.cast<String, dynamic>()}
        : flat;
    final summary = AdviceSummary.fromJson(data);
    if (summary == null) {
      _log.warning('advice_summary tap without challenge_id / message');
      return;
    }
    open(summary);
  }

  /// Tells [summary] and marks it read (the helpers then get `advice_read`).
  void open(AdviceSummary summary) {
    if (summary.thanked) {
      _thanked.add(summary.challengeId);
    }
    ref.read(npcTalkProvider.notifier).open(_talk(summary));
    // Opening it is what tells the helpers their advice was read.
    unawaited(_markRead(summary.challengeId));
  }

  NpcTalk _talk(AdviceSummary summary) {
    final id = summary.challengeId;
    return adviceSummaryTalk(
      summary,
      thanked: _thanked.contains(id),
      thanking: _thanking == id,
      onThanks: _thanksOff ? null : () => unawaited(_thank(summary)),
    );
  }

  /// Thanks the helpers once; a second tap (or an earlier one) is
  /// `already` and reads the same.
  Future<void> _thank(AdviceSummary summary) async {
    final id = summary.challengeId;
    if (_thanking != null || _thanked.contains(id)) {
      return;
    }
    _thanking = id;
    _refresh(summary);
    try {
      await ref.read(adviceRepositoryProvider).thank(challengeId: id);
      _thanked.add(id);
      if (ref.mounted) {
        ref.invalidate(adviceSummaryListProvider);
      }
    } on ApiException catch (e) {
      _log.info('advice thanks refused code=${e.errorCode}');
      // Thanked before (an earlier run): the same as a thanks now.
      if (e.errorCode == 'already') {
        _thanked.add(id);
        if (ref.mounted) {
          ref.invalidate(adviceSummaryListProvider);
        }
        return;
      }
      // Off on this server, or a server without the route yet.
      if (e.errorCode == 'disabled' || e.statusCode == 404) {
        _thanksOff = true;
        LocalNotification.showInfo('Thanks is not available yet.');
      } else if (e.errorCode == 'not_found' || e.errorCode == 'no_summary') {
        LocalNotification.showInfo('This advice can no longer be thanked.');
      } else {
        LocalNotification.showError("Couldn't send your thanks.");
      }
    } catch (e) {
      _log.warning('advice thanks failed: $e');
      LocalNotification.showError("Couldn't send your thanks. Try again.");
    } finally {
      _thanking = null;
      if (ref.mounted) {
        _refresh(summary);
      }
    }
  }

  /// Redraws only while this summary is still the talk on screen.
  void _refresh(AdviceSummary summary) {
    final onScreen = ref.read(npcTalkProvider).talk?.id;
    if (onScreen == 'advice_summary:${summary.challengeId}') {
      ref.read(npcTalkProvider.notifier).update(_talk(summary));
    }
  }

  Future<void> _markRead(String challengeId) async {
    try {
      await ref
          .read(adviceRepositoryProvider)
          .markSummaryRead(challengeId: challengeId);
      // Marked read: its unread dot (and 👾's) goes.
      if (ref.mounted) {
        ref.invalidate(adviceSummaryListProvider);
      }
    } catch (e) {
      _log.info('advice summary read failed: $e');
    }
  }

  /// `advice_read` tap (a helper): the NPC that asked them says thank you.
  void openReadNotice(Map<String, dynamic> flat) {
    final metadata = flat['metadata'];
    final data = metadata is Map
        ? {...flat, ...metadata.cast<String, dynamic>()}
        : flat;
    final npc = AdviceShadow.fromJson(data['npc']);
    final message = data['message']?.toString().trim() ?? '';
    ref
        .read(npcTalkProvider.notifier)
        .open(
          NpcTalk(
            id: 'advice_read:${npc?.npcId ?? message.hashCode}',
            speaker: NpcTalkSpeaker(
              name: npc?.name ?? 'Noa',
              imageUrl: npc?.imageUrl,
              cacheKey: npc?.npcId,
            ),
            message: message.isEmpty
                ? 'Your advice was read. Thank you for helping.'
                : message,
            doneLabel: 'Got it',
          ),
        );
  }

  void openThanksNotice(Map<String, dynamic> flat) {
    final metadata = flat['metadata'];
    final data = metadata is Map
        ? {...flat, ...metadata.cast<String, dynamic>()}
        : flat;
    ref.read(npcTalkProvider.notifier).open(adviceThanksTalk(data));
  }
}

/// `advice_thanks` tap (a helper): the NPC that asked them passes on an
/// anonymous thank-you, with how many people their shadows have helped.
NpcTalk adviceThanksTalk(Map<String, dynamic> data) {
  final npc = AdviceShadow.fromJson(data['npc']);
  final message = data['message']?.toString().trim() ?? '';
  // The helper's own count (this thanks included) rides beside the card;
  // the card's `npc.helped_count` is the NPC creator's, not theirs.
  final helped = int.tryParse(data['helped_count']?.toString() ?? '') ?? 0;
  return NpcTalk(
    id: 'advice_thanks:${npc?.npcId ?? message.hashCode}',
    speaker: NpcTalkSpeaker(
      name: npc?.name ?? 'Noa',
      imageUrl: npc?.imageUrl,
      cacheKey: npc?.npcId,
    ),
    message: message.isEmpty ? 'Someone you helped says thanks.' : message,
    footer: helpedCountLabel(helped),
    doneLabel: 'Got it',
  );
}

/// "Helped 1 person" / "Helped 5 people"; null for none.
String? helpedCountLabel(int count) {
  if (count <= 0) {
    return null;
  }
  return count == 1 ? 'Helped 1 person' : 'Helped $count people';
}

final adviceSummaryProvider = NotifierProvider<AdviceSummaryNotifier, void>(
  AdviceSummaryNotifier.new,
);
